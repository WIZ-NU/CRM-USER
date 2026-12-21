import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';

/// An error that is already safe to show to the user.
class AppException implements Exception {
  const AppException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Turns any thrown error into one readable sentence.
///
/// FirebaseAuthException, FirebaseException (Firestore / Storage) all share
/// the [FirebaseException] base, so a single switch on `code` covers them.
String describeError(Object error) {
  if (error is AppException) return error.message;
  if (error is SocketException) return 'No internet connection. Check your network and try again.';
  if (error is TimeoutException) return 'The request took too long. Try again.';
  if (error is FirebaseException) return _firebaseMessage(error);
  return 'Something went wrong. Please try again.';
}

String _firebaseMessage(FirebaseException e) {
  switch (e.code) {
    // auth
    case 'invalid-email':
      return 'That email address is not valid.';
    case 'invalid-credential':
    case 'wrong-password':
    case 'user-not-found':
    case 'INVALID_LOGIN_CREDENTIALS':
      return 'Incorrect email or password.';
    case 'user-disabled':
      return 'This account has been disabled.';
    case 'email-already-in-use':
      return 'An account already exists with this email.';
    case 'weak-password':
      return 'Password is too weak.';
    case 'too-many-requests':
      return 'Too many attempts. Wait a few minutes and try again.';
    case 'requires-recent-login':
      return 'Please sign in again to continue.';
    case 'operation-not-allowed':
      return 'Email sign-in is not enabled for this project.';
    case 'network-request-failed':
      return 'No internet connection. Check your network and try again.';

    // firestore
    case 'permission-denied':
    case 'unauthorized':
      return 'You don\'t have permission to do that.';
    case 'unavailable':
    case 'deadline-exceeded':
      return 'Server is not reachable right now. Try again in a moment.';
    case 'not-found':
    case 'object-not-found':
      return 'The requested record no longer exists.';

    // storage
    case 'canceled':
      return 'Upload was cancelled.';
    case 'quota-exceeded':
      return 'Storage quota exceeded. Contact your admin.';
    case 'retry-limit-exceeded':
      return 'Upload failed after several retries. Check your network.';
  }
  return e.message?.isNotEmpty == true ? e.message! : 'Something went wrong (${e.code}).';
}
