import 'package:cloud_firestore/cloud_firestore.dart';

/// Parsed `matchmaking/{uid}` queue document.
class QueueEntry {
  const QueueEntry({
    required this.uid,
    required this.username,
    required this.characterId,
    required this.status,
    required this.matchId,
    required this.updatedAt,
  });

  final String uid;
  final String username;
  final String characterId;

  /// `searching` or `matched`.
  final String status;
  final String? matchId;
  final DateTime? updatedAt;

  bool get isSearching => status == 'searching';
  bool get isMatched => status == 'matched' && matchId != null;

  static QueueEntry? fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    if (data == null) return null;
    return QueueEntry(
      uid: (data['uid'] as String?) ?? doc.id,
      username: (data['username'] as String?) ?? 'Fighter',
      characterId: (data['characterId'] as String?) ?? 'knight',
      status: (data['status'] as String?) ?? 'searching',
      matchId: data['matchId'] as String?,
      updatedAt: _parseDate(data['updatedAt']),
    );
  }
}

/// Parsed `matches/{matchId}/presence/{uid}` document.
class PresenceState {
  const PresenceState({
    required this.uid,
    required this.ready,
    required this.left,
    required this.rematchRound,
    required this.lastSeen,
    required this.moveDir,
    required this.jumpSeq,
    required this.attackSeq,
    required this.hasInput,
  });

  final String uid;
  final bool ready;
  final bool left;
  final int rematchRound;
  final DateTime? lastSeen;
  final int moveDir;
  final int jumpSeq;
  final int attackSeq;
  final bool hasInput;

  /// A participant that stopped sending heartbeats (tab closed, network lost).
  bool isStale(DateTime now, {Duration timeout = const Duration(seconds: 15)}) {
    final seen = lastSeen;
    if (seen == null) return false;
    return now.difference(seen) > timeout;
  }

  /// Considered gone once they either left explicitly or stopped heartbeats
  /// after having joined.
  bool isGone(DateTime now, {Duration timeout = const Duration(seconds: 15)}) {
    return left || (ready && isStale(now, timeout: timeout));
  }

  static PresenceState? fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    if (data == null) return null;
    final rawInput = data['input'];
    final input = rawInput is Map ? rawInput : const <String, dynamic>{};
    final rawMove = (input['move'] as num?)?.toInt() ?? 0;
    return PresenceState(
      uid: (data['uid'] as String?) ?? doc.id,
      ready: data['ready'] as bool? ?? false,
      left: data['left'] as bool? ?? false,
      rematchRound: (data['rematchRound'] as num?)?.toInt() ?? 0,
      lastSeen: _parseDate(data['lastSeen']),
      moveDir: rawMove.clamp(-1, 1),
      jumpSeq: (input['jumpSeq'] as num?)?.toInt() ?? 0,
      attackSeq: (input['attackSeq'] as num?)?.toInt() ?? 0,
      hasInput: rawInput is Map,
    );
  }
}

DateTime? _parseDate(Object? value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return null;
}
