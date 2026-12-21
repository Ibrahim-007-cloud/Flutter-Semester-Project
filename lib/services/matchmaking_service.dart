import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/character_definitions.dart';
import '../data/level_definitions.dart';
import '../models/matchmaking_models.dart';

/// Random opponent matchmaking backed by the `matchmaking/{uid}` queue.
///
/// There are no friends lists, rooms or invite codes: while searching, every
/// client periodically refreshes its queue document and runs [tryMatch]. The
/// pairing itself happens in a Firestore transaction so that two clients can
/// never claim the same opponent: the first transaction creates the match and
/// marks both queue entries `matched`; the other transaction retries, sees its
/// own entry is no longer `searching`, and simply observes the match through
/// its queue stream.
class MatchmakingService {
  MatchmakingService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// Queue entries that stopped refreshing are ignored by the matcher.
  static const Duration staleAfter = Duration(seconds: 45);

  CollectionReference<Map<String, dynamic>> get _queue =>
      _db.collection('matchmaking');

  DocumentReference<Map<String, dynamic>> _doc(String uid) => _queue.doc(uid);

  /// Creates/replaces this player's queue entry as `searching`.
  Future<void> enqueue({
    required String uid,
    required String username,
    required CharacterId characterId,
  }) {
    return _doc(uid).set({
      'uid': uid,
      'username': username.trim().isEmpty ? 'Fighter' : username.trim(),
      'characterId': characterId.id,
      'status': 'searching',
      'matchId': null,
      'joinedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Observes this player's queue entry while the matchmaking screen is open.
  Stream<QueueEntry?> watchQueue(String uid) =>
      _doc(uid).snapshots().map(QueueEntry.fromDoc);

  /// Keeps the entry fresh so other clients still consider it matchable.
  /// Only updates while the entry is still `searching`.
  Future<void> refresh({required String uid}) async {
    await _db.runTransaction((tx) async {
      final ref = _doc(uid);
      final snap = await tx.get(ref);
      final data = snap.data();
      if (data == null || data['status'] != 'searching') return;
      tx.update(ref, {'updatedAt': FieldValue.serverTimestamp()});
    });
  }

  /// Removes this player's queue entry (cancelling search or leaving a match).
  Future<void> cancel(String uid) async {
    try {
      await _doc(uid).delete();
    } on FirebaseException {
      // Already removed or consumed by the matcher; nothing left to cancel.
    }
  }

  /// Tries to pair [uid] with the oldest fresh searching opponent.
  ///
  /// Returns the new match id when this call created the match, or null when
  /// no opponent was available, the entry was cancelled/matched meanwhile, or
  /// another client matched us first (the queue stream then delivers the
  /// `matched` entry with its match id).
  Future<String?> tryMatch({
    required String uid,
    required String username,
    required CharacterId characterId,
  }) async {
    final cutoff = Timestamp.fromDate(
      DateTime.now().toUtc().subtract(staleAfter),
    );

    // Confirm our own entry is still searching before looking for opponents.
    final mySnap = await _doc(uid).get();
    final myData = mySnap.data();
    if (myData == null || myData['status'] != 'searching') return null;

    // Flutter transactions cannot issue queries, so candidates are fetched
    // here and then re-validated inside the pairing transaction (which reads
    // both queue documents, giving Firestore conflict detection on them).
    final query = _queue
        .where('status', isEqualTo: 'searching')
        .where('updatedAt', isGreaterThanOrEqualTo: cutoff)
        .orderBy('updatedAt')
        .limit(8);
    final candidates = await query.get();
    final candidateUids = <String>[];
    for (final doc in candidates.docs) {
      if (doc.id == uid) continue;
      if (!_isFreshSearching(doc.data(), cutoff)) continue;
      candidateUids.add(doc.id);
    }

    // Try a few candidates at most; the periodic timer calls us again.
    for (final candidateUid in candidateUids.take(4)) {
      final matchId = await _tryPairWith(
        uid: uid,
        username: username,
        characterId: characterId,
        candidateUid: candidateUid,
      );
      if (matchId != null) return matchId;
    }
    return null;
  }

  bool _isFreshSearching(Map<String, dynamic>? data, Timestamp cutoff) {
    if (data == null || data['status'] != 'searching') return false;
    final updated = data['updatedAt'];
    if (updated is! Timestamp) return false;
    return !updated.toDate().toUtc().isBefore(cutoff.toDate().toUtc());
  }

  /// Atomically pairs [uid] (guest) with [candidateUid] (host).
  ///
  /// Both queue entries are re-read inside the transaction, so if either was
  /// cancelled, refreshed into a match by someone else, or went stale, the
  /// transaction returns null (or retries and then returns null) without
  /// touching anything.
  Future<String?> _tryPairWith({
    required String uid,
    required String username,
    required CharacterId characterId,
    required String candidateUid,
  }) {
    return _db.runTransaction<String?>((tx) async {
      final myRef = _doc(uid);
      final hostRef = _doc(candidateUid);
      final mySnap = await tx.get(myRef);
      final hostSnap = await tx.get(hostRef);
      final cutoff = Timestamp.fromDate(
        DateTime.now().toUtc().subtract(staleAfter),
      );
      if (!_isFreshSearching(mySnap.data(), cutoff)) return null;
      final opponent = hostSnap.data();
      if (!_isFreshSearching(opponent, cutoff) || opponent == null) return null;

      // The earlier-queued candidate becomes host (player 1) and owns the
      // authoritative simulation; this client joins as guest (player 2).
      final hostUid = candidateUid;
      final hostName = (opponent['username'] as String?)?.trim();
      final hostCharacter =
          (opponent['characterId'] as String?) ?? 'knight';
      final guestName =
          username.trim().isEmpty ? 'Fighter' : username.trim();

      final matchRef = _db.collection('matches').doc();
      final matchId = matchRef.id;
      final level = kLevels[Random().nextInt(kLevels.length)];

      tx.set(matchRef, {
        'playerUids': [hostUid, uid],
        'players': {
          hostUid: {
            'uid': hostUid,
            'username': (hostName == null || hostName.isEmpty)
                ? 'Fighter'
                : hostName,
            'characterId': hostCharacter,
            'playerNumber': 1,
          },
          uid: {
            'uid': uid,
            'username': guestName,
            'characterId': characterId.id,
            'playerNumber': 2,
          },
        },
        'levelId': level.id,
        'round': 1,
        'status': 'ready',
        'winnerUid': null,
        'loserUid': null,
        'finishReason': null,
        'startedAt': null,
        'finishedAt': null,
        'createdBy': uid,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      tx.update(hostRef, {
        'status': 'matched',
        'matchId': matchId,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      tx.update(myRef, {
        'status': 'matched',
        'matchId': matchId,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return matchId;
    });
  }
}