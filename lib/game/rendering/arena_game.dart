import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame_tiled/flame_tiled.dart';
import 'package:flutter/foundation.dart';

import '../../data/character_definitions.dart';
import '../../data/level_definitions.dart';
import '../input/player_input.dart';
import '../simulation/arena_spec.dart';
import '../simulation/bot_controller.dart';
import '../simulation/character_state.dart';
import '../simulation/combat_system.dart';
import '../simulation/fighter_intent.dart';
import '../simulation/match_simulation.dart';
import 'character_animations.dart';
import 'fighter_component.dart';
import 'fighter_shadow.dart';
import 'floating_damage_number.dart';

enum ArenaMode {
  /// Local player vs. AI bot. Owns the authoritative simulation.
  offline,

  /// Online player 1: owns the authoritative simulation and publishes
  /// snapshots for the guest.
  onlineHost,

  /// Online player 2: renders host snapshots and forwards input to the host.
  onlineGuest,
}

enum ArenaPhase { waiting, countdown, fighting, finished }

class ArenaConfig {
  const ArenaConfig({
    required this.mode,
    required this.level,
    required this.p1Character,
    required this.p2Character,
    required this.p1Name,
    required this.p2Name,
    this.startingRound = 1,
    this.difficulty = BotDifficulty.medium,
    this.randomSeed,
  });

  final ArenaMode mode;
  final LevelDefinition level;
  final CharacterId p1Character;
  final CharacterId p2Character;
  final String p1Name;
  final String p2Name;
  final int startingRound;
  final BotDifficulty difficulty;
  final int? randomSeed;
}

class ArenaResult {
  const ArenaResult({
    required this.round,
    required this.winnerPlayerNumber,
    required this.finishReason,
  });

  final int round;
  final int? winnerPlayerNumber;
  final String finishReason;
}

/// Immutable HUD model published through [ArenaGame.hud].
class ArenaHudState {
  const ArenaHudState({
    required this.p1Name,
    required this.p2Name,
    required this.p1Character,
    required this.p2Character,
    required this.p1Health,
    required this.p2Health,
    required this.p1MaxHealth,
    required this.p2MaxHealth,
    required this.round,
    required this.elapsedSeconds,
    required this.countdownSeconds,
    required this.waitingForOpponent,
    required this.fightBanner,
    required this.paused,
    required this.resultVisible,
    required this.winnerPlayerNumber,
    required this.finishReason,
    required this.localPlayerNumber,
    required this.errorMessage,
  });

  final String p1Name;
  final String p2Name;
  final CharacterId p1Character;
  final CharacterId p2Character;
  final int p1Health;
  final int p2Health;
  final int p1MaxHealth;
  final int p2MaxHealth;
  final int round;
  final int elapsedSeconds;

  /// 3, 2, 1 while the pre-round countdown runs; null otherwise.
  final int? countdownSeconds;
  final bool waitingForOpponent;

  /// True briefly right after the countdown ends ("FIGHT!").
  final bool fightBanner;
  final bool paused;

  /// True once the knockout animation has finished and the result panel
  /// should be shown.
  final bool resultVisible;

  /// 1 or 2 for a knockout; null while fighting or for a draw.
  final int? winnerPlayerNumber;

  /// `ko`, `draw`, `opponent_left`, `opponent_disconnected` or null.
  final String? finishReason;
  final int localPlayerNumber;
  final String? errorMessage;

  bool get isDraw => finishReason == 'draw';

  @override
  bool operator ==(Object other) {
    return other is ArenaHudState &&
        other.p1Name == p1Name &&
        other.p2Name == p2Name &&
        other.p1Character == p1Character &&
        other.p2Character == p2Character &&
        other.p1Health == p1Health &&
        other.p2Health == p2Health &&
        other.p1MaxHealth == p1MaxHealth &&
        other.p2MaxHealth == p2MaxHealth &&
        other.round == round &&
        other.elapsedSeconds == elapsedSeconds &&
        other.countdownSeconds == countdownSeconds &&
        other.waitingForOpponent == waitingForOpponent &&
        other.fightBanner == fightBanner &&
        other.paused == paused &&
        other.resultVisible == resultVisible &&
        other.winnerPlayerNumber == winnerPlayerNumber &&
        other.finishReason == finishReason &&
        other.localPlayerNumber == localPlayerNumber &&
        other.errorMessage == errorMessage;
  }

