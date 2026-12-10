import 'dart:convert';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/services/backend_providers.dart';
import '../../plans/domain/travel_plan.dart';

final packingSharingProvider = Provider((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  final config = ref.watch(backendFeaturesProvider).asData?.value ?? {};
  return PackingSharing(
    client,
    Uri.tryParse(config['mediaBackendUrl'] as String? ?? ''),
    () async => ref.read(authProvider).currentUser?.getIdToken(),
  );
});

class SharedPackingReference {
  const SharedPackingReference(this.ownerUid, this.listId, this.ownerName);
  final String ownerUid, listId, ownerName;
}

final sharedPackingProvider = StreamProvider<List<SharedPackingReference>>((
  ref,
) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value([]);
  return ref
      .watch(firestoreProvider)
      .collection('users')
      .doc(uid)
      .collection('shared_packing_lists')
      .orderBy('createdAt', descending: true)
      .snapshots(includeMetadataChanges: true)
      .where((s) => !s.metadata.isFromCache)
      .map(
        (s) => s.docs.map((d) {
          final value = d.data();
          return SharedPackingReference(
            value['ownerUid'] as String,
            value['listId'] as String,
            value['ownerName'] as String? ?? '',
          );
        }).toList(),
      );
});
typedef SharedListKey = ({String ownerUid, String listId});
final packingMembersProvider = StreamProvider.autoDispose
    .family<List<Map<String, dynamic>>, SharedListKey>((ref, key) {
      if (ref.watch(currentUidProvider) != key.ownerUid) {
        return Stream.value([]);
      }
      return ref
          .watch(firestoreProvider)
          .collection('users')
          .doc(key.ownerUid)
          .collection('packing_lists')
          .doc(key.listId)
          .collection('members')
          .snapshots(includeMetadataChanges: true)
          .where((s) => !s.metadata.isFromCache)
          .map((s) => s.docs.map((d) => d.data()).toList());
    });
typedef SharedPlanKey = ({String ownerUid, String planId});

class SharedPlanReference {
  const SharedPlanReference(this.ownerUid, this.planId, this.ownerName);
  final String ownerUid, planId, ownerName;
}

final sharedPlansProvider = StreamProvider<List<SharedPlanReference>>((ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) return Stream.value([]);
  return ref
      .watch(firestoreProvider)
      .collection('users')
      .doc(uid)
      .collection('shared_plans')
      .orderBy('createdAt', descending: true)
      .snapshots(includeMetadataChanges: true)
      .where((s) => !s.metadata.isFromCache)
      .map(
        (s) => s.docs.map((d) {
          final value = d.data();
          return SharedPlanReference(
            value['ownerUid'] as String,
            value['planId'] as String,
            value['ownerName'] as String? ?? '',
          );
        }).toList(),
      );
});
final planMembersProvider = StreamProvider.autoDispose
    .family<List<Map<String, dynamic>>, SharedPlanKey>((ref, key) {
      if (ref.watch(currentUidProvider) != key.ownerUid) {
        return Stream.value([]);
      }
      return ref
          .watch(firestoreProvider)
          .collection('users')
          .doc(key.ownerUid)
          .collection('travel_plans')
          .doc(key.planId)
          .collection('members')
          .snapshots(includeMetadataChanges: true)
          .where((s) => !s.metadata.isFromCache)
          .map((s) => s.docs.map((d) => d.data()).toList());
    });
final sharedPlanProvider = StreamProvider.autoDispose
    .family<TravelPlan?, SharedPlanKey>((ref, key) {
      if (ref.watch(currentUidProvider) == null) return Stream.value(null);
      return ref
          .watch(firestoreProvider)
          .collection('users')
          .doc(key.ownerUid)
          .collection('travel_plans')
          .doc(key.planId)
          .snapshots(includeMetadataChanges: true)
          .where((s) => !s.metadata.isFromCache)
          .map((d) => d.exists ? TravelPlan.fromMap(d.id, d.data()!) : null);
    });

class PackingSharing {
  PackingSharing(this.client, this.endpoint, this.token);
  final http.Client client;
  final Uri? endpoint;
  final Future<String?> Function() token;
  Future<void> send(
    String operation,
    Map<String, dynamic> input, {
    bool plan = false,
  }) async {
    if (endpoint?.scheme != 'https' ||
        endpoint!.host.isEmpty ||
        endpoint!.userInfo.isNotEmpty) {
      throw const FormatException(
        'Sharing is connecting. Please retry shortly.',
      );
    }
    final idToken = await token();
    if (idToken == null) throw const FormatException('Please sign in again.');
    final response = await client
        .post(
          endpoint!.replace(
            path: '/v1/${plan ? 'plan-sharing' : 'packing'}/$operation',
            query: null,
            fragment: null,
          ),
          headers: {
            'Authorization': 'Bearer $idToken',
            'Content-Type': 'application/json',
          },
          body: jsonEncode(input),
        )
        .timeout(const Duration(seconds: 40))
        .onError<TimeoutException>(
          (_, _) => throw const FormatException(
            'Sharing timed out. Check your connection and retry.',
          ),
        )
        .onError<http.ClientException>(
          (_, _) => throw const FormatException(
            'Check your internet connection and retry sharing.',
          ),
        );
    dynamic data;
    try {
      if (response.body.length > 65536) throw const FormatException();
      data = jsonDecode(response.body);
      if (data is! Map) throw const FormatException();
    } catch (_) {
      throw const FormatException('Sharing could not finish. Please retry.');
    }
    if (response.statusCode != 200) {
      throw FormatException(
        (data['error'] is Map && data['error']['message'] is String
                ? data['error']['message'] as String
                : null) ??
            'Sharing could not finish. Please retry.',
      );
    }
    if (![
      data['shared'],
      data['removed'],
      data['updated'],
      data['deleting'],
      data['deleted'],
    ].contains(true)) {
      throw const FormatException('Sharing could not finish. Please retry.');
    }
  }
}
