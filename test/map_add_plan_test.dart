import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelmate/core/services/backend_providers.dart';
import 'package:travelmate/features/map_routes/presentation/add_map_stop_screen.dart';
import 'package:travelmate/features/map_routes/presentation/google_travel_map.dart';
import 'package:travelmate/features/map_routes/presentation/map_screen.dart';
import 'package:travelmate/features/places/data/places_repository.dart';
import 'package:travelmate/features/places/data/sample_places.dart';
import 'package:travelmate/features/plans/data/plans_repository.dart';
import 'package:travelmate/features/plans/data/trip_services.dart';
import 'package:travelmate/features/plans/domain/travel_plan.dart';

import 'map_screen_test.dart' show MapServices;
import 'plans_ui_test.dart' show MemoryPlans;

class FailingPlans extends MemoryPlans {
  bool fail = true;
  @override
  Future<void> saveStop(
    String uid,
    String id,
    TripStop stop, {
    bool isNew = false,
  }) async {
    if (fail) throw const FormatException('Unable to save. Please retry.');
    return super.saveStop(uid, id, stop, isNew: isNew);
  }
}

const lake = TripStop(
  id: 'search-result',
  name: 'Kandy Lake',
  address: 'Kandy, Sri Lanka',
  latitude: 7.29,
  longitude: 80.64,
);
TravelPlan trip(String id, List<TripStop> stops) => TravelPlan(
  id: id,
  title: 'Weekend trip',
  departure: DateTime.now(),
  stops: stops,
);

void main() {
  late MemoryPlans plans;
  setUp(() => plans = MemoryPlans());
  tearDown(() => unawaited(plans.changes.close()));
  Future<void> launch(WidgetTester tester, {bool map = true}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUidProvider.overrideWithValue('owner'),
          plansRepositoryProvider.overrideWithValue(plans),
          plansProvider.overrideWith((ref) => plans.watch('owner')),
          mapTilesEnabledProvider.overrideWithValue(false),
          googleMapsEnabledProvider.overrideWithValue(false),
          searchablePlacesProvider.overrideWith((ref) async => samplePlaces),
          tripServicesProvider.overrideWithValue(MapServices()),
        ],
        child: MaterialApp(
          home: map
              ? const Scaffold(body: MapScreen())
              : const AddMapStopScreen(location: lake),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'search result appears on map and appends to an existing plan with coordinates and notes',
    (tester) async {
      const start = TripStop(
        id: 'start',
        name: 'Colombo',
        latitude: 6.9,
        longitude: 79.8,
      );
      plans.save(trip('weekend', [start]));
      await launch(tester);
      await tester.tap(find.byType(SearchBar));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('map_search')), 'Kandy');
      expect(find.text('Find a destination'), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
      await tester.tap(find.byTooltip('Search map'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kandy Lake'));
      await tester.pumpAndSettle();
      expect(find.text('Kandy Lake'), findsWidgets);
      await tap(tester, find.byTooltip('Destination actions'));
      await tap(tester, find.text('Add to plan'));
      await tap(tester, find.byKey(const ValueKey('choose-plan-weekend')));
      expect(find.text('Visit time (minutes)'), findsNothing);
      await tester.enterText(
        find.byKey(const Key('map-stop-notes')),
        'Evening walk',
      );
      await tap(tester, find.text('Add stop'));
      final stops = plans.plans['weekend']!.stops;
      expect(stops.length, 2);
      expect(stops.first.name, 'Colombo');
      expect(stops.last.name, 'Kandy Lake');
      expect(stops.last.latitude, 7.29);
      expect(stops.last.longitude, 80.64);
      expect(stops.last.stayMinutes, 60);
      expect(stops.last.notes, 'Evening walk');
      expect(stops.last.id.length, 20);
      expect(find.text('Added to Weekend trip'), findsOneWidget);
      expect(find.text('View plan'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Added to Weekend trip'), findsNothing);
      expect(find.text('View plan'), findsNothing);
      expect(find.byType(MapScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a new plan can be created from the selected location and starts with that location',
    (tester) async {
      await launch(tester, map: false);
      await tap(tester, find.text('New travel plan'));
      await tester.enterText(
        find.byKey(const Key('plan_title')),
        'Lake getaway',
      );
      await tap(tester, find.text('Save plan'));
      expect(find.text('Selected: Lake getaway'), findsOneWidget);
      expect(find.byKey(const Key('map-stop-stay')), findsNothing);
      await tap(tester, find.text('Add as starting point'));
      expect(plans.plans.values.single.stops.single.name, 'Kandy Lake');
      expect(plans.plans.values.single.stops.single.stayMinutes, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('full plans cannot receive another map location', (tester) async {
    plans.save(
      trip(
        'full',
        List.generate(20, (i) => TripStop(id: '$i', name: 'Stop $i')),
      ),
    );
    await launch(tester, map: false);
    expect(find.text('20 stops · Full'), findsOneWidget);
    await tap(tester, find.byKey(const ValueKey('choose-plan-full')));
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Add stop'))
          .onPressed,
      isNull,
    );
    expect(plans.plans['full']!.stops.length, 20);
  });

  testWidgets('save failures keep the selected plan and allow retry', (
    tester,
  ) async {
    plans = FailingPlans()..save(trip('weekend', []));
    await launch(tester, map: false);
    await tap(tester, find.byKey(const ValueKey('choose-plan-weekend')));
    await tap(tester, find.text('Add as starting point'));
    expect(find.text('Unable to save. Please retry.'), findsOneWidget);
    expect(plans.plans['weekend']!.stops, isEmpty);
    (plans as FailingPlans).fail = false;
    await tap(tester, find.text('Add as starting point'));
    expect(plans.plans['weekend']!.stops.single.name, 'Kandy Lake');
    expect(tester.takeException(), isNull);
  });
}
