import 'package:cloud_firestore/cloud_firestore.dart';

/// One participant embedded in a `matches/{matchId}` document.
class MatchPlayer {
  const MatchPlayer({
    required this.uid,
    required this.username,
    required this.characterId,
    required this.playerNumber,
  });

  final String uid;
  final String username;
  final String characterId;

  /// 1 = host (left side, publishes snapshots), 2 = guest (right side).
  final int playerNumber;

  factory MatchPlayer.fromMap(String uid, Map<String, dynamic> map) {
    return MatchPlayer(
      uid: (map['uid'] as String?) ?? uid,
      username: (map['username'] as String?) ?? 'Fighter',
      characterId: (map['characterId'] as String?) ?? 'knight',
      playerNumber: (map['playerNumber'] as num?)?.toInt() ?? 1,
    );
  }
}

/// Parsed `matches/{matchId}` document.
class OnlineMatch {
  const OnlineMatch({
    required this.id,
    required this.playerUids,
    required this.players,
    required this.levelId,
    required this.round,
    required this.status,
    required this.winnerUid,
    required this.loserUid,
    required this.finishReason,
    required this.finishedAt,
  });

  final String id;

  /// `[hostUid, guestUid]`. Index 0 is the host / player 1.
  final List<String> playerUids;
  final Map<String, MatchPlayer> players;
  final String levelId;
  final int round;
  final String status;
  final String? winnerUid;
  final String? loserUid;
  final String? finishReason;
  final DateTime? finishedAt;

  String get hostUid => playerUids.first;
  String get guestUid => playerUids.last;

  bool isHost(String uid) => hostUid == uid;
  bool isGuest(String uid) => guestUid == uid;
  bool isParticipant(String uid) => playerUids.contains(uid);

  String opponentUidOf(String uid) => isHost(uid) ? guestUid : hostUid;

  MatchPlayer? player(String? uid) => uid == null ? null : players[uid];

  bool get isFinished => status == 'finished';
  bool get isAbandoned => status == 'abandoned';

  static OnlineMatch? fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    if (data == null) return null;
    return fromMap(doc.id, data);
  }

  static OnlineMatch? fromMap(String id, Map<String, dynamic> data) {
    final rawUids = data['playerUids'];
    if (rawUids is! List || rawUids.length != 2) return null;
    final uids = rawUids.map((e) => e.toString()).toList();
    final rawPlayers = data['players'];
    final players = <String, MatchPlayer>{};
    if (rawPlayers is Map) {
      for (final uid in uids) {
        final raw = rawPlayers[uid];
        if (raw is Map) {
          players[uid] = MatchPlayer.fromMap(
            uid,
            Map<String, dynamic>.from(raw),
          );
        }
      }
    }
    if (!players.containsKey(uids[0]) || !players.containsKey(uids[1])) {
      return null;
    }
    return OnlineMatch(
      id: id,
      playerUids: uids,
      players: players,
      levelId: (data['levelId'] as String?) ?? 'level1',
      round: (data['round'] as num?)?.toInt() ?? 1,
      status: (data['status'] as String?) ?? 'ready',
      winnerUid: data['winnerUid'] as String?,
      loserUid: data['loserUid'] as String?,
      finishReason: data['finishReason'] as String?,
      finishedAt: _parseDate(data['finishedAt']),
    );
  }

  static DateTime? _parseDate(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }
}
