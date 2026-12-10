import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/services/backend_providers.dart';
import '../../plans/domain/travel_plan.dart';

final recentSearchStoreProvider = Provider((ref) => RecentSearchStore());
final recentSearchesProvider =
    AsyncNotifierProvider<RecentSearches, List<TripStop>>(RecentSearches.new);

String recentLocationKey(TripStop stop) =>
    '${stop.name.trim().toLowerCase()}|${stop.latitude}|${stop.longitude}';

class RecentSearchStore {
  RecentSearchStore({SharedPreferencesAsync? preferences})
    : _providedPreferences = preferences;
  final SharedPreferencesAsync? _providedPreferences;
  static const limit = 10;
  late final preferences = _providedPreferences ?? SharedPreferencesAsync();
  String key(String uid) => 'map_recent_locations_v1_$uid';

  Future<List<TripStop>> load(String uid) async {
    final raw = await preferences.getString(key(uid));
    if (raw == null || raw.length > 20000) return [];
    try {
      final data = jsonDecode(raw);
      if (data is! List) return [];
      final result = <TripStop>[];
      final seen = <String>{};
      for (final item in data) {
        if (item is! Map ||
            item['name'] is! String ||
            item['address'] is! String ||
            item['latitude'] is! num ||
            item['longitude'] is! num) {
          continue;
        }
        final stop = TripStop(
          id: 'recent-location',
          name: item['name'] as String,
          address: item['address'] as String,
          latitude: (item['latitude'] as num).toDouble(),
          longitude: (item['longitude'] as num).toDouble(),
          placeId: item['placeId'] is String ? item['placeId'] as String : '',
        );
        if (stop.name.trim().isEmpty ||
            stop.name.length > 120 ||
            stop.address.length > 300 ||
            stop.placeId.length > 128 ||
            !stop.hasCoordinates ||
            !seen.add(recentLocationKey(stop))) {
          continue;
        }
        result.add(stop);
        if (result.length == limit) break;
      }
      return result;
    } on FormatException {
      return [];
    }
  }

  Future<void> save(String uid, List<TripStop> locations) =>
      preferences.setString(
        key(uid),
        jsonEncode([
          for (final stop in locations.take(limit))
            {
              'name': stop.name,
              'address': stop.address,
              'latitude': stop.latitude,
              'longitude': stop.longitude,
              'placeId': stop.placeId,
            },
        ]),
      );
  Future<void> clear(String uid) => preferences.remove(key(uid));
}

class RecentSearches extends AsyncNotifier<List<TripStop>> {
  Future<void> _pending = Future.value();
  @override
  Future<List<TripStop>> build() async {
    final uid = ref.watch(currentUidProvider);
    if (uid == null) return [];
    try {
      return await ref.read(recentSearchStoreProvider).load(uid);
    } catch (_) {
      return [];
    }
  }

  Future<void> remember(TripStop stop) {
    if (!stop.hasCoordinates || stop.name.trim().isEmpty) return Future.value();
    return _change(
      (items) => [
        stop,
        ...items.where(
          (item) => recentLocationKey(item) != recentLocationKey(stop),
        ),
      ].take(RecentSearchStore.limit).toList(),
    );
  }

  Future<void> clear() => _change((_) => [], remove: true);

  Future<void> _change(
    List<TripStop> Function(List<TripStop>) update, {
    bool remove = false,
  }) {
    final uid = ref.read(currentUidProvider);
    if (uid == null) return Future.value();
    final store = ref.read(recentSearchStoreProvider);
    final operation = _pending.then((_) async {
      if (!ref.mounted || ref.read(currentUidProvider) != uid) return;
      final items = await future;
      if (!ref.mounted || ref.read(currentUidProvider) != uid) return;
      final next = update(items);
      if (remove) {
        await store.clear(uid);
      } else {
        await store.save(uid, next);
      }
      if (ref.mounted && ref.read(currentUidProvider) == uid) {
        state = AsyncData(next);
      }
    });
    _pending = operation.catchError((_) {});
    return operation;
  }
}
