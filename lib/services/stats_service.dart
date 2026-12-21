import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/character_definitions.dart';

/// A completed offline round ready to be recorded.
///
/// Each offline round is treated as one recorded match. [reportId] is
/// deterministic per app session + round, so retrying a failed submission can
/// never record the same result twice.
class OfflineReport {
  const OfflineReport({
    required this.reportId,
    required this.uid,
    required this.result,
    required this.difficulty,
    required this.playerCharacter,
    required this.opponentCharacter,
    required this.levelId,
  });

  final String reportId;
  final String uid;

  /// `win`, `loss` or `draw`.
  final String result;
  final String difficulty;
  final CharacterId playerCharacter;
  final CharacterId opponentCharacter;
  final String levelId;

  Map<String, dynamic> toMap() => {
        'reporterUid': uid,
        'playerUid': uid,
        'mode': 'offline',
        'result': result,
        'difficulty': difficulty,
        'playerCharacter': playerCharacter.id,
        'opponentCharacter': opponentCharacter.id,
        'levelId': levelId,
      };
}

/// Submits completed offline matches to the trusted backend.
///
/// The client never writes `users/{uid}` stats. Instead it records an
/// immutable `matchReports/{reportId}` document; the `onOfflineReportCreated`
/// Cloud Function validates it and updates the profile and an idempotency
/// ledger inside a transaction.
class StatsService {
  StatsService({FirebaseFirestore? firestore})
      : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// Creates the report document once.
  ///
  /// Retries are safe: if a previous attempt actually reached the server, the
  /// document already exists and the call returns without writing again.
  Future<void> submitOfflineResult(OfflineReport report) async {
    final ref = _db.collection('matchReports').doc(report.reportId);
    final existing = await ref.get();
    if (existing.exists) return;
    try {
      await ref.set({
        ...report.toMap(),
        'createdAt': FieldValue.serverTimestamp(),
        'processed': false,
      });
    } on FirebaseException catch (error) {
      // The write may have landed even though the acknowledgement was lost.
      if (error.code == 'permission-denied' ||
          error.code == 'already-exists') {
        final check = await ref.get();
        if (check.exists) return;
      }
      rethrow;
    }
  }
}
