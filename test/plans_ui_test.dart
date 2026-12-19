import 'package:travelmate/features/auth/presentation/authentication_gate.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;

import 'dart:convert';

import 'package:travelmate/app.dart';
import 'package:travelmate/core/router/app_router.dart';
import 'package:travelmate/core/services/backend_providers.dart';
import 'package:travelmate/core/services/external_links.dart';
import 'package:travelmate/features/places/data/places_repository.dart';
import 'package:travelmate/features/places/data/sample_places.dart';
import 'package:travelmate/features/plans/data/plans_repository.dart';
import 'package:travelmate/features/plans/data/trip_services.dart';
import 'package:travelmate/features/plans/domain/travel_plan.dart';
import 'package:travelmate/features/map_routes/presentation/map_screen.dart';
import 'package:travelmate/features/map_routes/data/plan_route_provider.dart';
import 'package:travelmate/features/packing/data/packing_repository.dart';
import 'package:travelmate/features/packing/data/packing_sharing.dart';
import 'package:travelmate/features/packing/domain/packing_list.dart';
import 'package:travelmate/features/profile/data/profile_repository.dart';
import 'package:travelmate/features/saved/data/travel_repository.dart';

import 'backend_ui_test.dart' show CompletedGuide, TestUser;
import 'home_places_test.dart' show RecordingLinks;

class MemoryPlans implements PlansRepository {
  final plans = <String, TravelPlan>{};
  final changes = StreamController<void>.broadcast();
  var sequence = 0;
  void save(TravelPlan plan) {
    plans[plan.id] = plan;
    changes.add(null);
  }

  @override
  String newStopId() => ('stop${sequence++}').padLeft(20, 's');
  @override
  Stream<List<TravelPlan>> watch(String uid) async* {
    yield TravelPlan.ordered(plans.values.toList());
    yield* changes.stream.map((_) => TravelPlan.ordered(plans.values.toList()));
  }

  @override
  Stream<TravelPlan?> watchOne(String uid, String id) async* {
    yield plans[id];
    yield* changes.stream.map((_) => plans[id]);
  }

  @override
  Future<String> create(
    String uid,
    String title,
    DateTime departure,
    String notes,
  ) async {
    final id = 'plan${sequence++}';
    save(TravelPlan(id: id, title: title, departure: departure, notes: notes));
    return id;
  }

  @override
  Future<void> updateDetails(
    String uid,
    String id,
    String title,
    DateTime departure,
    String notes,
  ) async {
    save(
      TravelPlan(
        id: id,
        title: title,
        departure: departure,
        notes: notes,
        stops: plans[id]!.stops,
        selected: plans[id]!.selected,
        listOrder: plans[id]!.listOrder,
      ),
    );
  }

  void _stops(String id, List<TripStop> stops) {
    final p = plans[id]!;
    save(
      TravelPlan(
        id: id,
        title: p.title,
        departure: p.departure,
        notes: p.notes,
        stops: stops,
        selected: p.selected,
        listOrder: p.listOrder,
      ),
    );
  }

  @override
  Future<void> saveStop(
    String uid,
    String id,
    TripStop stop, {
    bool isNew = false,
  }) async {
    _stops(
      id,
      isNew
          ? [...plans[id]!.stops, stop]
          : plans[id]!.stops.map((s) => s.id == stop.id ? stop : s).toList(),
    );
  }

  @override
  Future<void> removeStop(String uid, String id, String stopId) async {
    _stops(id, plans[id]!.stops.where((s) => s.id != stopId).toList());
  }

  @override
  Future<void> replaceStopLocation(
    String uid,
    String id,
    String stopId,
    TripStop location,
  ) async {
    final stops = plans[id]!.stops
        .map(
          (s) => s.id != stopId
              ? s
              : TripStop(
                  id: s.id,
                  name: location.name,
                  address: location.address,
                  latitude: location.latitude,
                  longitude: location.longitude,
                  placeId: location.placeId,
                  notes: s.notes,
                  stayMinutes: s.stayMinutes,
                  visited: s.visited,
                ),
        )
        .toList();
    _stops(id, stops);
  }

