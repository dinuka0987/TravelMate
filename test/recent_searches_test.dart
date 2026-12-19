import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travelmate/core/services/backend_providers.dart';
import 'package:travelmate/features/map_routes/data/recent_searches.dart';
import 'package:travelmate/features/map_routes/presentation/google_travel_map.dart';
import 'package:travelmate/features/map_routes/presentation/map_screen.dart';
import 'package:travelmate/features/places/data/places_repository.dart';
import 'package:travelmate/features/places/data/sample_places.dart';
import 'package:travelmate/features/plans/data/trip_services.dart';
import 'package:travelmate/features/plans/domain/travel_plan.dart';

import 'map_screen_test.dart' show MapServices;

class MemorySearchPreferences extends Fake implements SharedPreferencesAsync {
  final values = <String, String>{};
  @override
  Future<String?> getString(String key) async => values[key];
  @override
  Future<void> setString(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }
}

class CountSearches extends MapServices {
  int calls = 0;
  @override
  Future<List<LocationResult>> findLocations(String query) async {
    calls++;
    return super.findLocations(query);
  }
}

const lake = TripStop(
  id: 'lake',
  name: 'Kandy Lake',
  address: 'Kandy, Sri Lanka',
  latitude: 7.29,
  longitude: 80.64,
);
const city = TripStop(
  id: 'city',
  name: 'Colombo',
  address: 'Sri Lanka',
  latitude: 6.9,
  longitude: 79.8,
);

void main() {
  ProviderContainer container(RecentSearchStore store, String uid) =>
      ProviderContainer(
        overrides: [
          currentUidProvider.overrideWithValue(uid),
          recentSearchStoreProvider.overrideWithValue(store),
        ],
      );

  test('recent locations persist across reopening and remain separate for each account', () async {
    final preferences = MemorySearchPreferences();
    final store = RecentSearchStore(preferences: preferences);
    final alice = container(store, 'alice');
    await alice.read(recentSearchesProvider.future);
    await alice.read(recentSearchesProvider.notifier).remember(lake);
    alice.dispose();
    final reopened = container(store, 'alice');
    final bob = container(store, 'bob');
    addTearDown(reopened.dispose);
    addTearDown(bob.dispose);
    expect(
      (await reopened.read(recentSearchesProvider.future)).single.name,
      'Kandy Lake',
    );
    expect(await bob.read(recentSearchesProvider.future), isEmpty);
    await bob.read(recentSearchesProvider.notifier).remember(city);
    expect((await store.load('alice')).single.name, 'Kandy Lake');
    expect((await store.load('bob')).single.name, 'Colombo');
    final encoded = preferences.values[store.key('alice')]!;
    expect(encoded, isNot(contains('notes')));
    expect(encoded, isNot(contains('visited')));
  });

  test('history is bounded, most recent first, and serialized clear removes stored history', () async {
    final preferences = MemorySearchPreferences();
    final store = RecentSearchStore(preferences: preferences);
    final owner = container(store, 'owner');
    addTearDown(owner.dispose);
    await owner.read(recentSearchesProvider.future);
    final history = owner.read(recentSearchesProvider.notifier);
    for (var i = 0; i < 12; i++) {
      await history.remember(
        TripStop(id: '$i', name: 'Place $i', latitude: 7, longitude: 80),
      );
    }
    expect(owner.read(recentSearchesProvider).requireValue.length, 10);
    expect(
      owner.read(recentSearchesProvider).requireValue.first.name,
      'Place 11',
    );
    await history.remember(
      const TripStop(id: 'again', name: 'PLACE 2', latitude: 7, longitude: 80),
    );
    expect(owner.read(recentSearchesProvider).requireValue.length, 10);
    expect(
      owner.read(recentSearchesProvider).requireValue.first.name,
      'PLACE 2',
    );
    final adding = history.remember(lake);
    final clearing = history.clear();
    await Future.wait([adding, clearing]);
    expect(owner.read(recentSearchesProvider).requireValue, isEmpty);
    expect(preferences.values.containsKey(store.key('owner')), isFalse);
  });

  test('invalid stored locations are ignored and corrupt storage does not break map search', () async {
    final preferences = MemorySearchPreferences();
    final store = RecentSearchStore(preferences: preferences);
    preferences.values[store.key('owner')] = jsonEncode([
      {'name': 'Impossible', 'address': '', 'latitude': 100, 'longitude': 80},
      {
        'name': 'Kandy Lake',
        'address': 'Kandy',
        'latitude': 7.29,
        'longitude': 80.64,
      },
      {'name': 'Missing coordinates'},
    ]);
    expect((await store.load('owner')).single.name, 'Kandy Lake');
    preferences.values[store.key('owner')] = 'broken json';
    expect(await store.load('owner'), isEmpty);
  });

  testWidgets(
    'recent suggestions filter immediately, reopen a pin, and can be cleared',
    (tester) async {
      final preferences = MemorySearchPreferences();
      final store = RecentSearchStore(preferences: preferences);
      await store.save('owner', [lake, city]);
      final services = CountSearches();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentUidProvider.overrideWithValue('owner'),
            recentSearchStoreProvider.overrideWithValue(store),
            mapTilesEnabledProvider.overrideWithValue(false),
            googleMapsEnabledProvider.overrideWithValue(false),
            searchablePlacesProvider.overrideWith((ref) async => samplePlaces),
            tripServicesProvider.overrideWithValue(services),
          ],
          child: const MaterialApp(home: Scaffold(body: MapScreen())),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('map_search')));
      await tester.pumpAndSettle();
      expect(find.text('Recent searches'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Ella'), findsNothing);
      expect(find.widgetWithText(ListTile, 'Mirissa Beach'), findsNothing);
      expect(find.widgetWithText(ListTile, 'Sigiriya'), findsNothing);
      expect(find.widgetWithText(ListTile, 'Kandy Lake'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('map_search')), 'Kandy');
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.widgetWithText(ListTile, 'Colombo'), findsNothing);
      await tester.tap(find.widgetWithText(ListTile, 'Kandy Lake'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Destination actions'), findsOneWidget);
      expect(services.calls, 0);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('map_search')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear history'));
      await tester.pumpAndSettle();
      expect(find.text('Recent searches'), findsNothing);
      expect(await store.load('owner'), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}