  @override
  int get hashCode => Object.hashAll([
        p1Name,
        p2Name,
        p1Character,
        p2Character,
        p1Health,
        p2Health,
        p1MaxHealth,
        p2MaxHealth,
        round,
        elapsedSeconds,
        countdownSeconds,
        waitingForOpponent,
        fightBanner,
        paused,
        resultVisible,
        winnerPlayerNumber,
        finishReason,
        localPlayerNumber,
        errorMessage,
      ]);
}

/// Flame game that renders one Tiled arena and its two fighters.
///
/// Offline and online-host modes drive a [MatchSimulation] and mirror it into
/// [FighterComponent]s; online-guest mode renders host snapshots instead.
class ArenaGame extends FlameGame {
  ArenaGame({required this.config, FighterInputState? input})
      : input = input ?? FighterInputState();

  final ArenaConfig config;

  /// Local keyboard / touch input. Read by offline and host modes; the online
  /// guest serialises its counters to the host.
  final FighterInputState input;

  /// True once the current arena (Tiled level + fighters) has finished
  /// loading (successfully or with [ArenaHudState.errorMessage]). Online
  /// screens wait for this before starting the handshake / countdown.
  final ValueNotifier<bool> arenaReady = ValueNotifier<bool>(false);

  /// HUD state observed by the Flutter overlay.
  final ValueNotifier<ArenaHudState> hud = ValueNotifier<ArenaHudState>(
    const ArenaHudState(
      p1Name: '',
      p2Name: '',
      p1Character: CharacterId.knight,
      p2Character: CharacterId.knight,
      p1Health: 100,
      p2Health: 100,
      p1MaxHealth: 100,
      p2MaxHealth: 100,
      round: 1,
      elapsedSeconds: 0,
      countdownSeconds: null,
      waitingForOpponent: false,
      fightBanner: false,
      paused: false,
      resultVisible: false,
      winnerPlayerNumber: null,
      finishReason: null,
      localPlayerNumber: 1,
      errorMessage: null,
    ),
  );

  /// Host callback: publish this snapshot (plus countdown) for the guest.
  void Function(MatchSnapshot snapshot, double countdown)? onPublishSnapshot;

  /// Offline / host callback fired exactly once when a round ends normally.
  void Function(ArenaResult result)? onRoundFinished;

  ArenaMode get mode => config.mode;
  LevelDefinition get level => _level;
  int get round => _round;
  ArenaPhase get phase => _phase;
  bool get isPaused => _paused;
  bool get isFinished => _phase == ArenaPhase.finished;
  bool get resultVisible => _resultVisible;
  ArenaSpec get arena => _arena;

  /// Read-only view of the authoritative simulation (offline and host only).
  MatchSimulation? get simulation => _sim;

  late LevelDefinition _level;
  late ArenaSpec _arena;
  late int _round;
  late CharacterId _p1Character;
  late CharacterId _p2Character;

  CameraComponent? _camera;
  TiledComponent? _tiled;
  FighterComponent? _p1View;
  FighterComponent? _p2View;
  FighterShadow? _p1Shadow;
  FighterShadow? _p2Shadow;

  MatchSimulation? _sim;
  BotController? _bot;

  ArenaPhase _phase = ArenaPhase.waiting;
  double _countdown = 0;
  double _guestCountdown = 0;
  double _fightBannerTimer = 0;
  double _resultDelay = 0;
  bool _paused = false;
  bool _resultVisible = false;
  int? _winnerPlayerNumber;
  String? _finishReason;
  String? _errorMessage;

  // Guest-only snapshot driven display state.
  bool _hasSnapshot = false;
  bool _guestFightAnnounced = false;
  bool _guestFinished = false;
  int _guestP1Health = 100;
  int _guestP2Health = 100;
  double _guestElapsed = 0;

  // Local input edge detection.
  int _seenJumpSeq = 0;
  int _seenAttackSeq = 0;

  // Remote (guest) input edge detection on the host.
  int _guestMoveDir = 0;
  int _lastGuestJumpSeq = 0;
  int _lastGuestAttackSeq = 0;
  bool _guestInputSeeded = false;
  bool _guestJumpPending = false;
  bool _guestAttackPending = false;

