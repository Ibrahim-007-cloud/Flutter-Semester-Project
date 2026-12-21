import 'package:firebase_auth/firebase_auth.dart';

import 'user_profile_service.dart';

/// Error carrying a message that is safe to show in the UI.
class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Form validation shared by the login and create-account tabs.
class AuthValidators {
  AuthValidators._();

  static final RegExp _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final RegExp _usernamePattern = RegExp(r'^[A-Za-z0-9_ ]+$');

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
    if (!_emailPattern.hasMatch(text)) return 'Enter a valid email address.';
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

/// Translates Firebase errors into short messages a player can act on.
String describeAuthError(Object error) {
  if (error is AuthFailure) return error.message;
  if (error is FirebaseAuthException) {
    switch (error.code) {
      case 'invalid-email':
        return 'That email address is not valid.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'user-not-found':
        return 'No account exists for that email. Create one instead?';
      case 'wrong-password':
      case 'invalid-credential':
      case 'invalid-login-credentials':
        return 'Incorrect email or password.';
      case 'email-already-in-use':
        return 'An account with this email already exists. Log in instead.';
      case 'weak-password':
        return 'That password is too weak. Use at least 8 characters.';
      case 'too-many-requests':
        return 'Too many attempts. Wait a moment and try again.';
      case 'network-request-failed':
        return 'Network error. Check your connection and try again.';
      case 'operation-not-allowed':
        return 'Email/password sign-in is not enabled in Firebase Authentication.';
      case 'missing-password':
        return 'Enter your password.';
      case 'requires-recent-login':
        return 'Please log in again to continue.';
      default:
        return 'Authentication failed (${error.code}). Please try again.';
    }
  }
  return 'Something went wrong. Check your connection and try again.';
}

/// Firebase Authentication wrapper (email + password only).
class AuthService {
  AuthService({FirebaseAuth? auth, UserProfileService? profiles})
      : _auth = auth ?? FirebaseAuth.instance,
        _profiles = profiles ?? UserProfileService();

  final FirebaseAuth _auth;
  final UserProfileService _profiles;

  User? get currentUser => _auth.currentUser;
  Stream<User?> authStateChanges() => _auth.authStateChanges();

  /// Logs in and repairs a missing profile document if necessary.
  Future<UserCredential> signIn({
    required String email,
    required String password,
  }) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = credential.user;
    if (user != null) {
      try {
        await _profiles.ensureProfile(user);
      } catch (_) {
        // The profile stream on the main menu reports any remaining problem.
      }
    }
    return credential;
  }

  /// Creates the auth account, stores the username and writes a zeroed
  /// `users/{uid}` profile. If the profile cannot be written the new auth
  /// account is deleted again so no half-registered login is left behind.
  Future<UserCredential> register({
    required String email,
    required String username,
    required String password,
  }) async {
    final cleanEmail = email.trim();
    final cleanUsername = username.trim();
    final credential = await _auth.createUserWithEmailAndPassword(
      email: cleanEmail,
      password: password,
    );
    final user = credential.user;
    if (user == null) {
      throw const AuthFailure('The account could not be created. Please try again.');
    }
    try {
      await user.updateDisplayName(cleanUsername);
      await _profiles.createInitialProfile(
        uid: user.uid,
        username: cleanUsername,
        email: cleanEmail,
      );
      return credential;
    } catch (_) {
      try {
        await user.delete();
      } catch (_) {
        // Deleting requires a recent login; sign-up is always recent, but if
        // it still fails we at least sign out so the app stays consistent.
      }
      try {
        await _auth.signOut();
      } catch (_) {}
      throw const AuthFailure(
        'Your account could not be saved completely. Please try again.',
      );
    }
  }

  Future<void> signOut() => _auth.signOut();
}
