import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/backend_providers.dart';
import '../../../core/services/avatar_uploads.dart';
import '../../../core/utils/mobile_number.dart';
import '../domain/user_profile.dart';

final profileRepositoryProvider = Provider(
  (ref) => ProfileRepository(
    ref.watch(firestoreProvider),
    () => ref.read(storageProvider),
    avatarUploads: ref.watch(avatarUploadsReadyProvider)
        ? ref.watch(avatarUploadsProvider)
        : null,
  ),
);

final profileProvider = StreamProvider<UserProfile?>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(profileRepositoryProvider).watch(uid);
});

class ProfileRepository {
  ProfileRepository(this._db, this._storage, {this.avatarUploads});
  final FirebaseFirestore _db;
  final FirebaseStorage Function() _storage;
  final AvatarUploads? avatarUploads;

  Future<void> ensureProfile(
    User user, {
    String? registrationName,
    String? registrationMobileNumber,
  }) async {
    final enteredMobile = normalizeMobileNumber(registrationMobileNumber ?? '');
    final doc = _db.collection('users').doc(user.uid);
    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(doc);
      final enteredName = registrationName?.trim();
      final accountName = user.displayName?.trim();
      final storedName = snapshot.data()?['displayName'] as String?;
      final name = enteredName?.isNotEmpty == true
          ? enteredName!
          : accountName?.isNotEmpty == true
          ? accountName!
          : 'Traveler';
      final identity = {
        'email': user.email ?? '',
        'googlePhotoUrl': user.photoURL ?? '',
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (snapshot.exists) {
        if (enteredName?.isNotEmpty == true ||
            storedName == null ||
            storedName.trim().isEmpty ||
            storedName == 'Traveler') {
          identity['displayName'] = name;
        }
        final storedMobile = snapshot.data()?['mobileNumber'] as String?;
        if (enteredMobile != null &&
            normalizeMobileNumber(storedMobile ?? '') == null) {
          identity['mobileNumber'] = enteredMobile;
        }
        transaction.update(doc, identity);
      } else {
        transaction.set(doc, {
          ...identity,
          'displayName': name,
          'mobileNumber': enteredMobile ?? '',
          'photoPath': '',
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  Stream<UserProfile?> watch(String uid) => _db
      .collection('users')
      .doc(uid)
      .snapshots()
      .map(
        (snapshot) =>
            snapshot.exists ? UserProfile.fromMap(snapshot.data()!) : null,
      );

  Future<void> update(
    String uid,
    String name,
    String mobile, {
    Uint8List? avatar,
  }) async {
    if (name.trim().isEmpty || name.trim().length > 80) {
      throw const FormatException('Enter a name with 1–80 characters.');
    }
    final normalizedMobile = normalizeMobileNumber(mobile);
    if (normalizedMobile == null) {
      throw const FormatException(
        'Enter a valid mobile number with country code.',
      );
    }
    final fields = <String, dynamic>{
      'displayName': name.trim(),
      'mobileNumber': normalizedMobile,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (avatar != null) {
      if (avatar.length > 5 * 1024 * 1024) {
        throw const FormatException('Choose a photo smaller than 5 MB.');
      }
      final type = imageContentType(avatar);
      if (avatarUploads != null) {
        // The trusted upload service writes the private photo reference.
        await avatarUploads!.upload(avatar, type);
      } else {
        final path = 'users/$uid/avatars/avatar';
        await _storage()
            .ref(path)
            .putData(avatar, SettableMetadata(contentType: type));
        fields['photoPath'] = path;
      }
    }
    await _db.collection('users').doc(uid).update(fields);
  }
}

String imageContentType(Uint8List data) {
  if (data.length >= 3 && data[0] == 255 && data[1] == 216 && data[2] == 255) {
    return 'image/jpeg';
  }
  if (data.length >= 8 &&
      data[0] == 137 &&
      data[1] == 80 &&
      data[2] == 78 &&
      data[3] == 71) {
    return 'image/png';
  }
  if (data.length >= 12 &&
      String.fromCharCodes(data.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(data.sublist(8, 12)) == 'WEBP') {
    return 'image/webp';
  }
  throw const FormatException('Choose a JPEG, PNG, or WebP photo.');
}
