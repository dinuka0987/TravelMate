import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';

String friendlyError(Object error) {
  if (error is GoogleSignInException) {
    if (error.code == GoogleSignInExceptionCode.canceled) {
      return 'Sign-in was cancelled.';
    }
    return 'Google sign-in could not finish. Check your connection and try again.';
  }
  if (error is FirebaseException) {
    return switch (error.code) {
      'invalid-email' => 'Enter a valid email address.',
      'weak-password' || 'password-does-not-meet-requirements' =>
        'Choose a stronger password with at least 8 characters.',
      'email-already-in-use' =>
        'An account already uses this email. Log in or reset your password.',
      'invalid-credential' || 'wrong-password' || 'user-not-found' =>
        'The email or password is incorrect. Try again or reset your password.',
      'user-disabled' => 'This account is disabled. Contact support for help.',
      'too-many-requests' => 'Too many attempts. Please try again later.',
      'operation-not-allowed' =>
        'This sign-in method is not available yet. Please try another method.',
      'account-exists-with-different-credential' =>
        'Use the sign-in method you originally used for this email.',
      'unauthenticated' ||
      'requires-recent-login' => 'Please sign in again and retry.',
      'permission-denied' => 'You do not have access to this action. Check the Firebase setup if this is your account.',
      'unavailable' || 'network-request-failed' =>
        'Check your internet connection and try again.',
      'resource-exhausted' =>
        'The limit has been reached. Please try again later.',
      'not-found' => 'This item is no longer available.',
      'invalid-argument' =>
        'Please check the information and photos you entered.',
      'failed-precondition' => 'Please finish your profile and check that all photos uploaded, then retry.',
      _ => 'The request could not finish. Please try again.',
    };
  }
  if (error is FormatException) return error.message;
  return 'Something went wrong. Please try again.';
}
