import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/services/backend_providers.dart';
import '../../../core/utils/mobile_number.dart';
import '../../profile/data/profile_repository.dart';

final authRepositoryProvider = Provider(
  (ref) => AuthRepository(
    ref.watch(authProvider),
    ref.watch(profileRepositoryProvider),
  ),
);

class AuthRepository {
  AuthRepository(this._auth, this._profiles);
  final FirebaseAuth _auth;
  final ProfileRepository _profiles;
  Future<void>? _googleInitialization;

  Future<void> signIn({bool reauthenticate = false}) async {
    final current = _auth.currentUser;
    UserCredential result;
    if (kIsWeb) {
      final provider = GoogleAuthProvider()
        ..setCustomParameters({'prompt': 'select_account'});
      result = reauthenticate && current != null
          ? await current.reauthenticateWithPopup(provider)
          : await _auth.signInWithPopup(provider);
    } else {
      const serverId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');
      _googleInitialization ??= GoogleSignIn.instance.initialize(
        serverClientId: serverId.isEmpty ? null : serverId,
      );
      await _googleInitialization;
      final account = await GoogleSignIn.instance.authenticate();
      final credential = GoogleAuthProvider.credential(
        idToken: account.authentication.idToken,
      );
      result = reauthenticate && current != null
          ? await current.reauthenticateWithCredential(credential)
          : await _auth.signInWithCredential(credential);
    }
    if (!reauthenticate && result.user != null) {
      await _prepareProfile(result.user!);
    }
  }

  Future<void> signInWithEmail(String email, String password) async {
    final result = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await _prepareProfile(result.user!);
  }

  Future<void> registerWithEmail(
    String name,
    String email,
    String password, {
    String? mobileNumber,
  }) async {
    if (name.trim().isEmpty || name.trim().length > 80) {
      throw const FormatException('Enter a name with 1–80 characters.');
    }
    final phoneInput = mobileNumber?.trim() ?? '';
    final phone = normalizeMobileNumber(phoneInput);
    if (phoneInput.isNotEmpty && phone == null) {
      throw const FormatException(
        'Enter a valid mobile number with country code.',
      );
    }
    final result = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    try {
      await result.user!.updateDisplayName(name.trim());
      await _profiles.ensureProfile(
        result.user!,
        registrationName: name.trim(),
        registrationMobileNumber: phone,
      );
    } catch (_) {
      await _auth.signOut();
      rethrow;
    }
  }

  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (error) {
      // Give the same confirmation whether or not the address is registered.
      if (error.code != 'user-not-found') rethrow;
    }
  }

  Future<void> _prepareProfile(User user) async {
    try {
      await _profiles.ensureProfile(user);
    } catch (_) {
      // Keep an incomplete sign-in on the authentication screen for recovery.
      await _auth.signOut();
      rethrow;
    }
  }

  Future<void> signOut() async {
    await _auth.signOut();
    if (!kIsWeb && _googleInitialization != null) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {
        /* Firebase session is already closed. */
      }
    }
  }
}
