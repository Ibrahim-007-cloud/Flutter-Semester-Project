import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/formatters.dart';

/// Firestore profile stored at `users/{uid}`.
///
/// Stats are read-only for the client: only the Cloud Functions backend
/// (Admin SDK) can change `matchesPlayed`, `matchesWon` and `matchesLost`.
class UserProfile {
  const UserProfile({
    required this.uid,
    required this.username,
    required this.email,
    required this.createdAt,
    required this.matchesPlayed,
    required this.matchesWon,
    required this.matchesLost,
  });

  final String uid;
  final String username;
  final String email;
  final DateTime? createdAt;
  final int matchesPlayed;
  final int matchesWon;
  final int matchesLost;

  double get winRate => matchesPlayed == 0 ? 0 : matchesWon / matchesPlayed;

  String get winRateLabel => formatWinRate(matchesWon, matchesPlayed);

  String get initial =>
      username.trim().isEmpty ? '?' : username.trim().substring(0, 1).toUpperCase();

  factory UserProfile.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const <String, dynamic>{};
    return UserProfile(
      uid: (data['uid'] as String?) ?? doc.id,
      username: (data['username'] as String?) ?? 'Fighter',
      email: (data['email'] as String?) ?? '',
      createdAt: _parseDate(data['createdAt']),
      matchesPlayed: (data['matchesPlayed'] as num?)?.toInt() ?? 0,
      matchesWon: (data['matchesWon'] as num?)?.toInt() ?? 0,
      matchesLost: (data['matchesLost'] as num?)?.toInt() ?? 0,
    );
  }

  static DateTime? _parseDate(Object? value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    return null;
  }
}
