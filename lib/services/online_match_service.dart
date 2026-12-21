import 'package:cloud_firestore/cloud_firestore.dart';

import '../game/simulation/match_simulation.dart';
import '../models/matchmaking_models.dart';
import '../models/online_match.dart';

/// Firestore operations for a single online match.
///
/// Layout:
/// * `matches/{matchId}` — handshake + result (host-updated; guest may only
///   claim a host disconnect).
/// * `matches/{matchId}/presence/{uid}` — each client writes only its own
///   presence: ready flag, heartbeat, rematch vote and input counters.
/// * `matches/{matchId}/state/current` — host-authored snapshots at ~20 Hz.
class OnlineMatchService {
  OnlineMatchService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _matchRef(String matchId) =>
      _db.collection('matches').doc(matchId);

  DocumentReference<Map<String, dynamic>> _presenceRef(
    String matchId,
    String uid,
  ) =>
      _matchRef(matchId).collection('presence').doc(uid);

  DocumentReference<Map<String, dynamic>> _stateRef(String matchId) =>
      _matchRef(matchId).collection('state').doc('current');

  // ---------------------------------------------------------------------------
  // Streams
  // ---------------------------------------------------------------------------

  Stream<OnlineMatch?> watchMatch(String matchId) =>
      _matchRef(matchId).snapshots().map(OnlineMatch.fromDoc);

  /// One-off read used to resolve a failed guest forfeit claim (for example
  /// when the host already finished the match, so the rules rejected it).
  Future<OnlineMatch?> fetchMatch(String matchId) async =>
      OnlineMatch.fromDoc(await _matchRef(matchId).get());

  Stream<PresenceState?> watchPresence(String matchId, String uid) =>
      _presenceRef(matchId, uid).snapshots().map(PresenceState.fromDoc);

  /// Host-authored match snapshots (`state/current`).
  Stream<Map<String, dynamic>?> watchState(String matchId) =>
      _stateRef(matchId).snapshots().map((doc) => doc.data());

  // ---------------------------------------------------------------------------
  // Presence (each client writes only its own document)
  // ---------------------------------------------------------------------------

  /// Announces that this client loaded the arena and is ready to fight.
  Future<void> joinAsReady({
    required String matchId,
    required String uid,
    required int round,
    required int baseJumpSeq,
    required int baseAttackSeq,
  }) {
    return _presenceRef(matchId, uid).set({
      'uid': uid,
      'ready': true,
      'left': false,
      // Highest round this player is ready to play. It starts at the first
      // round and is bumped to `round + 1` when voting for a rematch.
      'rematchRound': round,
      'input': {
        'move': 0,
        'jumpSeq': baseJumpSeq,
        'attackSeq': baseAttackSeq,
      },
      'lastSeen': FieldValue.serverTimestamp(),
    });
  }

  /// Guest → host: latest movement direction and edge-triggered counters.
  ///
  /// Throws on failure so the caller retries with the same (idempotent)
  /// counters instead of assuming a dropped input reached the host.
  Future<void> sendInput({
    required String matchId,
    required String uid,
    required int moveDir,
    required int jumpSeq,
    required int attackSeq,
  }) {
    return _presenceRef(matchId, uid).update({
      'input': {
        'move': moveDir.clamp(-1, 1),
        'jumpSeq': jumpSeq,
        'attackSeq': attackSeq,
      },
      'lastSeen': FieldValue.serverTimestamp(),
    });
  }

  /// Periodic heartbeat used for disconnect detection.
  Future<void> heartbeat({required String matchId, required String uid}) async {
    try {
      await _presenceRef(matchId, uid).update({
        'lastSeen': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Ignore transient network errors; the next tick tries again.
    }
  }

  /// Votes for the next round (`round + 1`).
  Future<void> setRematch({
    required String matchId,
    required String uid,
    required int rematchRound,
  }) {
    return _presenceRef(matchId, uid).update({
      'rematchRound': rematchRound,
      'lastSeen': FieldValue.serverTimestamp(),
    });
  }

  /// Marks this client as having left the match (forfeit / back to menu).
  Future<void> markLeft({required String matchId, required String uid}) async {
    try {
      await _presenceRef(matchId, uid).update({
        'left': true,
        'lastSeen': FieldValue.serverTimestamp(),
      });
    } catch (_) {
      // Stale-heartbeat detection still covers a failed write.
    }
  }

  // ---------------------------------------------------------------------------
  // Host snapshot publishing
  // ---------------------------------------------------------------------------

  /// Publishes one authoritative snapshot. Overwrites `state/current`, so only
  /// the newest state matters and the document count stays constant.
  Future<void> publishState({
    required String matchId,
    required MatchSnapshot snapshot,
    required double countdown,
  }) async {
    try {
      final map = snapshot.toMap();
      map['cd'] = double.parse(countdown.clamp(0.0, 99.0).toStringAsFixed(2));
      await _stateRef(matchId).set(map);
    } on FirebaseException {
      // Dropped snapshot; the next one (50 ms later) carries the full state.
    }
  }

  // ---------------------------------------------------------------------------
  // Match document: host updates
  // ---------------------------------------------------------------------------

  Future<void> hostFinishMatch({
    required String matchId,
    required String? winnerUid,
    required String? loserUid,
    required String reason,
  }) {
    return _matchRef(matchId).update({
      'status': 'finished',
      'winnerUid': winnerUid,
      'loserUid': loserUid,
      'finishReason': reason,
      'finishedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Resets the match document for the next round on a (possibly new) level.
  Future<void> hostBeginNextRound({
    required String matchId,
    required int round,
    required String levelId,
  }) {
    return _matchRef(matchId).update({
      'round': round,
      'levelId': levelId,
      'status': 'ready',
      'winnerUid': null,
      'loserUid': null,
      'finishReason': null,
      'finishedAt': null,
      'startedAt': null,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Host cancels a match that never started (opponent left while waiting).
  Future<void> hostAbandonMatch({required String matchId}) {
    return _matchRef(matchId).update({
      'status': 'abandoned',
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Guest-only, constrained by security rules: claim victory when the host
  /// left mid-match or stopped sending heartbeats.
  Future<void> guestClaimHostDisconnect({
    required String matchId,
    required String guestUid,
    required String hostUid,
    required String reason,
  }) {
    return _matchRef(matchId).update({
      'status': 'finished',
      'winnerUid': guestUid,
      'loserUid': hostUid,
      'finishReason': reason,
      'finishedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}
