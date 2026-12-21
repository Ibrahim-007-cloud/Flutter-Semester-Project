
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'user_profile_service.dart';

class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

class AuthValidators {
  AuthValidators._();

  static final RegExp _emailPattern =
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  static final RegExp _usernamePattern =
      RegExp(r'^[A-Za-z0-9_ ]+$');

  static String? username(String? value) {
    final text = (value ?? '').trim();

    if (text.isEmpty) return 'Choose a fighter name.';
    if (text.length < 3) return 'Use at least 3 characters.';
    if (text.length > 20) return 'Use at most 20 characters.';

    if (!_usernamePattern.hasMatch(text)) {
      return 'Only letters, numbers, spaces and underscores.';
    }

    return null;
  }

  static String? email(String? value) {
    final text = (value ?? '').trim();

    if (text.isEmpty) return 'Enter your email address.';
    if (!_emailPattern.hasMatch(text)) {
      return 'Enter a valid email address.';
    }

    return null;
  }

  static String? password(String? value) {
    final text = value ?? '';

    if (text.isEmpty) return 'Enter a password.';
    if (text.length < 8) return 'Use at least 8 characters.';
    if (text.length > 72) return 'Use at most 72 characters.';

    if (!text.contains(RegExp(r'[A-Za-z]')) ||
        !text.contains(RegExp(r'[0-9]'))) {
      return 'Mix at least one letter and one number.';
    }

    return null;
  }

  static String? confirmPassword(String? value, String original) {
    if ((value ?? '').isEmpty) return 'Repeat your password.';
    if (value != original) return 'Passwords do not match.';
    return null;
  }
}

String describeAuthError(Object error) {
  if (error is AuthFailure) return error.message;

  if (error is FirebaseAuthException) {
    switch (error.code) {
      case 'invalid-email':
        return 'That email address is not valid.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'user-not-found':
        return 'No account exists for that email.';
      case 'wrong-password':
      case 'invalid-credential':
        return 'Incorrect email or password.';
      case 'email-already-in-use':
        return 'An account with this email already exists.';
      case 'weak-password':
        return 'That password is too weak.';
      case 'too-many-requests':
        return 'Too many attempts. Try again later.';
      case 'network-request-failed':
        return 'Check your internet connection.';
      case 'operation-not-allowed':
        return 'Enable Email/Password authentication in Firebase.';
      case 'requires-recent-login':
        return 'Please log in again.';
      default:
        return 'Authentication failed (${error.code}).';
    }
  }

  if (error is FirebaseException) {
    return 'Database error (${error.code}): ${error.message ?? "Unknown error"}';
  }

  return 'Something went wrong: $error';
}

class AuthService {
  AuthService({
    FirebaseAuth? auth,
    UserProfileService? profiles,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _profiles = profiles ?? UserProfileService();

  final FirebaseAuth _auth;
  final UserProfileService _profiles;

  User? get currentUser => _auth.currentUser;

  Stream<User?> authStateChanges() => _auth.authStateChanges();

  Future<UserCredential> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final user = credential.user;

      if (user != null) {
        await _profiles.ensureProfile(user);
      }

      return credential;
    } catch (e) {
      print('SIGN IN ERROR: $e');
      rethrow;
    }
  }

  Future<UserCredential> register({
    required String email,
    required String username,
    required String password,
  }) async {
    final cleanEmail = email.trim();
    final cleanUsername = username.trim();

    User? user;

    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: cleanEmail,
        password: password,
      );

      user = credential.user;

      if (user == null) {
        throw const AuthFailure(
          'Account creation failed. Please try again.',
        );
      }

      await user.updateDisplayName(cleanUsername);

      await _profiles.createInitialProfile(
        uid: user.uid,
        username: cleanUsername,
        email: cleanEmail,
      );

      return credential;
    } catch (e) {
      print('REGISTRATION ERROR: $e');

      if (user != null) {
        try {
          await user.delete();
        } catch (deleteError) {
          print('ACCOUNT CLEANUP ERROR: $deleteError');

          await _auth.signOut();
        }
      }

      rethrow;
    }
  }

  Future<void> signOut() => _auth.signOut();
}