  @override
  Future<void> markVisited(
    String uid,
    String id,
    String stopId,
    bool value,
  ) async {
    _stops(
      id,
      plans[id]!.stops
          .map((s) => s.id == stopId ? s.withVisited(value) : s)
          .toList(),
    );
  }

  @override
  Future<void> moveStop(
    String uid,
    String id,
    String stopId,
    int direction,
  ) async {
    final stops = [...plans[id]!.stops];
    final index = stops.indexWhere((s) => s.id == stopId);
    final stop = stops.removeAt(index);
    stops.insert(index + direction, stop);
    _stops(id, stops);
  }

  @override
  Future<void> selectPlan(String uid, String id, bool selected) async {
    final p = plans[id]!;
    save(
      TravelPlan(
        id: p.id,
        title: p.title,
        departure: p.departure,
        notes: p.notes,
        stops: p.stops,
        selected: selected,
        listOrder: p.listOrder,
      ),
    );
  }

  @override
  Future<void> reorderPlans(String uid, List<String> ids) async {
    for (var i = 0; i < ids.length; i++) {
      final p = plans[ids[i]]!;
      save(
        TravelPlan(
          id: p.id,
          title: p.title,
          departure: p.departure,
          notes: p.notes,
          stops: p.stops,
          selected: p.selected,
          listOrder: i,
        ),
      );
    }
  }