  // Snapshot publishing (host).
  double _publishTimer = 0;
  int _publishSeq = 0;

  int _loadGeneration = 0;
  double _lastFitZoom = -1;
  double _lastFitW = -1;
  double _lastFitH = -1;

  @override
  Color backgroundColor() => const Color(0xFF07060D);

  @override
  Future<void> onLoad() async {
    _level = config.level;
    _arena = ArenaSpec.fromLevel(_level);
    _round = config.startingRound;
    _p1Character = config.p1Character;
    _p2Character = config.p2Character;

    _camera = CameraComponent(world: world);
    _camera!.viewfinder.anchor = Anchor.topLeft;
    _fitCamera(force: true);
    add(_camera!);

    final generation = ++_loadGeneration;
    await _buildRound(generation);
    if (generation != _loadGeneration) return;

    if (config.mode == ArenaMode.offline) {
      _beginCountdown(3.0);
    } else {
      _phase = ArenaPhase.waiting;
    }
    _publishHud(force: true);
    arenaReady.value = true;
  }

  // ---------------------------------------------------------------------------
  // Arena construction
  // ---------------------------------------------------------------------------

  /// (Re)builds the Tiled level, fighter views and — for offline/host — a new
  /// simulation. [generation] guards against a superseded async load.
  Future<void> _buildRound(int generation) async {
    try {
      final tiled = await TiledComponent.load(
        _level.tmxFile,
        Vector2.all(_level.tileSize),
      );
      if (generation != _loadGeneration) return;
      final anims1 = await CharacterAnimations.load(_p1Character);
      final anims2 = await CharacterAnimations.load(_p2Character);
      if (generation != _loadGeneration) return;

      _tiled = tiled;
      world.add(tiled);

      _p1View = FighterComponent(animations: anims1, worldScale: _arena.scale);
      _p2View = FighterComponent(animations: anims2, worldScale: _arena.scale);
      _p1Shadow = FighterShadow();
      _p2Shadow = FighterShadow();
      if (config.mode == ArenaMode.onlineGuest) {
        _p1View!.setSmoothing(true);
        _p2View!.setSmoothing(true);
      }
      world.addAll([_p1Shadow!, _p2Shadow!, _p1View!, _p2View!]);

      if (config.mode == ArenaMode.onlineGuest) {
        _sim = null;
        _bot = null;
        _seedGuestViews();
      } else {
        _sim = MatchSimulation.forArena(
          arena: _arena,
          p1Character: _p1Character,
          p2Character: _p2Character,
        )..round = _round;
        _sim!.started = false;
        _bot = config.mode == ArenaMode.offline
            ? BotController(
                difficulty: config.difficulty,
                random: config.randomSeed == null
                    ? null
                    : math.Random(config.randomSeed! + _round * 17),
              )
            : null;
        _syncViewsFromSim();
      }
      _fitCamera(force: true);
    } catch (error) {
      if (generation != _loadGeneration) return;
      _errorMessage = 'Could not load arena "${_level.displayName}": $error';
      _publishHud(force: true);
    }
  }

  void _seedGuestViews() {
    _p1View?.resetForRound(
      x: _arena.spawnP1X,
      y: _arena.groundY,
      facing: 1,
    );
    _p2View?.resetForRound(
      x: _arena.spawnP2X,
      y: _arena.groundY,
      facing: -1,
    );
    _updateGuestShadows();
  }

  void _disposeRoundComponents() {
    for (final number in world.children.whereType<FloatingDamageNumber>().toList()) {
      number.removeFromParent();
    }
    _tiled?.removeFromParent();
    _p1View?.removeFromParent();
    _p2View?.removeFromParent();
    _p1Shadow?.removeFromParent();
    _p2Shadow?.removeFromParent();
    _tiled = null;
    _p1View = null;
    _p2View = null;
    _p1Shadow = null;
    _p2Shadow = null;
    _sim = null;
    _bot = null;
  }

