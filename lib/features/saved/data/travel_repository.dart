import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/backend_providers.dart';
import '../../places/data/places_repository.dart';
import '../../places/domain/place.dart';

final travelRepositoryProvider = Provider(
  (ref) => TravelRepository(ref.watch(firestoreProvider)),
);
final savedIdsProvider = StreamProvider<Set<String>>((ref) {
  final uid = ref.watch(currentUidProvider);
  return uid == null
      ? Stream.value({})
      : ref.watch(travelRepositoryProvider).watchIds(uid, false);
});
final visitedIdsProvider = StreamProvider<Set<String>>((ref) {
  final uid = ref.watch(currentUidProvider);
  return uid == null
      ? Stream.value({})
      : ref.watch(travelRepositoryProvider).watchIds(uid, true);
});
final savedPlacesProvider = FutureProvider<List<Place>>((ref) async {
  final ids = await ref.watch(savedIdsProvider.future);
  final repository = ref.watch(placesRepositoryProvider);
  return (await Future.wait(ids.map(repository.find)))
      .whereType<Place>()
      .toList();
});
final visitedPlacesProvider = FutureProvider<List<Place>>((ref) async {
  final ids = await ref.watch(visitedIdsProvider.future);
  final repository = ref.watch(placesRepositoryProvider);
  return (await Future.wait(ids.map(repository.find)))
      .whereType<Place>()
      .toList();
});

class TravelRepository {
  TravelRepository(this._db);
  final FirebaseFirestore _db;
  CollectionReference<Map<String, dynamic>> _collection(
    String uid,
    bool visited,
  ) => _db
      .collection('users')
      .doc(uid)
      .collection(visited ? 'visited_places' : 'saved_places');
  Stream<Set<String>> watchIds(String uid, bool visited) => _collection(
    uid,
    visited,
  ).snapshots().map((snapshot) => snapshot.docs.map((doc) => doc.id).toSet());
  Future<void> set(
    String uid,
    String placeId, {
    required bool visited,
    required bool enabled,
  }) async {
    final doc = _collection(uid, visited).doc(placeId);
    if (enabled) {
      await doc.set({
        visited ? 'visitedAt' : 'savedAt': FieldValue.serverTimestamp(),
      });
    } else {
      await doc.delete();
    }
  }
}
