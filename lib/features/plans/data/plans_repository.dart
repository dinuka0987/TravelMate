import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/backend_providers.dart';
import '../domain/travel_plan.dart';
import '../../packing/data/packing_sharing.dart';

final plansRepositoryProvider = Provider(
  (ref) => PlansRepository(
    ref.watch(firestoreProvider),
    sharing: ref.watch(packingSharingProvider),
  ),
);
final plansProvider = StreamProvider<List<TravelPlan>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value([]);
  return ref.watch(plansRepositoryProvider).watch(uid);
});
final planProvider = StreamProvider.family<TravelPlan?, String>((ref, id) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value(null);
  return ref.watch(plansRepositoryProvider).watchOne(uid, id);
});

class PlansRepository {
  PlansRepository(this.db, {this.sharing});
  final FirebaseFirestore db;
  final PackingSharing? sharing;
  CollectionReference<Map<String, dynamic>> _plans(String uid) =>
      db.collection('users').doc(uid).collection('travel_plans');
  DocumentReference<Map<String, dynamic>> _packingList(String uid, String id) =>
      db.collection('users').doc(uid).collection('packing_lists').doc(id);
  String newStopId() => db.collection('unused_ids').doc().id;
  Stream<List<TravelPlan>> watch(String uid) =>
      _plans(uid)
          .orderBy('createdAt', descending: true)
          .limit(100)
          .snapshots()
          .map(
            (s) => TravelPlan.ordered(
              s.docs.map((d) => TravelPlan.fromMap(d.id, d.data())).toList(),
            ),
          );
  Stream<TravelPlan?> watchOne(String uid, String id) =>
      _plans(uid)
          .doc(id)
          .snapshots()
          .map((d) => d.exists ? TravelPlan.fromMap(d.id, d.data()!) : null);

  Future<String> create(
    String uid,
    String title,
    DateTime departure,
    String notes,
  ) async {
    _details(title, notes);
    final document = _plans(uid).doc();
    final batch = db.batch();
    batch.set(document, {
      'title': title.trim(),
      'notes': notes.trim(),
      'departure': Timestamp.fromDate(departure),
      'stops': [],
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(_packingList(uid, document.id), {
      'title': title.trim(),
      'planId': document.id,
      'participants': 1,
      'deleting': false,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
    return document.id;
  }

  Future<void> updateDetails(
    String uid,
    String id,
    String title,
    DateTime departure,
    String notes,
  ) async {
    _details(title, notes);
    final list = _packingList(uid, id);
    await db.runTransaction((tx) async {
      final packing = (await tx.get(list)).data();
      tx.update(_plans(uid).doc(id), {
        'title': title.trim(),
        'notes': notes.trim(),
        'departure': Timestamp.fromDate(departure),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (packing?['planId'] == id) {
        tx.update(list, {
          'title': title.trim(),
          'participants': (packing?['memberUids'] as List? ?? []).length + 1,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  Future<void> selectPlan(String uid, String id, bool selected) => _plans(uid)
      .doc(id)
      .update({
        'selected': selected,
        'updatedAt': FieldValue.serverTimestamp(),
      });

  Future<void> reorderPlans(String uid, List<String> ids) async {
    if (ids.length > 100 ||
        ids.toSet().length != ids.length ||
        ids.any((id) => id.isEmpty || id.contains('/') || id.length > 128)) {
      throw const FormatException('Reorder up to 100 travel plans at a time.');
    }
    final batch = db.batch();
    for (var i = 0; i < ids.length; i++) {
      batch.update(_plans(uid).doc(ids[i]), {
        'listOrder': i,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }

  void _details(String title, String notes) {
    if (title.trim().isEmpty ||
        title.trim().length > 80 ||
        notes.trim().length > 2000) {
      throw const FormatException(
        'Enter a title up to 80 characters and notes up to 2000 characters.',
      );
    }
  }

  Future<void> _changeStops(
    String uid,
    String id,
    List<TripStop> Function(List<TripStop>) change,
  ) async {
    final doc = _plans(uid).doc(id);
    await db.runTransaction((tx) async {
      final snapshot = await tx.get(doc);
      if (!snapshot.exists) {
        throw const FormatException('This plan was deleted.');
      }
      final plan = TravelPlan.fromMap(id, snapshot.data()!);
      final stops = change([...plan.stops]);
      if (stops.length > TravelPlan.maxStops) {
        throw const FormatException('A plan can have up to 20 stops.');
      }
      tx.update(doc, {
        'stops': stops.map((s) => s.toMap()).toList(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> saveStop(
    String uid,
    String id,
    TripStop stop, {
    bool isNew = false,
  }) => _changeStops(uid, id, (stops) {
    final index = stops.indexWhere((s) => s.id == stop.id);
    if (isNew && index < 0) {
      stops.add(stop);
    } else if (index >= 0) {
      // Preserve a visited marker changed on another device while editing.
      stops[index] = stop.withVisited(stops[index].visited);
    } else {
      throw const FormatException('This stop was removed. Add it again.');
    }
    return stops;
  });
  Future<void> removeStop(String uid, String id, String stopId) => _changeStops(
    uid,
    id,
    (stops) => stops.where((s) => s.id != stopId).toList(),
  );
  Future<void> replaceStopLocation(
    String uid,
    String id,
    String stopId,
    TripStop location,
  ) {
    if (!location.hasCoordinates ||
        location.name.trim().isEmpty ||
        location.name.trim().length > 120) {
      throw const FormatException(
        'Choose a valid location with a name up to 120 characters.',
      );
    }
    return _changeStops(uid, id, (stops) {
      final index = stops.indexWhere((s) => s.id == stopId);
      if (index < 0) {
        throw const FormatException(
          'This stop was removed. Return to the plan.',
        );
      }
      final current = stops[index];
      stops[index] = TripStop(
        id: current.id,
        name: location.name.trim(),
        address: location.address,
        latitude: location.latitude,
        longitude: location.longitude,
        placeId: location.placeId,
        notes: current.notes,
        stayMinutes: current.stayMinutes,
        visited: current.visited,
      );
      return stops;
    });
  }

  Future<void> markVisited(String uid, String id, String stopId, bool value) =>
      _changeStops(
        uid,
        id,
        (stops) => stops
            .map((s) => s.id == stopId ? s.withVisited(value) : s)
            .toList(),
      );
  Future<void> moveStop(String uid, String id, String stopId, int direction) =>
      _changeStops(uid, id, (stops) {
        final index = stops.indexWhere((s) => s.id == stopId);
        final target = index + direction;
        if (index >= 0 && target >= 0 && target < stops.length) {
          final stop = stops.removeAt(index);
          stops.insert(target, stop);
        }
        return stops;
      });
  Future<void> delete(String uid, String id) async {
    final doc = _plans(uid).doc(id);
    final list = _packingList(uid, id);
    final needsBackend = await db.runTransaction((tx) async {
      final data = (await tx.get(doc)).data();
      if (data == null) return false;
      final packing = (await tx.get(list)).data();
      final linked = packing?['planId'] == id;
      if ((data['friendUids'] as List? ?? []).isNotEmpty ||
          (linked && (packing?['memberUids'] as List? ?? []).isNotEmpty)) {
        return true;
      }
      if (linked) {
        tx.update(list, {
          'planId': '',
          'participants': 1,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
      tx.delete(doc);
      return false;
    });
    if (!needsBackend) return;
    if (sharing == null) {
      throw const FormatException('Sharing is unavailable. Please retry.');
    }
    await sharing!.send('delete', {'planId': id}, plan: true);
  }
}
