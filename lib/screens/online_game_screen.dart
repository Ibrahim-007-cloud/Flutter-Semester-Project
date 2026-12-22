import 'dart:async';
import 'dart:math';

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import '../core/app_theme.dart';
import '../core/arena_result_view.dart';
import '../core/error_text.dart';
import '../core/pixel_ui.dart';
import '../data/character_definitions.dart';
import '../data/level_definitions.dart';
import '../game/input/player_input.dart';
import '../game/rendering/arena_game.dart';
import '../game/simulation/match_simulation.dart';
import '../models/matchmaking_models.dart';
import '../models/online_match.dart';
import '../services/latest_only_sender.dart';
import '../services/online_match_service.dart';
import '../widgets/match_hud.dart';

/// One queued finish-document write owned by the host.
class _PendingHostFinish {
  const _PendingHostFinish({
    required this.round,
    required this.winnerUid,
    required this.loserUid,
    required this.reason,
  });

  final int round;
  final String? winnerUid;
  final String? loserUid;
  final String reason;
}

/// Host write that advances the match document to the next rematch round.
class _PendingNextRound {
  const _PendingNextRound({required this.round, required this.levelId});

  final int round;
  final String levelId;
}

/// Guest claim sent when the host leaves or stops sending heartbeats mid-round.
class _GuestClaim {
  const _GuestClaim({required this.round, required this.reason});

  final int round;
  final String reason;
}

/// Online arena for one `matches/{matchId}` document.
///
/// * The host (player 1, `playerUids[0]`) owns the authoritative
///   [MatchSimulation], publishes snapshots through `state/current`, ingests
///   the guest's input from its presence document, and writes every finish
///   (KO, draw, forfeit) to the match document.
/// * The guest (player 2) renders host snapshots, forwards its input counters
///   through its presence document, and claims the win only if the host leaves
///   or goes silent mid-round.
///
/// Neither side can pause online: the round only moves forward for both
/// players at once.
class OnlineGameScreen extends StatefulWidget {
  const OnlineGameScreen({
    super.key,
    required this.match,
    required this.localUid,
    this.matchService,
  });

  final OnlineMatch match;
  final String localUid;
  final OnlineMatchService? matchService;

  @override
  State<OnlineGameScreen> createState() => _OnlineGameScreenState();
}

class _OnlineGameScreenState extends State<OnlineGameScreen> {
  static const Duration _staleAfter = Duration(seconds: 15);
  static const Duration _waitTimeout = Duration(seconds: 25);

  late final OnlineMatchService _service;
  late final bool _isHost;
  late final String _matchId;
  late final String _localUid;
  late final String _opponentUid;
  late final String _opponentName;
  late final FighterInputState _input;
  late final ArenaGame _arena;
  final FocusNode _focusNode = FocusNode(debugLabel: 'online-arena');

  StreamSubscription<OnlineMatch?>? _matchSub;
  StreamSubscription<PresenceState?>? _presenceSub;
  StreamSubscription<Map<String, dynamic>?>? _stateSub;
  Timer? _monitorTimer;
  Timer? _heartbeatTimer;
  Timer? _inputTimer;

  String get _hostUid => widget.match.hostUid;
  String get _guestUid => widget.match.guestUid;

  // Match document mirror.
  OnlineMatch? _matchDoc;
  int _appliedDocRound = 1;
  String _appliedDocLevelId = '';
  int _roundGeneration = 0;

  // Opponent presence mirror (liveness is measured by local receipt time so
  // client/server clock skew can never cause false disconnects).
  PresenceState? _opponentPresence;
  DateTime? _opponentPresenceSeenAt;
  DateTime? _waitingSince;

  // Handshake.
  bool _readyAnnounced = false;
  int? _pendingJoinRound;
  bool _joining = false;

  // Lifecycle.
  bool _leaving = false;
  bool _leftIntentionally = false;

  // Host-only bookkeeping.
  int? _hostCountdownRound;
  _PendingHostFinish? _pendingHostFinish;
  bool _flushingFinish = false;
  String? _finishSyncError;
  _PendingNextRound? _pendingNextRound;
  bool _flushingNextRound = false;
  int _nextRoundFailures = 0;
  bool _pendingAbandon = false;
  bool _flushingAbandon = false;
  late final LatestOnlySender<(MatchSnapshot, double)> _stateSender =
      LatestOnlySender(
    (state) => _service.publishState(
      matchId: _matchId,
      snapshot: state.$1,
      countdown: state.$2,
    ),
  );

  // Guest-only bookkeeping.
  int _sentMove = 0;
  int _sentJump = 0;
  int _sentAttack = 0;
  _GuestClaim? _pendingGuestClaim;
  bool _claimInFlight = false;

  // Rematch state shared by both roles.
  int _localRematchVote = 0;
  int? _pendingRematchVote;
  bool _flushingRematchVote = false;
  String? _rematchError;

