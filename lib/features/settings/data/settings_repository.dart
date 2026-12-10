import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/backend_providers.dart';

final settingsRepositoryProvider = Provider(
  (ref) => SettingsRepository(
    ref.watch(firestoreProvider),
    ref.watch(functionsProvider),
  ),
);

class SettingsRepository {
  SettingsRepository(this._db, this._functions);
  final FirebaseFirestore _db;
  final FirebaseFunctions _functions;
  Future<void> feedback(String uid, String message) async {
    if (message.trim().isEmpty || message.trim().length > 2000) {
      throw const FormatException('Write feedback using 1–2000 characters.');
    }
    await _db.collection('feedback').add({
      'userId': uid,
      'message': message.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteAccount() async {
    await _functions
        .httpsCallable(
          'deleteMyAccount',
          options: HttpsCallableOptions(timeout: const Duration(minutes: 9)),
        )
        .call<void>();
  }
}