  void _resetRoundState() {
    _phase = ArenaPhase.waiting;
    _countdown = 0;
    _guestCountdown = 0;
    _fightBannerTimer = 0;
    _resultDelay = 0;
    _resultVisible = false;
    _winnerPlayerNumber = null;
    _finishReason = null;
    _errorMessage = null;
    _hasSnapshot = false;
    _guestFightAnnounced = false;
    _guestFinished = false;
    _guestP1Health = characterDefinition(_p1Character).stats.maxHealth;
    _guestP2Health = characterDefinition(_p2Character).stats.maxHealth;
    _displayedP1Health = _guestP1Health;
    _displayedP2Health = _guestP2Health;
    _guestElapsed = 0;
    _guestInputSeeded = false;
    _guestMoveDir = 0;
    _guestJumpPending = false;
    _guestAttackPending = false;
    _publishTimer = 0;
    _publishSeq = 0;
  }

  void _fitCamera({bool force = false}) {
    final cam = _camera;
    if (cam == null) return;
    if (!force &&
        _lastFitW == size.x &&
        _lastFitH == size.y &&
        _lastFitZoom == _arena.scale) {
      return;
    }
    if (size.x <= 0 || size.y <= 0) return;
    final zoom = math.min(size.x / _arena.width, size.y / _arena.height);
    if (zoom <= 0) return;
    cam.viewfinder.zoom = zoom;
    cam.viewfinder.position.setValues(_arena.width / 2, _arena.height / 2);
    debugPrint('===== FIT CAMERA =====');
    debugPrint('Canvas: $size');
    debugPrint('Arena: ${_arena.width} x ${_arena.height}');
    debugPrint('Zoom: ${cam.viewfinder.zoom}');
    debugPrint('Position: ${cam.viewfinder.position}');
    debugPrint('======================');
    _lastFitW = size.x;
    _lastFitH = size.y;
    _lastFitZoom = _arena.scale;
  }
  // ---------------------------------------------------------------------------
  // Public round controls
  // ---------------------------------------------------------------------------

  /// Starts the 3-2-1 countdown for offline or online-host mode.
  void beginCountdown(double seconds) => _beginCountdown(seconds);

  void _beginCountdown(double seconds) {
    if (config.mode == ArenaMode.onlineGuest) return;
    _phase = ArenaPhase.countdown;
    _countdown = seconds;
    _fightBannerTimer = 0;
    _resultDelay = 0;
    _resultVisible = false;
    _winnerPlayerNumber = null;
    _finishReason = null;
    _publishTimer = 0;
    _seenJumpSeq = input.jumpSeq;
    _seenAttackSeq = input.attackSeq;
    _guestJumpPending = false;
    _guestAttackPending = false;
    if (_sim != null) {
      _sim!.started = false;
      _syncViewsFromSim();
    }
    _publishHud(force: true);
  }

  /// Offline rematch: fresh actors, reset bot and a new countdown.
  void restartOfflineRound() {
    if (config.mode != ArenaMode.offline || _errorMessage != null) return;
    _round++;
    _resetRoundState();
    _sim = MatchSimulation.forArena(
      arena: _arena,
      p1Character: _p1Character,
      p2Character: _p2Character,
    )..round = _round;
    _sim!.started = false;
    _bot = BotController(
      difficulty: config.difficulty,
      random: config.randomSeed == null
          ? null
          : math.Random(config.randomSeed! + _round * 17),
    );
    _syncViewsFromSim();
    _beginCountdown(3.0);
  }

  /// Online new round (initial rematch or level switch): swaps the arena,
  /// rebuilds fighters and resets all round flags. Both roles call this when
  /// the match document's round/level changes.
  Future<void> loadNewRound({
    required LevelDefinition level,
    required int round,
  }) async {
    if (config.mode == ArenaMode.offline) return;
    final generation = ++_loadGeneration;
    arenaReady.value = false;
    _disposeRoundComponents();
    _level = level;
    _arena = ArenaSpec.fromLevel(level);
    _round = round;
    _resetRoundState();
    _inputRoundReset();
    await _buildRound(generation);
    if (generation != _loadGeneration) return;
    _publishHud(force: true);
    arenaReady.value = true;
  }

  void _inputRoundReset() {
    _publishTimer = 0;
  }

  /// Pause is only allowed in offline mode. Online play never freezes for one
  /// side while the other keeps fighting.
  void setPaused(bool value) {
    if (config.mode != ArenaMode.offline) return;
    if (_paused == value) return;
    _paused = value;
    _publishHud(force: true);
  }

