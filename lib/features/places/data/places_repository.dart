import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/backend_providers.dart';
import '../../../core/services/cloudinary_uploads.dart';
import '../../profile/data/profile_repository.dart';
import '../domain/place.dart';
import 'sample_places.dart';
import 'sri_lanka_places.dart';

final placesRepositoryProvider = Provider(
  (ref) => PlacesRepository(
    ref.watch(firestoreProvider),
    () => ref.read(storageProvider),
    ref.watch(functionsProvider),
    cloudinary: ref.watch(cloudinaryUploadsProvider),
  ),
);

final placesProvider = StreamProvider<List<Place>>((ref) {
  if (!ref.watch(backendReadyProvider))
    return Stream.value(withSriLankaPlaces(samplePlaces));
  return ref.watch(placesRepositoryProvider).watchPlaces();
});

// Load the complete active catalogue only while Home search is in use.
// Each Firestore query keeps the existing 100-document security-rule limit.
final searchablePlacesProvider = FutureProvider.autoDispose<List<Place>>((ref) {
  if (!ref.watch(backendReadyProvider)) return withSriLankaPlaces(samplePlaces);
  return ref.watch(placesRepositoryProvider).loadAllPlaces();
});

class PlacesRepository {
  PlacesRepository(this._db, this._storage, this._functions, {this.cloudinary});
  final CloudinaryUploads? cloudinary;
  final FirebaseFirestore _db;
  final FirebaseStorage Function() _storage;
  final FirebaseFunctions _functions;
  String newRequestId() => _db.collection('places').doc().id;

  Place _place(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data()!;
    final location = data['location'];
    return Place.fromMap(doc.id, {
      ...data,
      if (location is GeoPoint) ...{
        'latitude': location.latitude,
        'longitude': location.longitude,
      },
    });
  }

  Stream<List<Place>> watchPlaces() => _db
      .collection('places')
      .where('status', isEqualTo: 'active')
      .limit(100)
      .snapshots()
      .map((snapshot) => withSriLankaPlaces(snapshot.docs.map(_place)));

  Future<List<Place>> loadAllPlaces() async {
    final result = <Place>[];
    DocumentSnapshot<Map<String, dynamic>>? cursor;
    while (true) {
      Query<Map<String, dynamic>> query = _db
          .collection('places')
          .where('status', isEqualTo: 'active')
          .orderBy(FieldPath.documentId)
          .limit(100);
      if (cursor != null) query = query.startAfterDocument(cursor);
      final page = await query.get();
      result.addAll(page.docs.map(_place));
      if (page.docs.length < 100) return withSriLankaPlaces(result);
      cursor = page.docs.last;
    }
  }

  Future<Place?> find(String id) async {
    final guide = sriLankaPlacesById[id];
    if (guide != null) return guide;
    try {
      final doc = await _db.collection('places').doc(id).get();
      return doc.exists ? _place(doc) : null;
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied' || error.code == 'not-found') {
        return null;
      }
      rethrow;
    }
  }

  Future<void> submit({
    required String requestId,
    required Map<String, dynamic> fields,
    required List<Uint8List> images,
    required void Function(double) onProgress,
  }) async {
    if (images.isEmpty || images.length > 5) {
      throw const FormatException('Choose 1–5 photos.');
    }
    final types = images.map((image) {
      if (image.length > 5 * 1024 * 1024) {
        throw const FormatException('Each photo must be smaller than 5 MB.');
      }
      return imageContentType(image);
    }).toList();
    if (cloudinary != null) {
      await cloudinary!.submit(requestId, fields, images, onProgress);
      return;
    }
    final draft = await _functions
        .httpsCallable('beginPlaceUpload')
        .call<dynamic>({
          ...fields,
          'requestId': requestId,
          'imageCount': images.length,
        });
    if (draft.data is Map && draft.data['published'] == true) {
      onProgress(1);
      return;
    }
    for (var index = 0; index < images.length; index++) {
      final task = _storage()
          .ref('uploads/$requestId/$index')
          .putData(images[index], SettableMetadata(contentType: types[index]));
      final subscription = task.snapshotEvents.listen((snapshot) {
        if (snapshot.totalBytes > 0) {
          onProgress(
            (index + snapshot.bytesTransferred / snapshot.totalBytes) /
                (images.length + 1),
          );
        }
      });
      try {
        await task;
      } finally {
        await subscription.cancel();
      }
    }
    await _functions
        .httpsCallable(
          'publishPlace',
          options: HttpsCallableOptions(timeout: const Duration(seconds: 150)),
        )
        .call<void>({'placeId': requestId});
    onProgress(1);
  }
}
