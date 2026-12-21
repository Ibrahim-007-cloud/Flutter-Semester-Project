import 'package:cloud_firestore/cloud_firestore.dart';

/// Turns Firestore / network failures into actionable UI text.
String describeFirestoreError(Object error) {
  if (error is FirebaseException) {
    switch (error.code) {
      case 'permission-denied':
        return 'Permission denied. Make sure the Firestore security rules are deployed and that you are signed in.';
      case 'unauthenticated':
        return 'Your session expired. Please log in again.';
      case 'unavailable':
      case 'network-request-failed':
        return 'Cannot reach the server. Check your internet connection and try again.';
      case 'failed-precondition':
        return 'The database is not ready yet (a required index or configuration is missing). Check FIREBASE_SETUP.md.';
      case 'not-found':
        return 'That document no longer exists.';
      case 'deadline-exceeded':
        return 'The request timed out. Please try again.';
      case 'aborted':
        return 'The request conflicted with another change. Please retry.';
      case 'resource-exhausted':
        return 'Too many requests right now. Wait a moment and try again.';
      default:
        return 'Database error (${error.code}). Please try again.';
    }
  }
  return 'Something went wrong. Please try again.';
}