  void togglePause() => setPaused(!_paused);

  // ---------------------------------------------------------------------------
  // Host-authoritative remote input / forfeits / snapshots
  // ---------------------------------------------------------------------------

  /// Host-only: sets the remote input baseline from the guest's latest
  /// presence without emitting a jump/attack edge.
  ///
  /// Called right before the countdown so counter values left over from the
  /// previous round can never trigger phantom inputs, while still letting the
  /// very first jump/attack after the countdown be detected as an increase.
  void primeGuestInput({
    required int moveDir,
    required int jumpSeq,
    required int attackSeq,
  }) {
    if (config.mode != ArenaMode.onlineHost) return;
    _guestInputSeeded = true;
    _lastGuestJumpSeq = jumpSeq;
    _lastGuestAttackSeq = attackSeq;
    _guestMoveDir = moveDir.clamp(-1, 1);
    _guestJumpPending = false;
    _guestAttackPending = false;
  }

  /// Feeds the guest's latest presence input to the host simulation.
  ///
  /// The first call after a round reset only records the counters as a
  /// baseline, so counter values left over from the previous round can never
  /// trigger phantom jumps or attacks.
  void updateGuestInput({
    required int moveDir,
    required int jumpSeq,
    required int attackSeq,
  }) {
    if (config.mode != ArenaMode.onlineHost) return;
    if (!_guestInputSeeded) {
      _guestInputSeeded = true;
      _lastGuestJumpSeq = jumpSeq;
      _lastGuestAttackSeq = attackSeq;
      _guestMoveDir = moveDir;
      _guestJumpPending = false;
      _guestAttackPending = false;
      return;
    }
    if (jumpSeq > _lastGuestJumpSeq) _guestJumpPending = true;
    if (attackSeq > _lastGuestAttackSeq) _guestAttackPending = true;
    _lastGuestJumpSeq = jumpSeq;
    _lastGuestAttackSeq = attackSeq;
    _guestMoveDir = moveDir.clamp(-1, 1);
  }

  /// Host-only: ends the round because the guest left or timed out.
  void finishByForfeit({required int? winnerPlayerNumber, required String reason}) {
    if (config.mode != ArenaMode.onlineHost) return;
    final sim = _sim;
    if (sim == null || sim.finished) return;
    sim.forceFinish(winnerPlayerNumber: winnerPlayerNumber, reason: reason);
    _handleLocalFinish(reasonOverride: reason, notifyCallback: false);
  }

  void _handleLocalFinish({
    String? reasonOverride,
    bool notifyCallback = true,
  }) {
    final sim = _sim;
    if (sim == null) return;
    _phase = ArenaPhase.finished;
    _winnerPlayerNumber = sim.winnerPlayerNumber;
    _finishReason = reasonOverride ?? sim.finishReason ?? 'ko';
    _resultDelay = _deathDisplayDelay(sim);
    _publishTimer = 0.35;
    _syncViewsFromSim();
    if (config.mode == ArenaMode.onlineHost) {
      _publishNow();
    }
    _publishHud(force: true);
    if (notifyCallback) {
      onRoundFinished?.call(
        ArenaResult(
          round: _round,
          winnerPlayerNumber: _winnerPlayerNumber,
          finishReason: _finishReason!,
        ),
      );
    }
  }

  void _publishNow({double countdown = 0}) {
    if (config.mode != ArenaMode.onlineHost) return;
    final sim = _sim;
    if (sim == null) return;
    sim.round = _round;
    final snapshot = MatchSnapshot(
      round: _round,
      seq: _publishSeq++,
      time: sim.elapsed,
      p1: sim.p1.toSnapshot(),
      p2: sim.p2.toSnapshot(),
      finished: sim.finished,
      winnerPlayerNumber: sim.winnerPlayerNumber,
      finishReason: sim.finishReason,
    );
    final cd = countdown <= 0 ? 0.0 : countdown;
    onPublishSnapshot?.call(snapshot, cd);
  }

  void _maybePublish(double step, {required double countdown}) {
    if (config.mode != ArenaMode.onlineHost) return;
    _publishTimer -= step;
    if (_publishTimer > 0) return;
    final finished = _sim?.finished ?? false;
    _publishTimer = finished ? 0.35 : 0.05;
    _publishNow(countdown: countdown);
  }

