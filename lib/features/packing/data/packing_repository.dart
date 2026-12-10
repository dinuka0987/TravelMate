import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/backend_providers.dart';
import '../domain/packing_list.dart';
import 'packing_sharing.dart';

final packingRepositoryProvider = Provider(
  (ref) => PackingRepository(
    ref.watch(firestoreProvider),
    sharing: ref.watch(packingSharingProvider),
  ),
);
final packingListsProvider = StreamProvider<List<PackingList>>((ref) {
  final uid = ref.watch(currentUidProvider);
  return uid == null
      ? Stream.value([])
      : ref.watch(packingRepositoryProvider).watchLists(uid);
});
final packingListProvider = StreamProvider.autoDispose
    .family<PackingList?, String>((ref, id) {
      final uid = ref.watch(currentUidProvider);
      return uid == null
          ? Stream.value(null)
          : ref.watch(packingRepositoryProvider).watchList(uid, id);
    });
final packingItemsProvider = StreamProvider.autoDispose
    .family<List<PackingItem>, String>((ref, id) {
      final uid = ref.watch(currentUidProvider);
      return uid == null
          ? Stream.value([])
          : ref.watch(packingRepositoryProvider).watchItems(uid, id);
    });

final sharedPackingListProvider = StreamProvider.autoDispose
    .family<PackingList?, SharedListKey>((ref, key) {
      if (ref.watch(currentUidProvider) == null) return Stream.value(null);
      return ref
          .watch(packingRepositoryProvider)
          .watchSharedList(key.ownerUid, key.listId);
    });
final sharedPackingItemsProvider = StreamProvider.autoDispose
    .family<List<PackingItem>, SharedListKey>((ref, key) {
      if (ref.watch(currentUidProvider) == null) return Stream.value([]);
      return ref
          .watch(packingRepositoryProvider)
          .watchSharedItems(key.ownerUid, key.listId);
    });