  // Overlay state.
  String? _waitingCancelled;

  @override
  void initState() {
    super.initState();
    final match = widget.match;
    _service = widget.matchService ?? OnlineMatchService();
    _matchId = match.id;
    _localUid = widget.localUid;
    _isHost = match.isHost(_localUid);
    _opponentUid = match.opponentUidOf(_localUid);
    _matchDoc = match;
    _appliedDocRound = match.round;
    _appliedDocLevelId = match.levelId;

    final localPlayer = match.players[_localUid]!;
    final opponentPlayer = match.players[_opponentUid]!;
    _opponentName = opponentPlayer.username;
    final p1 = _isHost ? localPlayer : opponentPlayer;
    final p2 = _isHost ? opponentPlayer : localPlayer;

    _input = FighterInputState();
    _arena = ArenaGame(
      config: ArenaConfig(
        mode: _isHost ? ArenaMode.onlineHost : ArenaMode.onlineGuest,
        level: levelDefinition(match.levelId),
        p1Character: CharacterId.fromId(p1.characterId),
        p2Character: CharacterId.fromId(p2.characterId),
        p1Name: p1.username,
        p2Name: p2.username,
        startingRound: match.round,
      ),
      input: _input,
    );
    if (_isHost) {
      _arena.onPublishSnapshot = _publishSnapshot;
      _arena.onRoundFinished = _handleHostRoundFinished;
    }
    _arena.arenaReady.addListener(_onArenaReady);

    _matchSub = _service.watchMatch(_matchId).listen(
          _onMatchDoc,
          onError: (Object _) {},
        );
    _presenceSub =
        _service.watchPresence(_matchId, _opponentUid).listen(
      _onOpponentPresence,
      onError: (Object _) {},
    );
    if (!_isHost) {
      _stateSub = _service.watchState(_matchId).listen(
            _onRemoteState,
            onError: (Object _) {},
          );
      _inputTimer = Timer.periodic(
        const Duration(milliseconds: 50),
        (_) => _inputTick(),
      );
    }
    _monitorTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _monitorTick(),
    );
    _heartbeatTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _heartbeatTick(),
    );
  }

  @override
  void dispose() {
    _monitorTimer?.cancel();
    _heartbeatTimer?.cancel();
    _inputTimer?.cancel();
    _matchSub?.cancel();
    _presenceSub?.cancel();
    _stateSub?.cancel();
    _arena.arenaReady.removeListener(_onArenaReady);
    _arena.onPublishSnapshot = null;
    _arena.onRoundFinished = null;
    _input.clearHeld();
    _focusNode.dispose();
    if (!_leftIntentionally && _readyAnnounced) {
      // Best effort if the screen is torn down without going through _leave.
      unawaited(
        _service.markLeft(matchId: _matchId, uid: _localUid),
      );
    }
    super.dispose();
  }

  bool get _usesTouchControls {
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.fuchsia;
  }

  void _refocus() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_leaving && _focusNode.canRequestFocus) {
        _focusNode.requestFocus();
      }
    });
  }

  // ---------------------------------------------------------------------------
  // Presence & liveness helpers
  // ---------------------------------------------------------------------------

  /// True once the opponent either explicitly left or stopped refreshing its
  /// presence for longer than [_staleAfter].
  bool get _opponentGoneNow {
    final presence = _opponentPresence;
    if (presence == null) return false;
    if (presence.left) return true;
    final seen = _opponentPresenceSeenAt;
    return seen != null && DateTime.now().difference(seen) > _staleAfter;
  }

  String _opponentGoneReason() {
    return (_opponentPresence?.left ?? false)
        ? 'opponent_left'
        : 'opponent_disconnected';
  }

  bool _presenceFresh(PresenceState? presence) {
    if (presence == null) return false;
    if (presence.left) return false;
    final seen = _opponentPresenceSeenAt;
    if (seen == null) return false;
    return DateTime.now().difference(seen) <= _staleAfter;
  }

  // ---------------------------------------------------------------------------
  // Streams
  // ---------------------------------------------------------------------------

  void _onOpponentPresence(PresenceState? presence) {
    if (_leaving && presence == null) return;
    final previous = _opponentPresence;
    _opponentPresence = presence;
    if (presence != null) _opponentPresenceSeenAt = DateTime.now();

    if (_isHost && presence != null && !_leaving) {
      // Guest input arrives inside its presence document.
      _arena.updateGuestInput(
        moveDir: presence.moveDir,
        jumpSeq: presence.jumpSeq,
        attackSeq: presence.attackSeq,
      );
    }

    final uiChanged = previous == null ||
        presence == null ||
        previous.left != presence.left ||
        previous.ready != presence.ready ||
        previous.rematchRound != presence.rematchRound;
    if (uiChanged && mounted) setState(() {});
    if (_isHost && !_leaving) {
      if (presence != null) _hostHub();
    }
  }

  void _onRemoteState(Map<String, dynamic>? data) {
    if (_isHost || _leaving || data == null) return;
    final snapshot = MatchSnapshot.fromMap(data);
    if (snapshot == null) return;
    final rawCountdown = data['cd'];
    final countdown = rawCountdown is num ? rawCountdown.toDouble() : 0.0;
    _arena.applyRemoteSnapshot(snapshot, countdown);
  }

  void _onMatchDoc(OnlineMatch? doc) {
    if (!mounted || _leaving || doc == null) return;
    if (!doc.isParticipant(_localUid)) return;
    _matchDoc = doc;

    final pendingNext = _pendingNextRound;
    if (pendingNext != null &&
        (doc.round >= pendingNext.round || doc.isAbandoned)) {
      _pendingNextRound = null;
    }

    if (doc.round != _appliedDocRound || doc.levelId != _appliedDocLevelId) {
      _appliedDocRound = doc.round;
      _appliedDocLevelId = doc.levelId;
      unawaited(_applyNewRoundFromDoc(doc));
    }

    if (doc.isAbandoned) {
      _pendingHostFinish = null;
      _pendingNextRound = null;
      _pendingAbandon = false;
      _waitingCancelled ??= 'The match was cancelled.';
    } else if (doc.isFinished) {
      if (doc.round == _appliedDocRound) {
        if (_isHost) {
          // Our own finish write is confirmed by the document stream.
          _pendingHostFinish = null;
          _finishSyncError = null;
          // A guest can only claim a host disconnect; if that happened while
          // this client was considered silent, mirror the recorded outcome.
          if (!_arena.isFinished &&
              _arena.arenaReady.value &&
              _arena.phase != ArenaPhase.waiting &&
              doc.winnerUid != null) {
            final winnerNumber = doc.winnerUid == _hostUid
                ? 1
                : (doc.winnerUid == _guestUid ? 2 : null);
            _arena.finishByForfeit(
              winnerPlayerNumber: winnerNumber,
              reason: doc.finishReason ?? 'opponent_disconnected',
            );
          }
        } else {
          _applyGuestFinishFromDoc(doc);
        }
      }
    }
    if (mounted) setState(() {});
  }

  void _onArenaReady() {
    if (!mounted || _leaving) return;
    if (!_arena.arenaReady.value) return;
    if (_arena.hud.value.errorMessage != null) {
      setState(() {});
      return;
    }
    _waitingSince = DateTime.now();
    _readyAnnounced = true;
    _announceReadyForRound(_arena.round);
    if (_isHost) {
      _evaluateHostStart();
    } else {
      final doc = _matchDoc;
      if (doc != null && doc.isFinished && doc.round == _arena.round) {
        _applyGuestFinishFromDoc(doc);
      }
    }
    setState(() {});
  }

  // ---------------------------------------------------------------------------
  // Handshake: ready / countdown start
  // ---------------------------------------------------------------------------

  void _announceReadyForRound(int round) {
    _pendingJoinRound = round;
    unawaited(_flushJoin());
  }

  Future<void> _flushJoin() async {
    final round = _pendingJoinRound;
    if (round == null || _joining || _leaving) return;
    _joining = true;
    final jump = _input.jumpSeq;
    final attack = _input.attackSeq;
    try {
      await _service.joinAsReady(
        matchId: _matchId,
        uid: _localUid,
        round: round,
        baseJumpSeq: jump,
        baseAttackSeq: attack,
      );
      if (_pendingJoinRound == round) _pendingJoinRound = null;
      if (!_isHost) {
        _sentMove = 0;
        _sentJump = jump;
        _sentAttack = attack;
      }
    } catch (_) {
      // Retried by the monitor timer.
    } finally {
      _joining = false;
    }
  }

  /// Host-only: starts the countdown once the guest is announced ready for
  /// the current round and has been heard from recently.
  void _evaluateHostStart() {
    if (!_isHost || _leaving || !mounted) return;
    if (!_arena.arenaReady.value) return;
    if (_arena.hud.value.errorMessage != null) return;
    if (_arena.phase != ArenaPhase.waiting) return;
    if (_waitingCancelled != null) return;
    final round = _arena.round;
    if (_hostCountdownRound == round) return;
    final guest = _opponentPresence;
    if (guest == null || !guest.ready) return;
    if (!_presenceFresh(guest)) return;
    if (guest.rematchRound < round) return;

    _hostCountdownRound = round;
    _arena.primeGuestInput(
      moveDir: guest.moveDir,
      jumpSeq: guest.jumpSeq,
      attackSeq: guest.attackSeq,
    );
    _arena.beginCountdown(3.0);
    setState(() {});
  }

  void _cancelWaitingForOpponent(String message) {
    if (_waitingCancelled != null) return;
    _waitingCancelled = message;
    _pendingHostFinish = null;
    _pendingNextRound = null;
    _pendingAbandon = false;
    if (_isHost) {
      _pendingAbandon = true;
      unawaited(_flushPendingAbandon());
    }
    if (mounted) setState(() {});
  }

  // ---------------------------------------------------------------------------
  // Host: snapshot publishing, finish writes, rematch
  // ---------------------------------------------------------------------------

  void _publishSnapshot(MatchSnapshot snapshot, double countdown) {
    if (!_isHost || _leaving) return;
    _stateSender.add((snapshot, countdown));
  }

  void _handleHostRoundFinished(ArenaResult result) {
    if (!_isHost || _leaving) return;
    final localWon = result.winnerPlayerNumber == 1;
    final guestWon = result.winnerPlayerNumber == 2;
    _pendingHostFinish = _PendingHostFinish(
      round: result.round,
      winnerUid: localWon ? _localUid : (guestWon ? _opponentUid : null),
      loserUid: localWon ? _opponentUid : (guestWon ? _localUid : null),
      reason: result.finishReason,
    );
    _finishSyncError = null;
    unawaited(_flushPendingHostFinish());
  }

  Future<void> _flushPendingHostFinish() async {
    final pending = _pendingHostFinish;
    if (pending == null || _flushingFinish || _leaving) return;
    final doc = _matchDoc;
    if (doc != null &&
        ((doc.isFinished && doc.round >= pending.round) ||
            doc.isAbandoned ||
            doc.round > pending.round)) {
      _pendingHostFinish = null;
      _finishSyncError = null;
      return;
    }
    _flushingFinish = true;
    try {
      await _service.hostFinishMatch(
        matchId: _matchId,
        winnerUid: pending.winnerUid,
        loserUid: pending.loserUid,
        reason: pending.reason,
      );
      _finishSyncError = null;
      // The pending marker is cleared when the document stream confirms it.
    } catch (error) {
      _finishSyncError = describeFirestoreError(error);
      if (mounted) setState(() {});
    } finally {
      _flushingFinish = false;
    }
  }

  Future<void> _flushPendingAbandon() async {
    if (!_isHost || !_pendingAbandon || _flushingAbandon || _leaving) return;
    final doc = _matchDoc;
    if (doc != null && (doc.isAbandoned || doc.isFinished)) {
      _pendingAbandon = false;
      return;
    }
    _flushingAbandon = true;
    try {
      await _service.hostAbandonMatch(matchId: _matchId);
      _pendingAbandon = false;
    } catch (_) {
      // Retried by the monitor timer.
    } finally {
      _flushingAbandon = false;
    }
  }

  void _requestRematch() {
    if (_arena.phase != ArenaPhase.finished) return;
    if (_opponentGoneNow) return;
    final next = _arena.round + 1;
    if (_localRematchVote >= next) return;
    setState(() {
      _localRematchVote = next;
      _pendingRematchVote = next;
      _rematchError = null;
      _nextRoundFailures = 0;
    });
    unawaited(_flushPendingRematchVote());
    if (_isHost) _evaluateHostRematch();
  }

  Future<void> _flushPendingRematchVote() async {
    final vote = _pendingRematchVote;
    if (vote == null || _flushingRematchVote || _leaving) return;
    _flushingRematchVote = true;
    try {
      await _service.setRematch(
        matchId: _matchId,
        uid: _localUid,
        rematchRound: vote,
      );
      if (_pendingRematchVote == vote) _pendingRematchVote = null;
    } catch (_) {
      // Retried by the monitor timer.
    } finally {
      _flushingRematchVote = false;
    }
  }

  /// Host-only: once both players voted for `round + 1`, advance the match
  /// document to a new round on a freshly picked random stage.
  void _evaluateHostRematch() {
    if (!_isHost || _leaving) return;
    if (_pendingNextRound != null) return;
    if (_arena.phase != ArenaPhase.finished) return;
    if (_arena.hud.value.errorMessage != null) return;
    final next = _arena.round + 1;
    if (_localRematchVote < next) return;
    final guest = _opponentPresence;
    if (guest == null || !guest.ready || !_presenceFresh(guest)) return;
    if (guest.rematchRound < next) return;
    final doc = _matchDoc;
    if (doc == null || !doc.isFinished || doc.round != _arena.round) return;

    final level = kLevels[Random().nextInt(kLevels.length)];
    _pendingNextRound = _PendingNextRound(round: next, levelId: level.id);
    _nextRoundFailures = 0;
    unawaited(_flushPendingNextRound());
    if (mounted) setState(() {});
  }

  Future<void> _flushPendingNextRound() async {
    final pending = _pendingNextRound;
    if (pending == null || _flushingNextRound || _leaving) return;
    final doc = _matchDoc;
    if (doc != null &&
        (doc.isAbandoned ||
            !doc.isFinished ||
            doc.round >= pending.round)) {
      _pendingNextRound = null;
      return;
    }
    _flushingNextRound = true;
    try {
      await _service.hostBeginNextRound(
        matchId: _matchId,
        round: pending.round,
        levelId: pending.levelId,
      );
      _nextRoundFailures = 0;
      // Kept pending until the document stream reports the new round; while
      // it is still pending the write is simply repeated with the same values.
    } catch (error) {
      _nextRoundFailures++;
      if (_nextRoundFailures >= 3) {
        _pendingNextRound = null;
        _pendingRematchVote = null;
        _localRematchVote = 0;
        _rematchError = describeFirestoreError(error);
        if (mounted) setState(() {});
      }
    } finally {
      _flushingNextRound = false;
    }
  }

  // ---------------------------------------------------------------------------
  // Guest: remote finish handling
  // ---------------------------------------------------------------------------

  void _applyGuestFinishFromDoc(OnlineMatch doc) {
    if (_isHost || !mounted) return;
    if (doc.round != _arena.round) return;
    if (_arena.isFinished) return;
    if (!_arena.arenaReady.value) return;
    if (_arena.hud.value.errorMessage != null) return;
    final winnerNumber = doc.winnerUid == _hostUid
        ? 1
        : (doc.winnerUid == _guestUid ? 2 : null);
    _arena.applyRemoteFinish(
      winnerPlayerNumber: winnerNumber,
      reason: doc.finishReason ?? 'ko',
    );
  }

  Future<void> _flushGuestClaim() async {
    final claim = _pendingGuestClaim;
    if (claim == null || _claimInFlight || _leaving) return;
    if (claim.round != _arena.round) {
      _pendingGuestClaim = null;
      return;
    }
    final doc = _matchDoc;
    if (doc != null && doc.isFinished) {
      _pendingGuestClaim = null;
      _applyGuestFinishFromDoc(doc);
      return;
    }
    _claimInFlight = true;
    try {
      await _service.guestClaimHostDisconnect(
        matchId: _matchId,
        guestUid: _localUid,
        hostUid: _opponentUid,
        reason: claim.reason,
      );
      _pendingGuestClaim = null;
      if (!mounted) return;
      if (!_arena.isFinished) {
        _arena.applyRemoteFinish(winnerPlayerNumber: 2, reason: claim.reason);
        setState(() {});
      }
    } catch (_) {
      // The rules reject the claim when the host already finished the match
      // (for example our snapshot was still in flight). Read the real result.
      try {
        final latest = await _service.fetchMatch(_matchId);
        if (latest != null && latest.isFinished) {
          _pendingGuestClaim = null;
          if (mounted) {
            _matchDoc = latest;
            _applyGuestFinishFromDoc(latest);
            setState(() {});
          }
          return;
        }
        if (latest != null && latest.isAbandoned) {
          _pendingGuestClaim = null;
          if (mounted) _cancelWaitingForOpponent('The match was cancelled.');
          return;
        }
      } catch (_) {}
      // Otherwise keep it pending; the monitor timer retries.
    } finally {
      _claimInFlight = false;
    }
  }

  // ---------------------------------------------------------------------------
  // Timers
  // ---------------------------------------------------------------------------

  void _heartbeatTick() {
    if (_leaving || !_readyAnnounced || _pendingJoinRound != null) return;
    unawaited(_service.heartbeat(matchId: _matchId, uid: _localUid));
  }

  void _inputTick() {
    if (_isHost || _leaving || !_readyAnnounced) return;
    if (_pendingJoinRound != null) return;
    final move = _input.moveDir;
    final jump = _input.jumpSeq;
    final attack = _input.attackSeq;
    if (move == _sentMove && jump == _sentJump && attack == _sentAttack) {
      return;
    }
    _sentMove = move;
    _sentJump = jump;
    _sentAttack = attack;
    unawaited(
      _service.sendInput(
        matchId: _matchId,
        uid: _localUid,
        moveDir: move,
        jumpSeq: jump,
        attackSeq: attack,
      ),
    );
  }

  void _monitorTick() {
    if (_leaving || !mounted) return;
    if (_isHost) {
      _hostHub();
    } else {
      _guestHub();
    }
  }

  /// Host work that must run on timers as well as on stream events.
  void _hostHub() {
    if (!_isHost || _leaving) return;
    unawaited(_flushJoin());
    unawaited(_flushPendingHostFinish());
    unawaited(_flushPendingAbandon());
    unawaited(_flushPendingNextRound());

    final ready = _arena.arenaReady.value;
    if (!ready || !mounted) return;
    if (_arena.hud.value.errorMessage != null) return;

    final phase = _arena.phase;
    final now = DateTime.now();
    final guest = _opponentPresence;
    final seen = _opponentPresenceSeenAt;
    final guestGone = guest != null &&
        (guest.left ||
            (seen != null && now.difference(seen) > _staleAfter));

    if (phase == ArenaPhase.waiting) {
      if (_waitingCancelled != null) return;
      if (guestGone) {
        _cancelWaitingForOpponent(
          _opponentGoneReason() == 'opponent_left'
              ? 'Opponent left before the round started.'
              : 'Opponent stopped responding before the round started.',
        );
        return;
      }
      final waitingSince = _waitingSince;
      if (waitingSince != null && now.difference(waitingSince) > _waitTimeout) {
        _cancelWaitingForOpponent(
          guest == null
              ? 'Opponent did not join in time.'
              : 'Opponent was not ready in time.',
        );
        return;
      }
      _evaluateHostStart();
      return;
    }

    if (phase == ArenaPhase.countdown || phase == ArenaPhase.fighting) {
      if (guestGone) {
        final reason = _opponentGoneReason();
        _arena.finishByForfeit(winnerPlayerNumber: 1, reason: reason);
        _pendingHostFinish = _PendingHostFinish(
          round: _arena.round,
          winnerUid: _localUid,
          loserUid: _opponentUid,
          reason: reason,
        );
        _finishSyncError = null;
        unawaited(_flushPendingHostFinish());
      }
      return;
    }

    if (phase == ArenaPhase.finished) {
      _evaluateHostRematch();
    }
  }

  /// Guest work that must run on timers as well as on stream events.
  void _guestHub() {
    if (_isHost || _leaving) return;
    unawaited(_flushJoin());
    unawaited(_flushPendingRematchVote());
    unawaited(_flushGuestClaim());

    final ready = _arena.arenaReady.value;
    if (!ready || !mounted) return;
    if (_arena.hud.value.errorMessage != null) return;

    final phase = _arena.phase;
    final now = DateTime.now();
    final host = _opponentPresence;
    final hostGone = host != null && _opponentGoneNow;

    if (phase == ArenaPhase.waiting) {
      if (_waitingCancelled != null) return;
      if (hostGone) {
        _cancelWaitingForOpponent(
          _opponentGoneReason() == 'opponent_left'
              ? 'Opponent left before the round started.'
              : 'Opponent stopped responding before the round started.',
        );
        return;
      }
      final doc = _matchDoc;
      if (doc != null && doc.isFinished && doc.round == _arena.round) {
        _applyGuestFinishFromDoc(doc);
        return;
      }
      final waitingSince = _waitingSince;
      if (waitingSince != null && now.difference(waitingSince) > _waitTimeout) {
        _cancelWaitingForOpponent('The host did not start the round in time.');
      }
      return;
    }

    if (phase == ArenaPhase.finished) return;

    // Countdown or fighting: losing contact with the host mid-round means the
    // host forfeited (or disconnected), so the guest claims the round. The
    // security rules only accept this claim if the match is not already
    // finished, so a recorded KO result can never be overwritten.
    if (hostGone) {
      final doc = _matchDoc;
      if (doc != null && doc.isFinished) {
        _applyGuestFinishFromDoc(doc);
        return;
      }
      if (doc != null && doc.isAbandoned) {
        _cancelWaitingForOpponent('The match was cancelled.');
        return;
      }
      if (_pendingGuestClaim == null) {
        _pendingGuestClaim = _GuestClaim(
          round: _arena.round,
          reason: _opponentGoneReason(),
        );
        unawaited(_flushGuestClaim());
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Rounds & leaving
  // ---------------------------------------------------------------------------

  Future<void> _applyNewRoundFromDoc(OnlineMatch doc) async {
    final generation = ++_roundGeneration;
    _pendingHostFinish = null;
    _pendingNextRound = null;
    _pendingAbandon = false;
    _pendingGuestClaim = null;
    _pendingRematchVote = null;
    _rematchError = null;
    _nextRoundFailures = 0;
    _finishSyncError = null;
    _hostCountdownRound = null;
    if (mounted) {
      setState(() {
        _waitingCancelled = null;
      });
    }
    await _arena.loadNewRound(
      level: levelDefinition(doc.levelId),
      round: doc.round,
    );
    if (!mounted || generation != _roundGeneration) return;
    // _onArenaReady has already announced readiness for this round.
    if (_isHost) {
      _evaluateHostStart();
    } else {
      final latest = _matchDoc;
      if (latest != null &&
          latest.isFinished &&
          latest.round == _arena.round) {
        _applyGuestFinishFromDoc(latest);
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _confirmLeave() async {
    if (_leaving) return;
    final state = _arena.hud.value;
    final finished = state.errorMessage != null ||
        state.resultVisible ||
        _waitingCancelled != null;
    if (finished) {
      await _leave();
      return;
    }
    final roundActive = _arena.phase == ArenaPhase.countdown ||
        _arena.phase == ArenaPhase.fighting;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(roundActive ? 'FORFEIT MATCH?' : 'LEAVE MATCH?'),
        content: Text(
          roundActive
              ? 'Leaving now counts as a forfeit. Your opponent wins the round.'
              : 'Leaving now cancels the match before the round starts.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('STAY'),
          ),
          PixelButton(
            label: roundActive ? 'FORFEIT' : 'LEAVE',
            icon: Icons.exit_to_app_rounded,
            style: PixelButtonStyle.danger,
            compact: true,
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (confirmed == true) {
      await _leave();
    } else {
      _refocus();
    }
  }

  Future<void> _leave() async {
    if (_leaving) return;
    _leaving = true;
    _leftIntentionally = true;
    _monitorTimer?.cancel();
    _heartbeatTimer?.cancel();
    _inputTimer?.cancel();
    _input.clearHeld();
    await _matchSub?.cancel();
    await _presenceSub?.cancel();
    await _stateSub?.cancel();

    try {
      if (_isHost) {
        final ready = _arena.arenaReady.value;
        final phase = _arena.phase;
        final doc = _matchDoc;
        if (ready && _arena.hud.value.errorMessage == null) {
          if (phase == ArenaPhase.finished) {
            // The result is already recorded (or the pending retry covers it
            // while this call runs): nothing to forfeit.
            final pending = _pendingHostFinish;
            if (pending != null) {
              try {
                await _service.hostFinishMatch(
                  matchId: _matchId,
                  winnerUid: pending.winnerUid,
                  loserUid: pending.loserUid,
                  reason: pending.reason,
                );
              } catch (_) {}
            }
          } else if (phase == ArenaPhase.countdown ||
              phase == ArenaPhase.fighting) {
            // Host quits mid-round: the guest wins by forfeit.
            await _service.hostFinishMatch(
              matchId: _matchId,
              winnerUid: _opponentUid,
              loserUid: _localUid,
              reason: 'opponent_left',
            );
          } else {
            // Waiting for the round to start: cancel without recording stats.
            if (doc == null || (!doc.isFinished && !doc.isAbandoned)) {
              await _service.hostAbandonMatch(matchId: _matchId);
            }
          }
        }
      }
      await _service.markLeft(matchId: _matchId, uid: _localUid);
    } catch (_) {
      // Presence expiry lets the other side detect the exit anyway.
    }
    if (!mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  // ---------------------------------------------------------------------------
  // Keyboard
  // ---------------------------------------------------------------------------

  KeyEventResult _onKeyEvent(KeyEvent event) {
    if (_leaving) return KeyEventResult.ignored;
    return _input.handleKeyEvent(event)
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  Widget _spinnerNote(String text, {Color color = AppColors.muted, bool spinner = true}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (spinner) ...[
          const SizedBox(
            width: 13,
            height: 13,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(color: color, fontSize: 12, height: 1.35),
          ),
        ),
      ],
    );
  }

  Widget _buildResultFooter(ArenaHudState state) {
    final nextRound = state.round + 1;
    final voted = _localRematchVote >= nextRound;

    Widget textNote(String text, {Color color = AppColors.muted}) {
      return Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(color: color, fontSize: 12, height: 1.4),
      );
    }

    if (_isHost && _finishSyncError != null && _pendingHostFinish != null) {
      return textNote(
        'Could not save the result yet: $_finishSyncError Retrying…',
        color: AppColors.crimson,
      );
    }
    if (_isHost && _pendingHostFinish != null) {
      return _spinnerNote('Saving the match result…');
    }
    if (_rematchError != null) {
      return textNote(
        'Rematch could not start: $_rematchError',
        color: AppColors.crimson,
      );
    }
    if (_isHost && _pendingNextRound != null) {
      return _spinnerNote('Starting round $nextRound on a new stage…');
    }
    if (_opponentGoneNow) {
      return textNote('Opponent left the match. Rematch is unavailable.');
    }
    if (voted) {
      return _spinnerNote('Rematch vote sent. Waiting for $_opponentName…');
    }
    return textNote(
      'Both fighters must choose Rematch. The next round is played on a new '
      'random stage.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final showTouch = _usesTouchControls;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        unawaited(_confirmLeave());
      },
      child: Scaffold(
        backgroundColor: AppColors.bgDeep,
        body: KeyboardListener(
          focusNode: _focusNode,
          autofocus: true,
          onKeyEvent: _onKeyEvent,
          child: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _focusNode.requestFocus,
                child: GameWidget<ArenaGame>(
                  game: _arena,
                  loadingBuilder: (context) => const ColoredBox(
                    color: Color(0xFF07060D),
                    child: PixelLoading(message: 'LOADING ARENA'),
                  ),
                  errorBuilder: (context, error) => ColoredBox(
                    color: const Color(0xFF07060D),
                    child: ArenaMessageOverlay(
                      title: 'ARENA ERROR',
                      subtitle: '$error',
                      titleColor: AppColors.crimson,
                      icon: '!',
                      actions: [
                        PixelButton(
                          label: 'MAIN MENU',
                          icon: Icons.home_rounded,
                          style: PixelButtonStyle.primary,
                          onPressed: () => unawaited(_leave()),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              ValueListenableBuilder<ArenaHudState>(
                valueListenable: _arena.hud,
                builder: (context, state, _) {
                  final localIsP1 = state.localPlayerNumber == 1;
                  final opponentName = localIsP1 ? state.p2Name : state.p1Name;
                  final resultView = state.resultVisible
                      ? describeArenaResult(state, opponentName: opponentName)
                      : null;
                  final ready = _arena.arenaReady.value;
                  final failed = state.errorMessage != null;
                  final waitingForOpponent = ready &&
                      !failed &&
                      state.waitingForOpponent &&
                      _waitingCancelled == null &&
                      !_arena.isFinished;
                  final nextRound = state.round + 1;
                  final voted = _localRematchVote >= nextRound;
                  final opponentGone = _opponentGoneNow;
                  final canRematch = !voted &&
                      !opponentGone &&
                      !(_isHost && _pendingNextRound != null) &&
                      _arena.phase == ArenaPhase.finished;
                  final showTouchNow = showTouch &&
                      ready &&
                      !failed &&
                      !waitingForOpponent &&
                      !state.resultVisible &&
                      state.countdownSeconds == null &&
                      _waitingCancelled == null;

                  final String waitingSubtitle;
                  if (!_readyAnnounced) {
                    waitingSubtitle = 'Preparing the arena…';
                  } else if (_isHost) {
                    waitingSubtitle = 'Round ${state.round} is ready. '
                        'Waiting for $opponentName to load in…';
                  } else {
                    waitingSubtitle = 'Waiting for the host to start '
                        'round ${state.round}…';
                  }

                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: SafeArea(
                          bottom: false,
                          child: MatchHud(
                            state: state,
                            pauseEnabled: false,
                          ),
                        ),
                      ),
                      if (showTouchNow)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: TouchControls(input: _input),
                        ),
                      if (!waitingForOpponent &&
                          _waitingCancelled == null &&
                          resultView == null &&
                          state.countdownSeconds != null)
                        CountdownBanner(seconds: state.countdownSeconds!),
                      if (!waitingForOpponent &&
                          _waitingCancelled == null &&
                          resultView == null &&
                          state.fightBanner)
                        const FightBanner(),
                      if (_waitingCancelled != null)
                        ArenaMessageOverlay(
                          title: 'MATCH CANCELLED',
                          subtitle: _waitingCancelled,
                          titleColor: AppColors.crimson,
                          icon: '!',
                          actions: [
                            PixelButton(
                              label: 'MAIN MENU',
                              icon: Icons.home_rounded,
                              style: PixelButtonStyle.primary,
                              onPressed: () => unawaited(_leave()),
                            ),
                          ],
                        )
                      else if (failed)
                        ArenaMessageOverlay(
                          title: 'ARENA ERROR',
                          subtitle: state.errorMessage,
                          titleColor: AppColors.crimson,
                          icon: '!',
                          actions: [
                            PixelButton(
                              label: 'MAIN MENU',
                              icon: Icons.home_rounded,
                              style: PixelButtonStyle.primary,
                              onPressed: () => unawaited(_leave()),
                            ),
                          ],
                        )
                      else if (resultView != null)
                        ArenaMessageOverlay(
                          title: resultView.title,
                          subtitle: resultView.subtitle,
                          titleColor: resultView.color,
                          icon: resultView.glyph,
                          footer: _buildResultFooter(state),
                          actions: [
                            PixelButton(
                              label: voted
                                  ? 'REMATCH SENT'
                                  : (opponentGone
                                      ? 'OPPONENT LEFT'
                                      : 'REMATCH'),
                              icon: voted
                                  ? Icons.hourglass_top_rounded
                                  : Icons.replay_rounded,
                              style: PixelButtonStyle.primary,
                              onPressed: canRematch ? _requestRematch : null,
                            ),
                            PixelButton(
                              label: 'MAIN MENU',
                              icon: Icons.home_rounded,
                              style: PixelButtonStyle.secondary,
                              onPressed: () => unawaited(_leave()),
                            ),
                          ],
                        )
                      else if (waitingForOpponent)
                        ArenaMessageOverlay(
                          title: 'WAITING FOR OPPONENT',
                          subtitle: waitingSubtitle,
                          titleColor: AppColors.sky,
                          footer: _spinnerNote(
                            'Keep this screen open. The round begins with a '
                            '3-2-1 countdown once both fighters are ready.',
                            spinner: false,
                          ),
                          actions: [
                            PixelButton(
                              label: 'LEAVE MATCH',
                              icon: Icons.exit_to_app_rounded,
                              style: PixelButtonStyle.danger,
                              onPressed: () => unawaited(_leave()),
                            ),
                          ],
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