  // ---------------------------------------------------------------------------
  // Guest snapshot ingestion
  // ---------------------------------------------------------------------------

  /// Applies a host snapshot. [countdown] is the host's remaining pre-round
  /// countdown (0 once fighting).
  void applyRemoteSnapshot(MatchSnapshot snapshot, double countdown) {
    if (config.mode != ArenaMode.onlineGuest) return;
    if (snapshot.round != _round) return;
    // A stale non-final snapshot must never pull the guest out of a finished
    // round (for example one that arrived after a match-doc forfeit finish).
    if (_guestFinished && !snapshot.finished) return;
    final p1v = _p1View;
    final p2v = _p2View;
    if (p1v == null || p2v == null) return;

    final first = !_hasSnapshot;
    _hasSnapshot = true;
    _guestP1Health = snapshot.p1.health;
    _guestP2Health = snapshot.p2.health;
    _guestElapsed = snapshot.time;
    _guestCountdown = math.max(0, countdown);

    if (snapshot.finished) {
      if (!_guestFinished) {
        _guestFinished = true;
        _phase = ArenaPhase.finished;
        _winnerPlayerNumber = snapshot.winnerPlayerNumber;
        _finishReason = snapshot.finishReason ?? 'ko';
        _resultDelay = _delayFromSnapshot(snapshot);
      }
    } else if (_guestCountdown > 0) {
      _phase = ArenaPhase.countdown;
      _fightBannerTimer = 0;
    } else {
      if (!_guestFightAnnounced) {
        _guestFightAnnounced = true;
        _fightBannerTimer = 0.9;
      }
      _phase = ArenaPhase.fighting;
    }

    p1v.applySnapshot(snapshot.p1, snapPosition: first);
    p2v.applySnapshot(snapshot.p2, snapPosition: first);

    // Damage numbers and hit flashes inferred from health drops.
    if (!first) {
      if (snapshot.p1.health < _displayedP1Health) {
        _spawnDamage(
          amount: _displayedP1Health - snapshot.p1.health,
          x: snapshot.p1.x,
          y: snapshot.p1.y - characterDefinition(_p1Character).stats.bodyHeight * _arena.scale * 0.65,
          fatal: snapshot.p1.health == 0,
        );
        p1v.triggerFlash();
      }
      if (snapshot.p2.health < _displayedP2Health) {
        _spawnDamage(
          amount: _displayedP2Health - snapshot.p2.health,
          x: snapshot.p2.x,
          y: snapshot.p2.y - characterDefinition(_p2Character).stats.bodyHeight * _arena.scale * 0.65,
          fatal: snapshot.p2.health == 0,
        );
        p2v.triggerFlash();
      }
    }
    _displayedP1Health = snapshot.p1.health;
    _displayedP2Health = snapshot.p2.health;
    _publishHud();
  }

  int _displayedP1Health = 100;
  int _displayedP2Health = 100;

  /// Guest-only: the match document finished but no finishing snapshot arrived
  /// (for example the host forfeited or disconnected). Makes the losing
  /// fighter fall and shows the result panel after a short beat.
  void applyRemoteFinish({required int? winnerPlayerNumber, required String reason}) {
    if (config.mode != ArenaMode.onlineGuest) return;
    if (_guestFinished) return;
    final p1v = _p1View;
    final p2v = _p2View;
    if (p1v == null || p2v == null) return;
    _guestFinished = true;
    _phase = ArenaPhase.finished;
    _winnerPlayerNumber = winnerPlayerNumber;
    _finishReason = reason;
    _resultDelay = 0.9;
    if (winnerPlayerNumber == 2) {
      p1v.applyToken('dead');
      _guestP1Health = 0;
    } else if (winnerPlayerNumber == 1) {
      p2v.applyToken('dead');
      _guestP2Health = 0;
    } else {
      p1v.applyToken('dead');
      p2v.applyToken('dead');
      _guestP1Health = 0;
      _guestP2Health = 0;
    }
    _publishHud(force: true);
  }