class PackingRepository {
  PackingRepository(this.db, {this.sharing});
  final FirebaseFirestore db;
  final PackingSharing? sharing;
  // Shared data must be confirmed for the current authenticated account before
  // display; a different account must never replay another user's disk cache.
  Stream<PackingList?> watchSharedList(String owner, String id) =>
      lists(owner)
          .doc(id)
          .snapshots(includeMetadataChanges: true)
          .where((d) => !d.metadata.isFromCache)
          .map((d) => d.exists ? PackingList.fromMap(d.id, d.data()!) : null);
  Stream<List<PackingItem>> watchSharedItems(String owner, String id) =>
      lists(owner)
          .doc(id)
          .collection('items')
          .orderBy('createdAt')
          .snapshots(includeMetadataChanges: true)
          .where((s) => !s.metadata.isFromCache)
          .map(
            (s) =>
                s.docs.map((d) => PackingItem.fromMap(d.id, d.data())).toList(),
          );
  CollectionReference<Map<String, dynamic>> lists(String uid) =>
      db.collection('users').doc(uid).collection('packing_lists');
  Stream<List<PackingList>> watchLists(String uid) =>
      lists(uid)
          .orderBy('createdAt', descending: true)
          .snapshots()
          .map(
            (s) => PackingList.ordered(
              s.docs.map((d) => PackingList.fromMap(d.id, d.data())).toList(),
            ),
          );
  Stream<PackingList?> watchList(String uid, String id) =>
      lists(uid)
          .doc(id)
          .snapshots()
          .map((d) => d.exists ? PackingList.fromMap(d.id, d.data()!) : null);
  Stream<List<PackingItem>> watchItems(String uid, String id) => lists(uid)
      .doc(id)
      .collection('items')
      .orderBy('createdAt')
      .snapshots()
      .map(
        (s) => s.docs.map((d) => PackingItem.fromMap(d.id, d.data())).toList(),
      );
  String newListId(String uid) => lists(uid).doc().id;
  String newItemId(String uid, String id) =>
      lists(uid).doc(id).collection('items').doc().id;
  Future<void> saveList(
    String uid,
    PackingList list, {
    bool isNew = false,
  }) async {
    PackingList.validate(list.title, list.participants, list.planId);
    final doc = lists(uid).doc(list.id);
    await db.runTransaction((tx) async {
      final before = await tx.get(doc);
      if (before.exists && before.data()!['deleting'] == true) {
        throw const FormatException('This list is being deleted.');
      }
      if (!before.exists && !isNew) {
        throw const FormatException('This list was deleted.');
      }
      // Retrying a create uses the same document ID and cannot duplicate a list.
      if (before.exists && isNew) return;
      final data = <String, dynamic>{
        'title': list.title.trim(),
        'participants':
            (before.data()?['memberUids'] as List? ?? []).length + 1,
        'planId': list.planId,
        'deleting': false,
        'createdAt':
            before.data()?['createdAt'] ?? FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (before.exists) {
        data.remove('createdAt');
        tx.update(doc, data);
      } else {
        tx.set(doc, data);
      }
    });
  }

  Future<void> saveItem(
    String uid,
    String listId,
    PackingItem item, {
    bool isNew = false,
  }) async {
    item.validate();
    final parent = lists(uid).doc(listId),
        doc = lists(uid).doc(listId).collection('items').doc(item.id);
    await db.runTransaction((tx) async {
      final list = await tx.get(parent), before = await tx.get(doc);
      if (!list.exists || list.data()!['deleting'] == true) {
        throw const FormatException(
          'This list was deleted or is being deleted.',
        );
      }
      if (!before.exists && !isNew) {
        throw const FormatException('This item was removed.');
      }
      if (before.exists && isNew) return;
      tx.set(doc, {
        ...item.toMap(),
        'packedFor': 0,
        'createdAt':
            before.data()?['createdAt'] ?? FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> reorderLists(String uid, List<PackingList> ordered) async {
    if (ordered.length > 400 ||
        ordered.map((l) => l.id).toSet().length != ordered.length ||
        ordered.any((l) => l.deleting || l.id.isEmpty || l.id.contains('/'))) {
      throw const FormatException(
        'Reorder up to 400 active packing lists at a time.',
      );
    }
    final batch = db.batch();
    for (var i = 0; i < ordered.length; i++) {
      batch.update(lists(uid).doc(ordered[i].id), {
        'listOrder': i,
        'participants': ordered[i].memberUids.length + 1,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }

  Future<void> markPacked(
    String uid,
    String listId,
    String itemId,
    int participants,
    bool value,
  ) => lists(uid).doc(listId).collection('items').doc(itemId).update({
    'packedFor': value ? participants : 0,
    'updatedAt': FieldValue.serverTimestamp(),
  });
  Future<void> reorderItems(
    String uid,
    String listId,
    List<String> itemIds,
  ) async {
    if (itemIds.length > 1000 ||
        itemIds.toSet().length != itemIds.length ||
        itemIds.any(
          (id) => id.isEmpty || id.length > 128 || id.contains('/'),
        )) {
      throw const FormatException(
        'Packing lists can reorder up to 1,000 items.',
      );
    }
    final doc = lists(uid).doc(listId);
    await db.runTransaction((tx) async {
      final snapshot = await tx.get(doc);
      if (!snapshot.exists || snapshot.data()!['deleting'] == true) {
        throw const FormatException(
          'This list was deleted or is being deleted.',
        );
      }
      tx.update(doc, {
        'itemOrder': itemIds,
        'participants':
            (snapshot.data()?['memberUids'] as List? ?? []).length + 1,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> deleteItem(String uid, String listId, String itemId) =>
      lists(uid).doc(listId).collection('items').doc(itemId).delete();
  Future<void> deleteList(String uid, String id) async {
    final doc = lists(uid).doc(id);
    final before = await doc.get(const GetOptions(source: Source.server));
    if ((before.data()?['memberUids'] as List? ?? []).isNotEmpty) {
      if (sharing == null) {
        throw const FormatException(
          'Sharing service unavailable. Please retry.',
        );
      }
      await sharing!.send('begin-delete', {'listId': id});
    }
    // Freeze new item writes first. Failed/interrupted deletion can be resumed.
    final exists = await db.runTransaction((tx) async {
      final snapshot = await tx.get(doc);
      if (!snapshot.exists) return false;
      tx.update(doc, {
        'deleting': true,
        'participants':
            (snapshot.data()?['memberUids'] as List? ?? []).length + 1,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return true;
    });
    if (!exists) return;
    while (true) {
      final page = await doc
          .collection('items')
          .limit(400)
          .get(const GetOptions(source: Source.server));
      if (page.docs.isEmpty) break;
      final batch = db.batch();
      for (final item in page.docs) {
        batch.delete(item.reference);
      }
      await batch.commit();
    }
    await doc.delete();
  }
}
