import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final backendReadyProvider = Provider<bool>((ref) => false);
final backendErrorProvider = Provider<String?>((ref) => null);
final firestoreProvider = Provider((ref) => FirebaseFirestore.instance);
final authProvider = Provider((ref) => FirebaseAuth.instance);
final storageProvider = Provider((ref) => FirebaseStorage.instance);
final functionsProvider = Provider(
  (ref) => FirebaseFunctions.instanceFor(
    region: const String.fromEnvironment(
      'FUNCTIONS_REGION',
      defaultValue: 'us-central1',
    ),
  ),
);

final authStateProvider = StreamProvider<User?>((ref) {
  if (!ref.watch(backendReadyProvider)) return Stream.value(null);
  return ref.watch(authProvider).authStateChanges();
});

final currentUidProvider = Provider<String?>(
  (ref) => ref.watch(authStateProvider).asData?.value?.uid,
);

final backendFeaturesProvider = StreamProvider<Map<String, dynamic>>((ref) {
  if (!ref.watch(backendReadyProvider)) return Stream.value({});
  return ref
      .watch(firestoreProvider)
      .doc('app_config/public')
      .snapshots()
      .map((snapshot) => snapshot.data() ?? {});
});

final serverFeaturesReadyProvider = Provider<bool>(
  (ref) =>
      ref
          .watch(backendFeaturesProvider)
          .asData
          ?.value['serverFeaturesEnabled'] ==
      true,
);

final phoneSharingEnabledProvider = Provider<bool>(
  (ref) =>
      ref.watch(backendFeaturesProvider).asData?.value['phoneSharingEnabled'] ==
      true,
);

/// Firebase's linked number, not a value typed into the profile.
final verifiedMobileProvider = StreamProvider<String?>((ref) {
  if (!ref.watch(backendReadyProvider)) return Stream.value(null);
  return ref.watch(authProvider).userChanges().map((user) => user?.phoneNumber);
});