  double _delayFromSnapshot(MatchSnapshot snapshot) {
    var longest = 0.0;
    if (snapshot.p1.state == CharacterState.dead) {
      longest = math.max(longest, deadAnimationDuration(_p1Character));
    }
    if (snapshot.p2.state == CharacterState.dead) {
      longest = math.max(longest, deadAnimationDuration(_p2Character));
    }
    return (longest + 0.30).clamp(0.6, 1.7);
  }

  double _deathDisplayDelay(MatchSimulation sim) {
    var longest = 0.0;
    if (!sim.p1.alive) {
      longest = math.max(longest, deadAnimationDuration(_p1Character));
    }
    if (!sim.p2.alive) {
      longest = math.max(longest, deadAnimationDuration(_p2Character));
    }
    return (longest + 0.30).clamp(0.6, 1.7);
  }

  // ---------------------------------------------------------------------------
  // Frame loop
  // ---------------------------------------------------------------------------

  @override
  void update(double dt) {
    if (_paused) return;
    _fitCamera();
    super.update(dt);
    if (_errorMessage != null) return;
    final step = dt > 0.1 ? 0.1 : dt;
    if (config.mode == ArenaMode.onlineGuest) {
      _updateGuest(step);
    } else {
      _updateLocal(step);
    }
    _publishHud();
  }

  void _updateLocal(double step) {
    final sim = _sim;
    if (sim == null) return;

    if (_phase == ArenaPhase.countdown) {
      _countdown = math.max(0, _countdown - step);
      if (_countdown <= 0) {
        _countdown = 0;
        _phase = ArenaPhase.fighting;
        sim.started = true;
        _fightBannerTimer = 0.9;
        _seenJumpSeq = input.jumpSeq;
        _seenAttackSeq = input.attackSeq;
        _guestJumpPending = false;
        _guestAttackPending = false;
        // Any input the guest pressed during the countdown is dropped here,
        // so the round always starts from a neutral state for both fighters.
      } else {
        _syncViewsFromSim();
        _maybePublish(step, countdown: _countdown);
        return;
      }
    }

    if (_fightBannerTimer > 0) {
      _fightBannerTimer = math.max(0, _fightBannerTimer - step);
    }

    if (_phase == ArenaPhase.fighting && !sim.finished) {
      final p1Intent = _consumeLocalIntent();
      final FighterIntent p2Intent;
      if (_bot != null) {
        p2Intent = _bot!.nextIntent(step, self: sim.p2, opponent: sim.p1);
      } else {
        p2Intent = _consumeGuestIntent();
      }
      final events = sim.step(step, p1Intent: p1Intent, p2Intent: p2Intent);
      _handleHitEvents(events);
      _syncViewsFromSim();
      if (sim.finished) {
        _handleLocalFinish();
        return;
      }
      _maybePublish(step, countdown: 0);
    } else if (_phase == ArenaPhase.finished) {
      _maybePublish(step, countdown: 0);
      if (!_resultVisible) {
        _resultDelay -= step;
        if (_resultDelay <= 0) {
          _resultVisible = true;
          _publishHud(force: true);
        }
      }
    }
  }

  FighterIntent _consumeLocalIntent() {
    final jump = input.jumpSeq != _seenJumpSeq;
    final attack = input.attackSeq != _seenAttackSeq;
    _seenJumpSeq = input.jumpSeq;
    _seenAttackSeq = input.attackSeq;
    return FighterIntent(
      moveDir: input.moveDir,
      jumpPressed: jump,
      attackPressed: attack,
    );
  }

  FighterIntent _consumeGuestIntent() {
    final jump = _guestJumpPending;
    final attack = _guestAttackPending;
    _guestJumpPending = false;
    _guestAttackPending = false;
    return FighterIntent(
      moveDir: _guestMoveDir,
      jumpPressed: jump,
      attackPressed: attack,
    );
  }