  @override
  Future<void> delete(String uid, String id) async {
    plans.remove(id);
    changes.add(null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected operation');
}

class FakeTripServices extends TripServices {
  FakeTripServices()
    : super(
        MockClient((_) => throw StateError('No real network')),
        null,
        () async => null,
      );
  @override
  Future<DrivingEstimate> estimate(TravelPlan plan) async => DrivingEstimate(
    plan.routeKey,
    [for (var i = 1; i < plan.stops.length; i++) const DrivingLeg(3600, 50000)],
  );
  @override
  Future<List<LocationResult>> findLocations(String query) async => [
    const LocationResult('Colombo', 'Sri Lanka', 6.9271, 79.8612),
  ];
}

void main() {
  late MemoryPlans repository;
  late RecordingLinks links;
  late List<Map<String, dynamic>> sharingCalls;
  late PackingSharing sharing;
  late List<SharedPlanReference> shares;
  PackingList? linkedPacking;
  TravelPlan? sharedPlan;
  setUp(() {
    repository = MemoryPlans();
    links = RecordingLinks();
    sharingCalls = [];
    shares = [];
    linkedPacking = null;
    sharedPlan = null;
    sharing = PackingSharing(
      MockClient((request) async {
        sharingCalls.add({
          'path': request.url.path,
          ...jsonDecode(request.body) as Map<String, dynamic>,
        });
        return http.Response(jsonEncode({'shared': true}), 200);
      }),
      Uri.parse('https://sharing.test'),
      () async => 'test-token',
    );
    appRouter.go('/plans');
  });
  tearDown(() {
    unawaited(repository.changes.close());
  });
  Future<void> launch(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backendReadyProvider.overrideWithValue(true),
          phoneSharingEnabledProvider.overrideWithValue(true),
          verifiedMobileProvider.overrideWith(
            (ref) => Stream.value('+16505550199'),
          ),
          mobileProfileCompleteProvider.overrideWithValue(
            const AsyncData(true),
          ),
          authStateProvider.overrideWith((ref) => Stream.value(TestUser())),
          plansRepositoryProvider.overrideWithValue(repository),
          sharedPlansProvider.overrideWith((ref) => Stream.value(shares)),
          packingSharingProvider.overrideWithValue(sharing),
          packingListsProvider.overrideWith(
            (ref) => Stream.value([if (linkedPacking != null) linkedPacking!]),
          ),
          packingListProvider.overrideWith(
            (ref, id) =>
                Stream.value(linkedPacking?.id == id ? linkedPacking : null),
          ),
          packingItemsProvider.overrideWith((ref, id) => Stream.value([])),
          planMembersProvider.overrideWith(
            (ref, key) => Stream.value([
              {
                'uid': 'friend',
                'email': 'friend@example.com',
                'displayName': 'Friend',
              },
            ]),
          ),
          sharedPlanProvider.overrideWith(
            (ref, key) => Stream.value(sharedPlan),
          ),
          sharedPlanRouteProvider.overrideWith(
            (ref, key) async => DrivingEstimate(
              sharedPlan!.routeKey,
              [const DrivingLeg(3600, 50000)],
              geometry: const [RoutePoint(6.9, 79.8), RoutePoint(5.94, 80.45)],
            ),
          ),
          tripServicesProvider.overrideWithValue(FakeTripServices()),
          mapTilesEnabledProvider.overrideWithValue(false),
          searchablePlacesProvider.overrideWith((ref) async => samplePlaces),
          placesProvider.overrideWith((ref) => Stream.value(samplePlaces)),
          profileProvider.overrideWith((ref) => Stream.value(null)),
          savedIdsProvider.overrideWith((ref) => Stream.value({})),
          savedPlacesProvider.overrideWith((ref) async => []),
          visitedIdsProvider.overrideWith((ref) => Stream.value({})),
          externalLinksProvider.overrideWithValue(links),
        ],
        child: TravelMateApp(guidePreferences: CompletedGuide()),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    for (final plan in repository.plans.values) {
      final open = find.byKey(Key('plan_card_${plan.id}'));
      if (plan.title == text &&
          appRouter.routeInformationProvider.value.uri.path == '/plans') {
        if (open.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            open,
            150,
            scrollable: find.byType(Scrollable).first,
          );
        }
        await tester.ensureVisible(open);
        await tester.pumpAndSettle();
        await tester.tap(open);
        await tester.pumpAndSettle();
        return;
      }
    }
    if (find.text(text).evaluate().isEmpty &&
        find.byTooltip(text).evaluate().isNotEmpty) {
      await tester.ensureVisible(find.byTooltip(text).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(text).first);
      await tester.pumpAndSettle();
      return;
    }
    if (find.text(text).evaluate().isEmpty &&
        (find.byType(ListView).evaluate().isNotEmpty ||
            find.byType(ReorderableListView).evaluate().isNotEmpty)) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 2000));
      await tester.pumpAndSettle();
    }
    if (find.text(text).evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        find.text(text),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
    }
    final target = find.text(text).first;
    await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'main plan cards open on tap and support drag, swipe edit and delete',
    (tester) async {
      for (final id in ['a', 'b', 'c']) {
        repository.plans[id] = TravelPlan(
          id: id,
          title: 'Trip $id',
          departure: DateTime(2026, 12, 2),
          notes: 'Keep this note',
        );
      }
      await launch(tester);
      expect(find.text('Explore'), findsNothing);
      await tester.tap(find.text('Trip a'));
      await tester.pumpAndSettle();
      expect(appRouter.routeInformationProvider.value.uri.path, '/plans/a');
      expect(
        find.image(const AssetImage('assets/images/trip-tea-country-road.jpg')),
        findsOneWidget,
      );
      expect(
        find.image(const AssetImage('assets/images/ella.jpg')),
        findsNothing,
      );
      expect(repository.plans['a']!.selected, isFalse);
      await tap(tester, 'All travel plans');
      final a = find.byKey(const Key('plan_card_a'));
      final c = find.byKey(const Key('plan_card_c'));
      final drop = tester.getBottomLeft(c) + const Offset(60, 40);
      final gesture = await tester.startGesture(
        tester.getTopLeft(a) + const Offset(60, 20),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await gesture.moveTo(drop);
      await tester.pump(const Duration(milliseconds: 500));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(
        TravelPlan.ordered(repository.plans.values.toList()).map((p) => p.id),
        ['b', 'c', 'a'],
      );
      await tester.drag(
        find.byKey(const Key('plan_swipe_b')),
        const Offset(600, 0),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('plan_title')),
        'Renamed trip',
      );
      expect(find.byKey(const Key('plan_notes')), findsNothing);
      await tap(tester, 'Save plan');
      expect(repository.plans['b']!.title, 'Renamed trip');
      expect(repository.plans['b']!.notes, 'Keep this note');
      await tester.tap(find.text('Renamed trip'));
      await tester.pumpAndSettle();
      expect(appRouter.routeInformationProvider.value.uri.path, '/plans/b');
      await tap(tester, 'All travel plans');
      expect(
        tester.getTopLeft(find.text('Renamed trip')).dy,
        lessThan(tester.getTopLeft(find.text('Trip c')).dy),
      );
      final remove = find.byKey(const Key('plan_swipe_c'));
      await tester.drag(remove, const Offset(-600, 0));
      await tester.pumpAndSettle();
      await tap(tester, 'Cancel');
      expect(repository.plans.containsKey('c'), isTrue);
      await tester.drag(remove, const Offset(-600, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(repository.plans.containsKey('c'), isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'plan Friends section adds verified mobile numbers and removes direct access',
    (tester) async {
      repository.plans['one'] = TravelPlan(
        id: 'one',
        title: 'Friends journey',
        departure: DateTime.now(),
      );
      await launch(tester);
      await tap(tester, 'Friends journey');
      expect(find.byTooltip('Edit plan'), findsNothing);
      expect(find.byTooltip('Delete plan'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Add Friends'), findsOneWidget);
      await tap(tester, 'Add Friends');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Friends’ mobile numbers'),
        '0771234567',
      );
      await tap(tester, 'Add Friends');
      expect(sharingCalls.single, {
        'path': '/v1/plan-sharing/share',
        'planId': 'one',
        'phoneNumber': '+94771234567',
      });
      expect(find.text('Added 1 friend.'), findsOneWidget);
      await tester.ensureVisible(find.byTooltip('Remove friend'));
      await tester.tap(find.byTooltip('Remove friend'));
      await tester.pumpAndSettle();
      await tap(tester, 'Remove');
      expect(sharingCalls.last['path'], '/v1/plan-sharing/remove');
      expect(sharingCalls.last['ownerUid'], 'test-user');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a plan and its packing list open each other', (tester) async {
    repository.plans['trip'] = TravelPlan(
      id: 'trip',
      title: 'Weekend trip',
      departure: DateTime.now(),
    );
    linkedPacking = const PackingList(
      id: 'trip',
      planId: 'trip',
      title: 'Weekend trip',
      participants: 1,
    );
    await launch(tester);
    await tap(tester, 'Weekend trip');
    await tap(tester, 'View packing list');
    expect(find.text('Add item'), findsOneWidget);
    expect(find.text('Weekend trip'), findsOneWidget);
    await tap(tester, 'View travel plan');
    expect(find.text('View route map'), findsOneWidget);
  });

  testWidgets(
    'Plans discovers a directly shared plan with view-only route and leave action',
    (tester) async {
      shares = const [
        SharedPlanReference('other-owner', 'shared', 'Travel friend'),
      ];
      sharedPlan = TravelPlan(
        id: 'shared',
        title: 'Shared beach trip',
        notes: 'Meet early',
        departure: DateTime(2026, 12, 12, 8),
        stops: const [
          TripStop(id: 'a', name: 'Colombo', latitude: 6.9, longitude: 79.8),
          TripStop(id: 'b', name: 'Beach', latitude: 5.94, longitude: 80.45),
        ],
      );
      await launch(tester);
      expect(find.text('Shared with you'), findsOneWidget);
      await tap(tester, 'Shared beach trip');
      expect(find.text('Shared travel plan · View only'), findsOneWidget);
      expect(find.text('Edit travel plan'), findsNothing);
      expect(find.text('Meet early'), findsOneWidget);
      await tap(tester, 'Leave plan');
      await tap(tester, 'Leave');
      expect(sharingCalls.last, {
        'path': '/v1/plan-sharing/remove',
        'ownerUid': 'other-owner',
        'planId': 'shared',
        'friendUid': 'test-user',
      });
      expect(appRouter.routeInformationProvider.value.uri.path, '/plans');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Plans replaces Search and multiple named plans persist through tab navigation',
    (tester) async {
      await launch(tester);
      expect(find.byType(AppBar), findsNothing);
      expect(find.byTooltip('Settings'), findsNothing);
      expect(find.byTooltip('Open app guide'), findsNothing);
      expect(find.text('Search'), findsNothing);
      expect(find.textContaining('No travel plans yet'), findsOneWidget);
      for (final name in ['Hill country weekend', 'Beach day']) {
        await tap(tester, 'New travel plan');
        await tester.enterText(find.byKey(const Key('plan_title')), name);
        expect(find.byKey(const Key('plan_notes')), findsNothing);
        await tap(tester, 'Save plan');
        expect(find.text(name), findsOneWidget);
        await tap(tester, 'All travel plans');
      }
      expect(repository.plans.length, 2);
      await tap(tester, 'Home');
      await tap(tester, 'Plans');
      expect(find.text('Hill country weekend'), findsOneWidget);
      expect(find.text('Beach day'), findsOneWidget);
    },
  );
  testWidgets(
    'Plans search matches names, stop locations and notes, and clears the filter',
    (tester) async {
      repository.plans['coast'] = TravelPlan(
        id: 'coast',
        title: 'Coastal weekend',
        departure: DateTime.now(),
        notes: 'Bring snorkels',
        stops: [
          const TripStop(
            id: 'stop',
            name: 'Mirissa Beach',
            address: 'Matara',
            notes: 'Parking near the beach',
          ),
        ],
      );
      repository.plans['hills'] = TravelPlan(
        id: 'hills',
        title: 'Hill country',
        departure: DateTime.now(),
        stops: [const TripStop(id: 'ella', name: 'Ella', address: 'Badulla')],
      );
      await launch(tester);
      final search = find.byKey(const Key('plan_search'));
      for (final query in [
        ' coastal MIRISSA ',
        'matara',
        'snorkels',
        'parking',
      ]) {
        await tester.enterText(search, query);
        await tester.pumpAndSettle();
        expect(find.text('Coastal weekend'), findsOneWidget);
        expect(find.text('Hill country'), findsNothing);
      }
      await tester.enterText(search, 'unknown destination');
      await tester.pumpAndSettle();
      expect(find.text('No matching travel plans.'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear plan search'));
      await tester.pumpAndSettle();
      expect(find.text('Coastal weekend'), findsOneWidget);
      expect(find.text('Hill country'), findsOneWidget);
      await tester.enterText(search, 'badulla');
      await tester.pumpAndSettle();
      await tap(tester, 'Hill country');
      expect(appRouter.routeInformationProvider.value.uri.path, '/plans/hills');
      expect(repository.plans.length, 2);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'plan details omit the driving panel while stops can be marked, reordered, edited, navigated to, and removed',
    (tester) async {
      final first = TripStop(
        id: 'a'.padLeft(20, 'a'),
        name: 'Ella',
        address: '6.86000, 81.04000',
        latitude: 6.86,
        longitude: 81.04,
        stayMinutes: 0,
      );
      final last = TripStop(
        id: 'b'.padLeft(20, 'b'),
        name: 'Mirissa',
        latitude: 5.94,
        longitude: 80.45,
        stayMinutes: 75,
        notes: 'Boat booking reference',
      );
      repository.plans['one'] = TravelPlan(
        id: 'one',
        title: 'Weekend trip',
        departure: DateTime(2026, 11, 21, 8),
        stops: [first, last],
      );
      await launch(tester);
      await tap(tester, 'Weekend trip');
      expect(find.text('Calculate driving times'), findsNothing);
      expect(find.textContaining('Route coordinates are sent'), findsNothing);
      expect(find.textContaining('Driving:'), findsNothing);
      expect(find.textContaining('Planned finish:'), findsNothing);
      expect(find.text('View route map'), findsOneWidget);
      expect(find.text('6.86000, 81.04000'), findsNothing);
      expect(find.textContaining('Visit time:'), findsNothing);
      expect(find.byType(CheckboxListTile), findsNothing);
      final ella = find.text('Ella');
      final ellaCard = find.byKey(Key('stop_card_${first.id}'));
      final mirissa = find.text('Mirissa');
      final mirissaStopCard = find.byKey(Key('stop_card_${last.id}'));
      final selectedColor = Theme.of(tester.element(ella))
          .colorScheme
          .primaryContainer;
      await Scrollable.ensureVisible(tester.element(ella), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(ella);
      await tester.pumpAndSettle();
      expect(repository.plans['one']!.visitedCount, 1);
      expect(tester.widget<Card>(ellaCard).color, selectedColor);
      await Scrollable.ensureVisible(tester.element(mirissa), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(mirissa);
      await tester.pumpAndSettle();
      expect(repository.plans['one']!.visitedCount, 2);
      expect(tester.widget<Card>(ellaCard).color, selectedColor);
      expect(tester.widget<Card>(mirissaStopCard).color, selectedColor);
      await tester.tap(mirissa);
      await tester.pumpAndSettle();
      expect(repository.plans['one']!.visitedCount, 1);
      expect(tester.widget<Card>(mirissaStopCard).color, isNot(selectedColor));
      expect(find.byTooltip('Move Ella down'), findsNothing);
      expect(
        find.descendant(of: ellaCard, matching: find.text('Starting point')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: mirissaStopCard, matching: find.text('End point')),
        findsOneWidget,
      );
      await Scrollable.ensureVisible(tester.element(ella), alignment: 0.5);
      await tester.pumpAndSettle();
      final dropPosition =
          tester.getBottomLeft(mirissaStopCard) + const Offset(60, 40);
      final drag = await tester.startGesture(
        tester.getTopLeft(ellaCard) + const Offset(60, 20),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await drag.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 100));
      await drag.moveTo(dropPosition);
      await tester.pump(const Duration(milliseconds: 500));
      await drag.up();
      await tester.pumpAndSettle();
      expect(repository.plans['one']!.stops.first.name, 'Mirissa');
      expect(repository.plans['one']!.visitedCount, 1);
      expect(tester.widget<Card>(ellaCard).color, selectedColor);
      expect(
        find.descendant(
          of: mirissaStopCard,
          matching: find.text('Starting point'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: ellaCard, matching: find.text('End point')),
        findsOneWidget,
      );
      await tester.drag(
        find.byType(ReorderableListView).first,
        const Offset(0, 1400),
      );
      await tester.pumpAndSettle();
      expect(find.text('Driving estimate out of date.'), findsNothing);
      expect(find.byTooltip('Edit stop'), findsNothing);
      expect(find.byTooltip('Delete Mirissa'), findsNothing);
      final editMirissa = find.byKey(Key('stop_swipe_${last.id}'));
      await Scrollable.ensureVisible(
        tester.element(editMirissa),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      await tester.drag(editMirissa, const Offset(600, 0));
      await tester.pumpAndSettle();
      expect(find.byType(MapScreen), findsOneWidget);
      expect(find.byKey(const Key('stop_name')), findsNothing);
      expect(
        appRouter
            .routeInformationProvider
            .value
            .uri
            .queryParameters['editStop'],
        'true',
      );
      expect(find.byTooltip('Destination actions'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('map_search')), 'Colombo');
      await tester.tap(find.byTooltip('Search map'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Colombo'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Destination actions'));
      await tester.pumpAndSettle();
      await tap(tester, 'Save location');
      final changed = repository.plans['one']!;
      expect(changed.stops.length, 2);
      expect(changed.stops.first.name, 'Colombo');
      expect(changed.stops.first.id, last.id);
      expect(changed.stops.first.stayMinutes, 75);
      expect(changed.stops.first.notes, 'Boat booking reference');
      expect(changed.stops.first.visited, isFalse);
      expect(changed.stops.last.id, first.id);
      expect(changed.stops.last.visited, isTrue);
      final navigate = find.byKey(Key('stop_explore_${last.id}'));
      await Scrollable.ensureVisible(tester.element(navigate), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(navigate);
      await tester.pumpAndSettle();
      expect(find.byType(MapScreen), findsOneWidget);
      expect(
        appRouter.routeInformationProvider.value.uri.queryParameters['stop'],
        last.id,
      );
      await tester.tap(find.byTooltip('Destination actions'));
      await tester.pumpAndSettle();
      expect(find.text('Save location'), findsNothing);
      await tester.tap(find.byTooltip('Close destination actions'));
      await tester.pumpAndSettle();
      expect(links.opened, isEmpty);
      expect(
        tester
            .widget<SearchBar>(find.byKey(const Key('map_search')))
            .controller!
            .text,
        'Colombo',
      );
      await tester.tap(find.byTooltip('Back to plan'));
      await tester.pumpAndSettle();
      final remove = find.byKey(Key('stop_swipe_${last.id}'));
      await Scrollable.ensureVisible(tester.element(remove), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.drag(remove, const Offset(-600, 0));
      await tester.pumpAndSettle();
      await tap(tester, 'Cancel');
      expect(repository.plans['one']!.stops.length, 2);
      expect(find.text('Colombo'), findsOneWidget);
      await tester.drag(remove, const Offset(-600, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(repository.plans['one']!.stops.length, 1);
      await tap(tester, 'All travel plans');
      final deletePlan = find.byKey(const Key('plan_swipe_one'));
      await tester.drag(deletePlan, const Offset(-600, 0));
      await tester.pumpAndSettle();
      await tap(tester, 'Cancel');
      expect(repository.plans.length, 1);
      await tester.drag(deletePlan, const Offset(-600, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(repository.plans, isEmpty);
    },
  );
  testWidgets(
    'Add stop opens Map and the selected location is added to the originating plan',
    (tester) async {
      repository.plans['one'] = TravelPlan(
        id: 'one',
        title: 'My trip',
        departure: DateTime.now(),
      );
      await launch(tester);
      await tap(tester, 'My trip');
      await tap(tester, 'Add stop');
      expect(find.byType(MapScreen), findsOneWidget);
      expect(appRouter.routeInformationProvider.value.uri.path, '/map');
      expect(
        appRouter.routeInformationProvider.value.uri.queryParameters['addTo'],
        'one',
      );
      expect(find.text('Add trip stop'), findsNothing);
      await tester.enterText(find.byKey(const Key('map_search')), 'Colombo');
      await tester.tap(find.byTooltip('Search map'));
      await tester.pumpAndSettle();
      final result = find.widgetWithText(ListTile, 'Colombo');
      await tester.ensureVisible(result);
      await tester.pumpAndSettle();
      await tester.tap(result);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Destination actions'));
      await tester.pumpAndSettle();
      await tap(tester, 'Add to plan');
      expect(find.text('Selected: My trip'), findsOneWidget);
      expect(find.byKey(const Key('map-stop-stay')), findsNothing);
      await tester.enterText(
        find.byKey(const Key('map-stop-notes')),
        'Meet at the station',
      );
      await tap(tester, 'Add as starting point');
      final stop = repository.plans['one']!.stops.single;
      expect(stop.name, 'Colombo');
      expect(stop.latitude, 6.9271);
      expect(stop.notes, 'Meet at the station');
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'planning forms and trip cards fit a small screen with large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      repository.plans['one'] = TravelPlan(
        id: 'one',
        title: 'Weekend adventure',
        departure: DateTime.now(),
        stops: [
          const TripStop(
            id: 'a',
            name: 'A starting location with a long name',
            address: 'Colombo, Sri Lanka',
            latitude: 6.9,
            longitude: 79.8,
          ),
        ],
      );
      await launch(tester);
      expect(tester.takeException(), isNull);
      await tap(tester, 'Weekend adventure');
      expect(tester.takeException(), isNull);
      final actions = find.byKey(const Key('stop_explore_a'));
      await tester.scrollUntilVisible(
        actions,
        150,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      expect(tester.widget<OutlinedButton>(actions).child, isA<Text>());
      expect(
        find.descendant(of: actions, matching: find.text('Explore')),
        findsOneWidget,
      );
      final card = find.byKey(const Key('stop_card_a'));
      expect(
        tester.getCenter(actions).dx,
        greaterThan(tester.getCenter(card).dx),
      );
      expect(
        (tester.getCenter(actions).dy - tester.getCenter(card).dy).abs(),
        lessThan(1),
      );
      expect(tester.takeException(), isNull);
      await tap(tester, 'Add stop');
      expect(tester.takeException(), isNull);
      expect(find.byType(MapScreen), findsOneWidget);
      expect(find.text('Add trip stop'), findsNothing);
      expect(find.byKey(const Key('map_search')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
