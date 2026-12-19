import 'package:travelmate/features/auth/presentation/authentication_gate.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:travelmate/app.dart';
import 'package:travelmate/core/router/app_router.dart';
import 'package:travelmate/core/services/backend_providers.dart';
import 'package:travelmate/features/map_routes/presentation/map_screen.dart';
import 'package:travelmate/features/map_routes/presentation/plan_route_screen.dart';
import 'package:travelmate/features/map_routes/presentation/google_travel_map.dart';
import 'package:travelmate/features/plans/data/plans_repository.dart';
import 'package:travelmate/features/plans/data/trip_services.dart';
import 'package:travelmate/features/plans/domain/travel_plan.dart';
import 'package:travelmate/features/places/data/places_repository.dart';
import 'package:travelmate/features/places/data/sample_places.dart';
import 'package:travelmate/features/profile/data/profile_repository.dart';
import 'package:travelmate/features/saved/data/travel_repository.dart';

import 'plans_ui_test.dart' show MemoryPlans;
import 'backend_ui_test.dart' show CompletedGuide, TestUser;

const a = TripStop(id: 'a', name: 'Colombo', latitude: 6.9, longitude: 79.8);
const b = TripStop(id: 'b', name: 'Ella', latitude: 6.86, longitude: 81.04);
const c = TripStop(id: 'c', name: 'Mirissa', latitude: 5.94, longitude: 80.45);
TravelPlan plan(List<TripStop> stops) => TravelPlan(
  id: 'trip',
  title: 'Weekend road trip',
  departure: DateTime(2026, 11, 30),
  stops: stops,
);

class RouteServices extends TripServices {
  RouteServices()
    : super(
        MockClient((_) => throw StateError('Unexpected request')),
        null,
        () async => null,
      );
  final requests = <TravelPlan>[];
  @override
  Future<DrivingEstimate> estimate(TravelPlan value) async {
    requests.add(value);
    if (value.stops.length < 2 || value.stops.any((s) => !s.hasCoordinates)) {
      throw const FormatException('Choose map coordinates for every stop.');
    }
    return DrivingEstimate(
      value.routeKey,
      [
        for (var i = 1; i < value.stops.length; i++)
          const DrivingLeg(3600, 50000),
      ],
      geometry: value.stops
          .map((s) => RoutePoint(s.latitude!, s.longitude!))
          .toList(),
    );
  }
}

void main() {
  late MemoryPlans plans;
  late RouteServices services;
  setUp(() {
    plans = MemoryPlans();
    services = RouteServices();
  });
  tearDown(() => unawaited(plans.changes.close()));

  testWidgets(
    'Map selects private plans and plan details reopen the same complete route',
    (tester) async {
      plans.save(plan([a, b, c]));
      plans.save(
        TravelPlan(
          id: 'coast',
          title: 'Coastal getaway',
          departure: DateTime.now(),
          stops: [a, c],
        ),
      );
      appRouter.go('/map');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            backendReadyProvider.overrideWithValue(true),
            mobileProfileCompleteProvider.overrideWithValue(
              const AsyncData(true),
            ),
            authStateProvider.overrideWith((ref) => Stream.value(TestUser())),
            currentUidProvider.overrideWithValue('private-account'),
            profileProvider.overrideWith((ref) => Stream.value(null)),
            savedIdsProvider.overrideWith((ref) => Stream.value({})),
            visitedIdsProvider.overrideWith((ref) => Stream.value({})),
            plansRepositoryProvider.overrideWithValue(plans),
            tripServicesProvider.overrideWithValue(services),
            searchablePlacesProvider.overrideWith((ref) async => samplePlaces),
            mapTilesEnabledProvider.overrideWithValue(false),
            googleMapsEnabledProvider.overrideWithValue(false),
          ],
          child: TravelMateApp(guidePreferences: CompletedGuide()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Choose travel plan'));
      await tester.pumpAndSettle();
      final picker = tester.getRect(find.byType(BottomSheet));
      final tabs = tester.getRect(
        find.byType(NavigationBar, skipOffstage: false),
      );
      expect(picker.height, lessThan(320));
      expect(picker.bottom, greaterThan(tabs.center.dy));
      await tester.tap(find.text('Weekend road trip'));
      await tester.pumpAndSettle();
      expect(
        appRouter.routeInformationProvider.value.uri.queryParameters['plan'],
        'trip',
      );
      expect(find.text('2 hr · 100.0 km'), findsOneWidget);
      await tester.tap(find.byTooltip('Choose travel plan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Coastal getaway'));
      await tester.pumpAndSettle();
      expect(
        appRouter.routeInformationProvider.value.uri.queryParameters['plan'],
        'coast',
      );
      expect(find.text('1 hr · 50.0 km'), findsOneWidget);
      expect(services.requests.last.stops.map((s) => s.name), [
        'Colombo',
        'Mirissa',
      ]);
      await tester.tap(find.text('Edit travel plan'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('View route map'));
      await tester.tap(find.text('View route map'));
      await tester.pumpAndSettle();
      expect(
        appRouter.routeInformationProvider.value.uri.queryParameters['plan'],
        'coast',
      );
      expect(find.text('1 hr · 50.0 km'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUidProvider.overrideWithValue('private-account'),
          plansRepositoryProvider.overrideWithValue(plans),
          tripServicesProvider.overrideWithValue(services),
          mapTilesEnabledProvider.overrideWithValue(false),
          googleMapsEnabledProvider.overrideWithValue(false),
        ],
        child: const MaterialApp(
          home: Scaffold(body: PlanRouteScreen(id: 'trip')),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'all stops form one ordered route and updates replace the old line',
    (tester) async {
      plans.save(plan([a, b, c]));
      await mount(tester);
      expect(services.requests.last.stops.map((s) => s.name), [
        'Colombo',
        'Ella',
        'Mirissa',
      ]);
      expect(find.text('2 hr · 100.0 km'), findsOneWidget);
      expect(find.text('1. Colombo · Start'), findsOneWidget);
      expect(find.text('2. Ella'), findsOneWidget);
      expect(find.text('3. Mirissa · Destination'), findsOneWidget);
      final line = tester
          .widget<PolylineLayer>(find.byType(PolylineLayer))
          .polylines
          .single;
      expect(line.points.map((p) => p.longitude), [79.8, 81.04, 80.45]);
      plans.save(plan([a, c, b]));
      await tester.pumpAndSettle();
      expect(services.requests.last.stops.map((s) => s.name), [
        'Colombo',
        'Mirissa',
        'Ella',
      ]);
      expect(
        tester
            .widget<PolylineLayer>(find.byType(PolylineLayer))
            .polylines
            .single
            .points
            .map((p) => p.longitude),
        [79.8, 80.45, 81.04],
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a missing location removes the old route and shows an actionable error',
    (tester) async {
      plans.save(plan([a, b, c]));
      await mount(tester);
      plans.save(plan([a, const TripStop(id: 'missing', name: 'Unknown'), c]));
      await tester.pumpAndSettle();
      expect(find.byType(PolylineLayer), findsNothing);
      expect(
        find.text('Choose map coordinates for every stop.'),
        findsOneWidget,
      );
      expect(find.text('Edit travel plan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('deleted plans stop displaying their route', (tester) async {
    plans.save(plan([a, b, c]));
    await mount(tester);
    plans.plans.clear();
    plans.changes.add(null);
    await tester.pumpAndSettle();
    expect(find.byType(PolylineLayer), findsNothing);
    expect(
      find.text('This travel plan is no longer available.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