  void _updateGuest(double step) {
    if (_fightBannerTimer > 0) {
      _fightBannerTimer = math.max(0, _fightBannerTimer - step);
    }
    _updateGuestShadows();
    if (_phase == ArenaPhase.finished && !_resultVisible) {
      _resultDelay -= step;
      if (_resultDelay <= 0) {
        _resultVisible = true;
        _publishHud(force: true);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Visual sync helpers
  // ---------------------------------------------------------------------------

  void _handleHitEvents(List<HitEvent> events) {
    if (events.isEmpty) return;
    for (final event in events) {
      _spawnDamage(
        amount: event.damage,
        x: event.x,
        y: event.y,
        fatal: event.fatal,
      );
      if (event.defenderPlayerNumber == 1) {
        _p1View?.triggerFlash();
      } else {
        _p2View?.triggerFlash();
      }
    }
  }

  void _spawnDamage({
    required int amount,
    required double x,
    required double y,
    required bool fatal,
  }) {
    world.add(
      FloatingDamageNumber(
        text: '-$amount',
        color: fatal ? const Color(0xFFFF5A5A) : const Color(0xFFFFE27A),
        position: Vector2(x, y),
        fontSize: (fatal ? 30 : 25) * (0.85 + _arena.scale * 0.15),
      ),
    );
  }

  void _syncViewsFromSim() {
    final sim = _sim;
    final p1v = _p1View;
    final p2v = _p2View;
    if (sim == null || p1v == null || p2v == null) return;
    p1v.syncFromActor(sim.p1);
    p2v.syncFromActor(sim.p2);
    _updateShadow(
      _p1Shadow,
      x: sim.p1.x,
      feetY: sim.p1.y,
      halfWidth: sim.p1.stats.halfWidth,
    );
    _updateShadow(
      _p2Shadow,
      x: sim.p2.x,
      feetY: sim.p2.y,
      halfWidth: sim.p2.stats.halfWidth,
    );
  }

  void _updateGuestShadows() {
    final p1v = _p1View;
    final p2v = _p2View;
    if (p1v == null || p2v == null) return;
    _updateShadow(
      _p1Shadow,
      x: p1v.position.x,
      feetY: p1v.position.y,
      halfWidth: characterDefinition(_p1Character).stats.halfWidth,
    );
    _updateShadow(
      _p2Shadow,
      x: p2v.position.x,
      feetY: p2v.position.y,
      halfWidth: characterDefinition(_p2Character).stats.halfWidth,
    );
  }

  void _updateShadow(
    FighterShadow? shadow, {
    required double x,
    required double feetY,
    required double halfWidth,
  }) {
    if (shadow == null) return;
    final s = _arena.scale;
    final lift = math.max(0.0, _arena.groundY - feetY);
    final opacity = (0.5 - lift / (240 * s)).clamp(0.10, 0.5);
    shadow.place(
      x: x,
      groundY: _arena.groundY,
      radiusX: halfWidth * s * 1.35,
      radiusY: 5.5 * s,
      opacity: opacity,
    );
  }

  // ---------------------------------------------------------------------------
  // HUD
  // ---------------------------------------------------------------------------

  void _publishHud({bool force = false}) {
    final p1Def = characterDefinition(_p1Character);
    final p2Def = characterDefinition(_p2Character);
    final sim = _sim;
    final guest = config.mode == ArenaMode.onlineGuest;

    final p1Hp = sim != null ? sim.p1.health : _guestP1Health;
    final p2Hp = sim != null ? sim.p2.health : _guestP2Health;
    final elapsed = sim != null ? sim.elapsed : _guestElapsed;

    int? countdownSeconds;
    if (_phase == ArenaPhase.countdown) {
      final remaining = guest ? _guestCountdown : _countdown;
      countdownSeconds = remaining.ceil().clamp(1, 99);
    }

    final next = ArenaHudState(
      p1Name: config.p1Name,
      p2Name: config.p2Name,
      p1Character: _p1Character,
      p2Character: _p2Character,
      p1Health: p1Hp,
      p2Health: p2Hp,
      p1MaxHealth: p1Def.stats.maxHealth,
      p2MaxHealth: p2Def.stats.maxHealth,
      round: _round,
      elapsedSeconds: elapsed.floor(),
      countdownSeconds: countdownSeconds,
      waitingForOpponent: _phase == ArenaPhase.waiting && _errorMessage == null,
      fightBanner: _fightBannerTimer > 0 && _phase != ArenaPhase.finished,
      paused: _paused,
      resultVisible: _resultVisible,
      winnerPlayerNumber: _winnerPlayerNumber,
      finishReason: _finishReason,
      localPlayerNumber: guest ? 2 : 1,
      errorMessage: _errorMessage,
    );
    if (force || next != hud.value) {
      hud.value = next;
    }
  }
}
