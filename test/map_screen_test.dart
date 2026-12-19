import 'package:travelmate/features/auth/presentation/authentication_gate.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:travelmate/app.dart';
import 'package:travelmate/core/router/app_router.dart';
import 'package:travelmate/core/services/backend_providers.dart';
import 'package:travelmate/core/services/external_links.dart';
import 'package:travelmate/features/map_routes/data/device_location.dart';
import 'package:travelmate/features/map_routes/presentation/map_screen.dart';
import 'package:travelmate/features/map_routes/presentation/add_map_stop_screen.dart';
import 'package:travelmate/features/plans/data/plans_repository.dart';
import 'package:travelmate/features/places/data/places_repository.dart';
import 'package:travelmate/features/places/data/sample_places.dart';
import 'package:travelmate/features/plans/data/trip_services.dart';
import 'package:travelmate/features/plans/domain/travel_plan.dart';
import 'package:travelmate/features/profile/data/profile_repository.dart';
import 'package:travelmate/features/profile/domain/user_profile.dart';
import 'package:travelmate/features/saved/data/travel_repository.dart';

import 'home_places_test.dart' show RecordingLinks;
import 'backend_ui_test.dart' show CompletedGuide, TestUser;

class TestLocation extends DeviceLocation {
  TestLocation({this.denied = false});
  final bool denied;
  int calls = 0;
  @override
  Future<TripStop> current() async {
    calls++;
    if (denied) {
      throw const FormatException(
        'Location access is unavailable. Choose a starting point instead.',
      );
    }
    return const TripStop(
      id: 'gps',
      name: 'My location',
      latitude: 6.9271,
      longitude: 79.8612,
    );
  }
}

class MapServices extends TripServices {
  MapServices()
    : super(
        MockClient((_) => throw StateError('Unexpected HTTP')),
        null,
        () async => null,
      );
  Completer<DrivingEstimate>? pending;
  TravelPlan? requested;
  @override
  Future<DrivingEstimate> estimate(TravelPlan plan) async {
    requested = plan;
    return pending == null
        ? DrivingEstimate(
            plan.routeKey,
            [const DrivingLeg(3660, 75000)],
            geometry: [
              RoutePoint(
                plan.stops.first.latitude!,
                plan.stops.first.longitude!,
              ),
              RoutePoint(plan.stops.last.latitude!, plan.stops.last.longitude!),
            ],
          )
        : pending!.future;
  }

  @override
  Future<List<LocationResult>> findLocations(String query) async => [
    const LocationResult('Kandy Lake', 'Kandy, Sri Lanka', 7.29, 80.64),
  ];
}

class PendingSearch extends MapServices {
  final result = Completer<List<LocationResult>>();
  @override
  Future<List<LocationResult>> findLocations(String query) => result.future;
}

class SuggestionServices extends MapServices {
  final queries = <String>[];
  final waiting = <Completer<List<LocationResult>>>[];
  @override
  Future<List<LocationResult>> findLocations(String query) {
    queries.add(query);
    final pending = Completer<List<LocationResult>>();
    waiting.add(pending);
    return pending.future;
  }
}

