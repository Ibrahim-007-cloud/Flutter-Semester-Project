import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/user_profile.dart';

/// Reads and creates the `users/{uid}` profile document.
///
/// Clients can only ever create their own profile with zeroed stats; changing
/// stats is done exclusively by the trusted Cloud Functions backend.
class UserProfileService {
  UserProfileService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _users =>
      _db.collection('users');

  /// Live profile stream for the main menu and profile screen.
  Stream<UserProfile?> watchProfile(String uid) {
    return _users.doc(uid).snapshots().map((doc) {
      if (!doc.exists) return null;
      return UserProfile.fromFirestore(doc);
    });
  }

  Future<UserProfile?> fetchProfile(String uid) async {
    final snap = await _users.doc(uid).get();
    if (!snap.exists) return null;
    return UserProfile.fromFirestore(snap);
  }

  /// Creates the profile document for a freshly registered account.

  Future<void> createInitialProfile({
    required String uid,
    required String username,
    required String email,
  }) async {
    final ref = _users.doc(uid);

    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);

      if (snapshot.exists) {
        return;
      }

      transaction.set(ref, {
        'uid': uid,
        'username': username.trim(),
        'email': email.trim(),
        'createdAt': FieldValue.serverTimestamp(),
        'matchesPlayed': 0,
        'matchesWon': 0,
        'matchesLost': 0,
      });
    });
  }

  /// Makes sure an existing auth account has a profile document (for accounts
  /// that were created outside the normal registration flow).
  Future<void> ensureProfile(User user) async {
    final ref = _users.doc(user.uid);
    final snap = await ref.get();
    if (snap.exists) return;
    final username = _fallbackUsername(user);
    await ref.set({
      'uid': user.uid,
      'username': username,
      'email': user.email ?? '',
      'createdAt': FieldValue.serverTimestamp(),
      'matchesPlayed': 0,
      'matchesWon': 0,
      'matchesLost': 0,
    });
  }

  /// Allowed by the rules: username is the only mutable profile field.
  Future<void> updateUsername(String uid, String username) {
    return _users.doc(uid).update({'username': username.trim()});
  }

  String _fallbackUsername(User user) {
    var raw = (user.displayName ?? '').trim();
    if (raw.isEmpty) {
      raw = (user.email ?? '').split('@').first;
    }
    var cleaned = raw.replaceAll(RegExp(r'[^A-Za-z0-9_ ]'), ' ').trim();
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.length > 20) cleaned = cleaned.substring(0, 20).trim();
    if (cleaned.length < 3) {
      final suffix = user.uid.length >= 4 ? user.uid.substring(0, 4) : '0000';
      cleaned = 'Fighter_$suffix';
    }
    return cleaned;
  }
}