Future<void> openDestinationActions(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Destination actions'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Add a place is absent and its old link returns to Profile', (
    tester,
  ) async {
    appRouter.go('/map');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backendReadyProvider.overrideWithValue(true),
          mobileProfileCompleteProvider.overrideWithValue(
            const AsyncData(true),
          ),
          authStateProvider.overrideWith((ref) => Stream.value(TestUser())),
          profileProvider.overrideWith(
            (ref) => Stream.value(
              const UserProfile(name: 'Dinuka', email: 'test@example.com'),
            ),
          ),
          savedIdsProvider.overrideWith((ref) => Stream.value({})),
          visitedIdsProvider.overrideWith((ref) => Stream.value({})),
          searchablePlacesProvider.overrideWith((ref) async => samplePlaces),
          mapTilesEnabledProvider.overrideWithValue(false),
        ],
        child: TravelMateApp(guidePreferences: CompletedGuide()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Add'), findsNothing);
    expect(find.byType(MapScreen), findsOneWidget);
    expect(find.byTooltip('Settings'), findsNothing);
    await tester.tap(find.byTooltip('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Add a place'), findsNothing);
    appRouter.go('/add-place');
    await tester.pumpAndSettle();
    expect(appRouter.routeInformationProvider.value.uri.path, '/profile');
    await tester.tap(find.byTooltip('Map'));
    await tester.pumpAndSettle();
    expect(find.byType(MapScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  Future<void> mount(
    WidgetTester tester, {
    TestLocation? location,
    MapServices? services,
    RecordingLinks? links,
    double textScale = 1,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mapTilesEnabledProvider.overrideWithValue(false),
          plansProvider.overrideWith((ref) => Stream.value([])),
          searchablePlacesProvider.overrideWith((ref) async => samplePlaces),
          deviceLocationProvider.overrideWithValue(location ?? TestLocation()),
          tripServicesProvider.overrideWithValue(services ?? MapServices()),
          externalLinksProvider.overrideWithValue(links ?? RecordingLinks()),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const Scaffold(body: MapScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'a single map tap drops a pin and passes its coordinates to plans',
    (tester) async {
      await mount(tester);
      expect(
        tester.widget<MarkerLayer>(find.byType(MarkerLayer)).markers,
        isEmpty,
      );
      await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      final pin = tester
          .widget<MarkerLayer>(find.byType(MarkerLayer))
          .markers
          .single;
      expect(pin.point.latitude, closeTo(7.2, .001));
      expect(pin.point.longitude, closeTo(80.7, .001));
      expect(
        find.byWidgetPredicate((w) => w is Text && w.data == 'Dropped pin'),
        findsOneWidget,
      );
      await openDestinationActions(tester);
      expect(find.text('7.20000, 80.70000'), findsOneWidget);
      await tester.tap(find.text('Add to plan'));
      await tester.pumpAndSettle();
      final screen = tester.widget<AddMapStopScreen>(
        find.byType(AddMapStopScreen),
      );
      expect(screen.location.latitude, pin.point.latitude);
      expect(screen.location.longitude, pin.point.longitude);
      expect(find.text('New travel plan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('selecting a location keeps the map primary on a phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await mount(tester);

    final map = find.byKey(const ValueKey('map_canvas'));
    final initialHeight = tester.getSize(map).height;
    await tester.tapAt(tester.getCenter(map));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    final panel = find.byKey(const ValueKey('map_destination_panel'));
    final compactHeight = tester.getSize(map).height;
    expect(compactHeight, greaterThan(initialHeight * .90));
    expect(tester.getSize(panel).height, lessThan(72));
    expect(find.text('Add to plan'), findsNothing);
    expect(find.byTooltip('Choose travel plan').hitTestable(), findsOneWidget);
    final marker = tester
        .widget<MarkerLayer>(find.byType(MarkerLayer))
        .markers
        .single
        .point;

    await openDestinationActions(tester);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Add to plan').hitTestable(), findsOneWidget);
    expect(tester.getSize(map).height, closeTo(compactHeight, 1));

    await tester.tap(find.byTooltip('Close destination actions'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(tester.getSize(map).height, closeTo(compactHeight, 1));
    expect(
      tester.widget<MarkerLayer>(find.byType(MarkerLayer)).markers.single.point,
      marker,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'map actions remain scrollable on a short phone with large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await mount(tester, textScale: 2);
      final map = find.byKey(const ValueKey('map_canvas'));
      await tester.tapAt(tester.getCenter(map));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(tester.getSize(map).height, greaterThan(325));
      await openDestinationActions(tester);
      final route = find.text('Show route');
      await tester.ensureVisible(route);
      await tester.pumpAndSettle();
      expect(route.hitTestable(), findsOneWidget);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'tapping a catalogue destination opens its name and full details action',
    (tester) async {
      await mount(tester);
      final place = samplePlaces.first;
      tester
          .widget<FlutterMap>(find.byType(FlutterMap))
          .mapController!
          .move(LatLng(place.latitude!, place.longitude!), 15);
      await tester.pumpAndSettle();
      await tester.tapAt(tester.getCenter(find.byType(FlutterMap)));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate((w) => w is Text && w.data == place.name),
        findsOneWidget,
      );
      await openDestinationActions(tester);
      expect(find.text(place.location), findsOneWidget);
      expect(find.text('Place details'), findsOneWidget);
      expect(find.text('Add to plan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'editing capitalization during a lookup still produces suggestions',
    (tester) async {
      final services = SuggestionServices();
      await mount(tester, services: services);
      await tester.enterText(find.byKey(const Key('map_search')), 'kand');
      await tester.pump(const Duration(milliseconds: 650));
      await tester.enterText(find.byKey(const Key('map_search')), 'Kand');
      await tester.pump(const Duration(milliseconds: 650));
      services.waiting.first.complete([
        const LocationResult('Kandy', 'Sri Lanka', 7.29, 80.64),
      ]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1200));
      expect(services.queries, ['kand', 'Kand']);
      services.waiting.last.complete([
        const LocationResult('Kandy', 'Sri Lanka', 7.29, 80.64),
      ]);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile, 'Kandy'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'inline search filters places without a popup and clear restores the map',
    (tester) async {
      await mount(tester);
      expect(
        tester.widget<MarkerLayer>(find.byType(MarkerLayer)).markers,
        isEmpty,
      );
      await tester.enterText(find.byKey(const Key('map_search')), 'Sigiriya');
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Find a destination'), findsNothing);
      expect(find.byType(FlutterMap), findsOneWidget);
      await tester.tap(find.widgetWithText(ListTile, 'Sigiriya'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Destination actions'), findsOneWidget);
      expect(
        tester.widget<MarkerLayer>(find.byType(MarkerLayer)).markers,
        hasLength(1),
      );
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Destination actions'), findsNothing);
      expect(
        tester.widget<MarkerLayer>(find.byType(MarkerLayer)).markers,
        isEmpty,
      );
      expect(
        tester
            .widget<SearchBar>(find.byKey(const Key('map_search')))
            .controller!
            .text,
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'typing kand automatically shows matching locations without pressing Search',
    (tester) async {
      final services = SuggestionServices();
      await mount(tester, services: services);
      await tester.enterText(find.byKey(const Key('map_search')), 'ka');
      await tester.pump(const Duration(seconds: 1));
      expect(services.queries, isEmpty);
      await tester.enterText(find.byKey(const Key('map_search')), 'kan');
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(find.byKey(const Key('map_search')), 'kand');
      await tester.pump(const Duration(milliseconds: 649));
      expect(services.queries, isEmpty);
      expect(find.text('No matching TravelMate places'), findsNothing);
      await tester.pump(const Duration(milliseconds: 1));
      expect(services.queries, ['kand']);
      services.waiting.single.complete([
        const LocationResult('Kandy', 'Sri Lanka', 7.29, 80.64),
      ]);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile, 'Kandy'), findsOneWidget);
      await tester.tap(find.widgetWithText(ListTile, 'Kandy'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Destination actions'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'slow lookups queue only the latest text and never display an older result',
    (tester) async {
      final services = SuggestionServices();
      await mount(tester, services: services);
      await tester.enterText(find.byKey(const Key('map_search')), 'kand');
      await tester.pump(const Duration(milliseconds: 650));
      await tester.enterText(find.byKey(const Key('map_search')), 'Colom');
      await tester.pump(const Duration(milliseconds: 650));
      await tester.enterText(find.byKey(const Key('map_search')), 'Colombo');
      await tester.pump(const Duration(milliseconds: 650));
      expect(services.queries, ['kand']);
      services.waiting.first.complete([
        const LocationResult('Kandy', 'Sri Lanka', 7.29, 80.64),
      ]);
      await tester.pump();
      expect(find.widgetWithText(ListTile, 'Kandy'), findsNothing);
      await tester.pump(const Duration(milliseconds: 1199));
      expect(services.queries, ['kand']);
      await tester.pump(const Duration(milliseconds: 1));
      expect(services.queries, ['kand', 'Colombo']);
      services.waiting.last.complete([
        const LocationResult('Colombo', 'Sri Lanka', 6.9, 79.8),
      ]);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile, 'Colombo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('clearing typed text cancels the pending suggestion lookup', (
    tester,
  ) async {
    final services = SuggestionServices();
    await mount(tester, services: services);
    await tester.enterText(find.byKey(const Key('map_search')), 'kand');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pump(const Duration(seconds: 2));
    expect(services.queries, isEmpty);
    expect(find.byTooltip('Destination actions'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'late search results do not replace a newly selected destination',
    (tester) async {
      final services = PendingSearch();
      await mount(tester, services: services);
      await tester.enterText(find.byKey(const Key('map_search')), 'Kandy');
      await tester.tap(find.byTooltip('Search map'));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('map_search')), 'Sigiriya');
      await tester.pump();
      await tester.tap(find.widgetWithText(ListTile, 'Sigiriya'));
      await tester.pumpAndSettle();
      services.result.complete([
        const LocationResult('Kandy Lake', 'Kandy', 7.29, 80.64),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Kandy Lake'), findsNothing);
      expect(
        tester
            .widget<SearchBar>(find.byKey(const Key('map_search')))
            .controller!
            .text,
        'Sigiriya',
      );
      expect(find.byTooltip('Destination actions'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'map draws route, shows actual estimate, and hands selected coordinates to navigation',
    (tester) async {
      final gps = TestLocation();
      final services = MapServices();
      final links = RecordingLinks();
      await mount(tester, location: gps, services: services, links: links);
      expect(gps.calls, 0);
      await tester.enterText(find.byKey(const Key('map_search')), 'Ella');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.widgetWithText(ListTile, 'Ella'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Destination actions'), findsOneWidget);
      await tester.tap(find.byTooltip('My location'));
      await tester.pumpAndSettle();
      expect(gps.calls, 1);
      await openDestinationActions(tester);
      await tester.tap(find.text('Show route'));
      await tester.pumpAndSettle();
      expect(find.text('1 hr 1 min · 75.0 km'), findsOneWidget);
      expect(
        tester
            .widget<PolylineLayer>(find.byType(PolylineLayer))
            .polylines
            .single
            .points
            .length,
        2,
      );
      await openDestinationActions(tester);
      await tester.tap(find.text('Navigate'));
      await tester.pumpAndSettle();
      expect(links.opened.single.queryParameters['origin'], '6.9271,79.8612');
      expect(
        links.opened.single.queryParameters['destination'],
        '${samplePlaces.first.latitude},${samplePlaces.first.longitude}',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'permission denial preserves manual starting-point selection and map search',
    (tester) async {
      await mount(tester, location: TestLocation(denied: true));
      await tester.enterText(find.byKey(const Key('map_search')), 'Ella');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.widgetWithText(ListTile, 'Ella'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('My location'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Location access is unavailable'),
        findsOneWidget,
      );
      await openDestinationActions(tester);
      await tester.tap(find.text('Choose starting point'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Search places or addresses').last,
        'Kandy',
      );
      await tester.tap(find.byTooltip('Search map').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kandy Lake'));
      await tester.pumpAndSettle();
      await openDestinationActions(tester);
      expect(find.text('From: Kandy Lake'), findsOneWidget);
      await tester.tap(find.text('Show route'));
      await tester.pumpAndSettle();
      expect(find.byType(PolylineLayer), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a late route response cannot restore a cleared destination', (
    tester,
  ) async {
    final services = MapServices()..pending = Completer<DrivingEstimate>();
    await mount(tester, services: services);
    await tester.enterText(find.byKey(const Key('map_search')), 'Ella');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.widgetWithText(ListTile, 'Ella'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('My location'));
    await tester.pumpAndSettle();
    await openDestinationActions(tester);
    await tester.tap(find.text('Show route'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.byTooltip('Clear destination'));
    await tester.pump();
    services.pending!.complete(
      DrivingEstimate(
        services.requested!.routeKey,
        [const DrivingLeg(60, 1000)],
        geometry: [const RoutePoint(6.9, 79.8), const RoutePoint(6.86, 81.04)],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PolylineLayer), findsNothing);
    expect(find.text('Navigate'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
