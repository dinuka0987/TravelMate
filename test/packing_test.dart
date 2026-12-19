import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:travelmate/features/map_routes/presentation/google_travel_map.dart';
import 'package:travelmate/features/map_routes/presentation/map_screen.dart';
import 'package:travelmate/features/map_routes/presentation/plan_route_screen.dart';
import 'package:travelmate/features/map_routes/data/plan_route_provider.dart';
import 'package:travelmate/features/plans/domain/travel_plan.dart';
import 'package:travelmate/core/router/main_shell.dart';
import 'package:travelmate/core/services/backend_providers.dart';
import 'package:travelmate/features/packing/data/packing_repository.dart';
import 'package:travelmate/features/packing/data/packing_sharing.dart';
import 'package:travelmate/features/packing/domain/packing_list.dart';
import 'package:travelmate/features/packing/presentation/packing_screen.dart';
import 'package:travelmate/features/plans/data/plans_repository.dart';

import 'backend_ui_test.dart' show TestUser;

class MemoryPacking implements PackingRepository {
  final listsById = <String, PackingList>{};
  final items = <String, Map<String, PackingItem>>{};
  final changes = StreamController<void>.broadcast();
  int sequence = 0;
  bool failNext = false;
  String? lastWriteOwner;
  void emit() => changes.add(null);
  @override
  String newListId(String uid) => 'list${sequence++}';
  @override
  String newItemId(String uid, String id) => 'item${sequence++}';
  @override
  Stream<List<PackingList>> watchLists(String uid) async* {
    yield PackingList.ordered(listsById.values.toList());
    yield* changes.stream.map(
      (_) => PackingList.ordered(listsById.values.toList()),
    );
  }

  @override
  Stream<PackingList?> watchList(String uid, String id) async* {
    yield listsById[id];
    yield* changes.stream.map((_) => listsById[id]);
  }

  @override
  Stream<List<PackingItem>> watchItems(String uid, String id) async* {
    yield items[id]?.values.toList() ?? [];
    yield* changes.stream.map((_) => items[id]?.values.toList() ?? []);
  }

  @override
  Future<void> saveList(
    String uid,
    PackingList list, {
    bool isNew = false,
  }) async {
    PackingList.validate(list.title, list.participants, list.planId);
    final members = listsById[list.id]?.memberUids ?? list.memberUids;
    listsById[list.id] = PackingList(
      id: list.id,
      title: list.title,
      participants: members.length + 1,
      planId: list.planId,
      memberUids: members,
      itemOrder: listsById[list.id]?.itemOrder ?? list.itemOrder,
      listOrder: listsById[list.id]?.listOrder ?? list.listOrder,
    );
    emit();
  }

  @override
  Future<void> saveItem(
    String uid,
    String listId,
    PackingItem item, {
    bool isNew = false,
  }) async {
    lastWriteOwner = uid;
    item.validate();
    if (failNext) {
      failNext = false;
      throw const FormatException('Connection failed. Please retry.');
    }
    (items[listId] ??= {})[item.id] = item;
    emit();
  }

  @override
  Future<void> markPacked(
    String uid,
    String listId,
    String itemId,
    int participants,
    bool value,
  ) async {
    final i = items[listId]![itemId]!;
    items[listId]![itemId] = PackingItem(
      id: i.id,
      name: i.name,
      category: i.category,
      quantity: i.quantity,
      mode: i.mode,
      unit: i.unit,
      notes: i.notes,
      packedFor: value ? participants : 0,
    );
    emit();
  }

  @override
  Future<void> reorderItems(
    String uid,
    String listId,
    List<String> itemIds,
  ) async {
    lastWriteOwner = uid;
    final list = listsById[listId]!;
    listsById[listId] = PackingList(
      id: list.id,
      title: list.title,
      participants: list.participants,
      planId: list.planId,
      memberUids: list.memberUids,
      itemOrder: itemIds,
      listOrder: list.listOrder,
    );
    emit();
  }

  @override
  Future<void> deleteItem(String uid, String listId, String itemId) async {
    items[listId]?.remove(itemId);
    emit();
  }

  @override
  Future<void> reorderLists(String uid, List<PackingList> ordered) async {
    for (var i = 0; i < ordered.length; i++) {
      final l = listsById[ordered[i].id]!;
      listsById[l.id] = PackingList(
        id: l.id,
        title: l.title,
        participants: l.participants,
        planId: l.planId,
        memberUids: l.memberUids,
        itemOrder: l.itemOrder,
        listOrder: i,
      );
    }
    emit();
  }

  @override
  Future<void> deleteList(String uid, String id) async {
    items.remove(id);
    listsById.remove(id);
    emit();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected packing operation');
}

void main() {
  test(
    'group, per-person and capacity quantities follow participant changes',
    () {
      const tent = PackingItem(
        id: 'a',
        name: 'Tent',
        category: 'Camping',
        quantity: 4,
        mode: QuantityMode.capacity,
        packedFor: 5,
      );
      const food = PackingItem(
        id: 'b',
        name: 'Rice',
        category: 'Food',
        quantity: .5,
        mode: QuantityMode.perPerson,
        unit: 'kg',
      );
      const shared = PackingItem(
        id: 'c',
        name: 'First aid',
        category: 'Health',
        quantity: 1,
        mode: QuantityMode.shared,
        packedFor: 5,
      );
      expect(tent.total(5), 2);
      expect(tent.total(9), 3);
      expect(food.totalLabel(5), '2.5 kg');
      expect(tent.isPacked(5), isTrue);
      expect(tent.isPacked(6), isFalse);
      expect(shared.isPacked(6), isTrue);
      expect(tent.toMap()['quantity'], isA<int>());
      final legacy = {
        'title': 'Legacy trip',
        'participants': 99,
        'planId': '',
        'deleting': false,
      };
      expect(PackingList.fromMap('old', legacy).participants, 1);
      expect(
        PackingList.fromMap('old', {
          ...legacy,
          'memberUids': ['friend'],
        }).participants,
        2,
      );
      expect(() => PackingList.validate('Trip', 0, ''), throwsFormatException);
      expect(
        () => const PackingItem(
          id: 'x',
          name: 'Vehicle',
          category: 'Transport',
          quantity: 2.5,
          mode: QuantityMode.capacity,
        ).validate(),
        throwsFormatException,
      );
    },
  );

  late MemoryPacking repository;
  late GoRouter router;
  late List<Map<String, dynamic>> sharingCalls;
  late PackingSharing sharing;
  bool failSharing = false;
  final sharedPlan = TravelPlan(
    id: 'plan',
    title: 'Shared coast trip',
    notes: 'Bring water',
    departure: DateTime(2026, 12, 12, 8),
    stops: const [
      TripStop(id: 'a', name: 'Colombo start', latitude: 6.9, longitude: 79.8),
      TripStop(
        id: 'b',
        name: 'Beach destination',
        latitude: 5.95,
        longitude: 80.45,
      ),
    ],
  );
  setUp(() {
    repository = MemoryPacking();
    sharingCalls = [];
    failSharing = false;
    sharing = PackingSharing(
      MockClient((request) async {
        sharingCalls.add({
          'operation': request.url.pathSegments.last,
          ...jsonDecode(request.body) as Map<String, dynamic>,
        });
        if (!failSharing) {
          final input = sharingCalls.last;
          final old = repository.listsById[input['listId']];
          if (old != null) {
            final members = {...old.memberUids};
            if (input['operation'] == 'share') {
              members.add(
                input['phoneNumber'] == '+94771234567' ? 'friend' : 'buddy',
              );
            } else if (input['operation'] == 'remove') {
              members.remove(input['friendUid']);
            }
            repository.listsById[old.id] = PackingList(
              id: old.id,
              title: input['title'] as String? ?? old.title,
              participants: members.length + 1,
              planId: input['planId'] as String? ?? old.planId,
              memberUids: members.toList(),
            );
            repository.emit();
          }
        }
        return http.Response(
          jsonEncode(
            failSharing
                ? {
                    'error': {
                      'message': 'No discoverable account matches this number.',
                    },
                  }
                : {'shared': true},
          ),
          failSharing ? 404 : 200,
        );
      }),
      Uri.parse('https://sharing.test'),
      () async => 'test-token',
    );
    router = GoRouter(
      initialLocation: '/packing',
      routes: [
        ShellRoute(
          builder: (c, s, child) => MainShell(child: child),
          routes: [
            GoRoute(path: '/packing', builder: (_, _) => const PackingScreen()),
            GoRoute(
              path: '/packing/:id',
              builder: (_, s) =>
                  PackingDetailsScreen(id: s.pathParameters['id']!),
            ),
            GoRoute(
              path: '/shared-packing/:owner/:id',
              builder: (_, s) => PackingDetailsScreen(
                id: s.pathParameters['id']!,
                ownerUid: s.pathParameters['owner']!,
              ),
            ),
            GoRoute(
              path: '/shared-plan/:owner/:list/:plan',
              builder: (_, s) => PlanRouteScreen(
                id: s.pathParameters['plan']!,
                ownerUid: s.pathParameters['owner']!,
                backPath: '/shared-packing/owner/trip',
              ),
            ),
          ],
        ),
      ],
    );
  });
  tearDown(() async {
    router.dispose();
    await repository.changes.close();
  });
  Future<void> launch(
    WidgetTester tester, {
    String actor = 'owner',
    List<SharedPackingReference> shared = const [],
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backendReadyProvider.overrideWithValue(true),
          phoneSharingEnabledProvider.overrideWithValue(true),
          verifiedMobileProvider.overrideWith(
            (ref) => Stream.value('+16505550199'),
          ),
          authStateProvider.overrideWith((ref) => Stream.value(TestUser())),
          currentUidProvider.overrideWithValue(actor),
          packingRepositoryProvider.overrideWithValue(repository),
          sharedPackingProvider.overrideWith((ref) => Stream.value(shared)),
          packingSharingProvider.overrideWithValue(sharing),
          packingMembersProvider.overrideWith(
            (ref, key) => Stream.value([
              {
                'uid': 'friend',
                'email': 'friend@example.com',
                'displayName': 'Registered Friend',
              },
            ]),
          ),
          sharedPackingListProvider.overrideWith(
            (ref, key) => repository.watchList(key.ownerUid, key.listId),
          ),
          sharedPackingItemsProvider.overrideWith(
            (ref, key) => repository.watchItems(key.ownerUid, key.listId),
          ),
          sharedPlanProvider.overrideWith(
            (ref, key) => Stream.value(sharedPlan),
          ),
          sharedPlanRouteProvider.overrideWith(
            (ref, key) async => DrivingEstimate(
              sharedPlan.routeKey,
              [const DrivingLeg(3600, 100000)],
              geometry: const [RoutePoint(6.9, 79.8), RoutePoint(5.95, 80.45)],
            ),
          ),
          googleMapsEnabledProvider.overrideWithValue(false),
          mapTilesEnabledProvider.overrideWithValue(false),
          plansProvider.overrideWith((ref) => Stream.value([])),
        ],
        child: MaterialApp.router(routerConfig: router),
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

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  Future<void> swipeItem(
    WidgetTester tester,
    String name, {
    bool right = false,
  }) async {
    final card = find.widgetWithText(Card, name);
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.drag(card, Offset(right ? 600 : -600, 0));
    await tester.pumpAndSettle();
  }

  testWidgets('Packing overview uses its own Knuckles camping photo', (
    tester,
  ) async {
    await launch(tester);
    expect(
      find.image(const AssetImage('assets/images/packing-knuckles-camp.jpg')),
      findsOneWidget,
    );
    expect(
      find.image(const AssetImage('assets/images/sigiriya-view.jpg')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'main packing lists open on tap, drag, swipe edit and confirm deletion',
    (tester) async {
      for (final id in ['a', 'b', 'c']) {
        repository.listsById[id] = PackingList(
          id: id,
          title: 'List $id',
          participants: 1,
          itemOrder: const ['tent'],
        );
      }
      await launch(tester);
      expect(find.text('Explore'), findsNothing);
      await tap(tester, find.text('List a'));
      expect(router.routeInformationProvider.value.uri.path, '/packing/a');
      expect(
        find.image(const AssetImage('assets/images/packing-horton-hikers.jpg')),
        findsOneWidget,
      );
      expect(
        find.image(const AssetImage('assets/images/sigiriya.jpg')),
        findsNothing,
      );
      await tap(tester, find.byTooltip('Back to Packing'));
      final a = find.byKey(const Key('packing_list_a'));
      final c = find.byKey(const Key('packing_list_c'));
      final drop = tester.getBottomLeft(c) + const Offset(60, 40);
      final drag = await tester.startGesture(
        tester.getTopLeft(a) + const Offset(60, 20),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await drag.moveTo(drop);
      await tester.pump(const Duration(milliseconds: 500));
      await drag.up();
      await tester.pumpAndSettle();
      expect(
        PackingList.ordered(repository.listsById.values.toList())
            .map((l) => l.id),
        ['b', 'c', 'a'],
      );
      await tester.drag(
        find.byKey(const Key('packing_list_swipe_b')),
        const Offset(600, 0),
      );
      await tester.pumpAndSettle();
      await tester.enterText(field('List name'), 'Renamed list');
      await tap(tester, find.text('Save list'));
      expect(repository.listsById['b']!.title, 'Renamed list');
      expect(repository.listsById['b']!.itemOrder, ['tent']);
      expect(repository.listsById['b']!.listOrder, 0);
      await tap(tester, find.text('Renamed list'));
      await tap(tester, find.byTooltip('Back to Packing'));
      expect(
        tester.getTopLeft(find.text('Renamed list')).dy,
        lessThan(tester.getTopLeft(find.text('List c')).dy),
      );
      final remove = find.byKey(const Key('packing_list_swipe_c'));
      await tester.drag(remove, const Offset(-600, 0));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Cancel'));
      expect(repository.listsById.containsKey('c'), isTrue);
      await tester.drag(remove, const Offset(-600, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(repository.listsById.containsKey('c'), isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'packing items highlight independently and keep drag order after reopening',
    (tester) async {
      repository.listsById['trip'] = const PackingList(
        id: 'trip',
        title: 'Trip',
        participants: 1,
      );
      repository.items['trip'] = {
        for (final name in ['Tent', 'Water', 'Torch'])
          name: PackingItem(
            id: name,
            name: name,
            category: name == 'Water' ? 'Food' : 'Camping',
            quantity: 1,
            mode: QuantityMode.shared,
          ),
      };
      await launch(tester);
      await tap(tester, find.text('Trip'));
      expect(find.byType(Checkbox), findsNothing);
      expect(find.text('Edit item'), findsNothing);
      expect(find.text('Delete item'), findsNothing);
      await tap(tester, find.text('Tent'));
      await tap(tester, find.text('Torch'));
      final selected = Theme.of(tester.element(find.text('Tent')))
          .colorScheme
          .primaryContainer;
      expect(
        tester.widget<Card>(find.byKey(const Key('packing_item_Tent'))).color,
        selected,
      );
      expect(
        tester.widget<Card>(find.byKey(const Key('packing_item_Torch'))).color,
        selected,
      );
      expect(find.text('2 of 3 packed'), findsOneWidget);
      final tent = find.byKey(const Key('packing_item_Tent'));
      final torch = find.byKey(const Key('packing_item_Torch'));
      final end = tester.getBottomLeft(torch) + const Offset(60, 40);
      final drag = await tester.startGesture(
        tester.getTopLeft(tent) + const Offset(60, 20),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await drag.moveTo(end);
      await tester.pump(const Duration(milliseconds: 500));
      await drag.up();
      await tester.pumpAndSettle();
      expect(repository.listsById['trip']!.itemOrder, [
        'Water',
        'Torch',
        'Tent',
      ]);
      expect(find.text('2 of 3 packed'), findsOneWidget);
      await tap(tester, find.byTooltip('Back to Packing'));
      await tap(tester, find.text('Trip'));
      expect(
        tester.getTopLeft(find.text('Water')).dy,
        lessThan(tester.getTopLeft(find.text('Torch')).dy),
      );
      expect(
        tester.getTopLeft(find.text('Torch')).dy,
        lessThan(tester.getTopLeft(find.text('Tent')).dy),
      );
      // Reordering a category keeps the positions of hidden items unchanged.
      await tap(tester, find.widgetWithText(ChoiceChip, 'Camping'));
      final first = find.byKey(const Key('packing_item_Torch'));
      final last = find.byKey(const Key('packing_item_Tent'));
      final drop = tester.getBottomLeft(last) + const Offset(60, 40);
      final filteredDrag = await tester.startGesture(
        tester.getTopLeft(first) + const Offset(60, 20),
      );
      await tester.pump(const Duration(milliseconds: 600));
      await filteredDrag.moveTo(drop);
      await tester.pump(const Duration(milliseconds: 500));
      await filteredDrag.up();
      await tester.pumpAndSettle();
      expect(repository.listsById['trip']!.itemOrder, [
        'Water',
        'Tent',
        'Torch',
      ]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Packing search filters names and shared friends, clears, and follows live list updates',
    (tester) async {
      repository.listsById['ella'] = const PackingList(
        id: 'ella',
        title: 'Ella camping',
        participants: 5,
      );
      repository.listsById['beach'] = const PackingList(
        id: 'beach',
        title: 'Beach weekend',
        participants: 3,
      );
      repository.listsById['shared'] = const PackingList(
        id: 'shared',
        title: 'Hill adventure',
        participants: 4,
      );
      await launch(
        tester,
        shared: const [SharedPackingReference('friend', 'shared', 'Jess')],
      );
      final search = find.byKey(const Key('packing_search'));
      await tester.enterText(search, 'eLLa');
      await tester.pumpAndSettle();
      expect(find.text('Ella camping'), findsOneWidget);
      expect(find.text('Beach weekend'), findsNothing);
      expect(find.text('Hill adventure'), findsNothing);
      repository.listsById['new'] = const PackingList(
        id: 'new',
        title: 'Ella getaway',
        participants: 2,
      );
      repository.emit();
      await tester.pumpAndSettle();
      expect(find.text('Ella getaway'), findsOneWidget);
      await tester.enterText(search, 'jEsS');
      await tester.pumpAndSettle();
      expect(find.text('Shared by Jess'), findsOneWidget);
      expect(find.text('Hill adventure'), findsOneWidget);
      expect(find.text('Ella camping'), findsNothing);
      expect(find.text('No matching packing lists.'), findsNothing);
      await tester.enterText(search, 'no-such-trip');
      await tester.pumpAndSettle();
      expect(find.text('No matching packing lists.'), findsOneWidget);
      expect(find.text('Shared with you'), findsNothing);
      await tap(tester, find.byTooltip('Clear packing search'));
      expect(tester.widget<TextField>(search).controller!.text, isEmpty);
      expect(find.text('Ella camping'), findsOneWidget);
      expect(find.text('Beach weekend'), findsOneWidget);
      expect(repository.listsById, hasLength(4));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('owner adds a friend by mobile number and can revoke access', (
    tester,
  ) async {
    repository.listsById['trip'] = const PackingList(
      id: 'trip',
      title: 'Friends trip',
      participants: 3,
      memberUids: ['friend'],
    );
    await launch(tester);
    await tap(tester, find.text('Friends trip'));
    await tap(tester, find.text('Add Friends'));
    await tester.enterText(field('Friends’ mobile numbers'), '0771234568');
    await tap(tester, find.text('Add Friends'));
    expect(sharingCalls.single['operation'], 'share');
    expect(sharingCalls.single['phoneNumber'], '+94771234568');
    expect(find.text('Registered Friend'), findsOneWidget);
    await tap(tester, find.byTooltip('Remove friend'));
    await tap(tester, find.text('Remove').last);
    expect(sharingCalls.last, {
      'operation': 'remove',
      'listId': 'trip',
      'ownerUid': 'owner',
      'friendUid': 'friend',
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'sharing rejects an unavailable account and keeps the number for retry',
    (tester) async {
      repository.listsById['trip'] = const PackingList(
        id: 'trip',
        title: 'Trip',
        participants: 1,
      );
      await launch(tester);
      await tap(tester, find.text('Trip'));
      await tap(tester, find.text('Add Friends'));
      await tester.enterText(field('Friends’ mobile numbers'), '0771234568');
      failSharing = true;
      await tap(tester, find.text('Add Friends'));
      expect(
        find.textContaining('No discoverable account matches this number.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextFormField>(field('Friends’ mobile numbers'))
            .controller!
            .text,
        '+94771234568',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a real shared-list member edits the owner list, views the linked route and can leave',
    (tester) async {
      repository.listsById['trip'] = const PackingList(
        id: 'trip',
        title: 'Shared trip',
        participants: 3,
        planId: 'plan',
        memberUids: ['friend'],
      );
      await launch(
        tester,
        actor: 'friend',
        shared: const [SharedPackingReference('owner', 'trip', 'Owner')],
      );
      expect(find.text('Shared with you'), findsOneWidget);
      await tap(tester, find.widgetWithText(ListTile, 'Shared by Owner'));
      expect(find.text('Add Friends'), findsNothing);
      expect(find.byTooltip('Delete packing list'), findsNothing);
      await tap(tester, find.text('Add item'));
      await tester.enterText(field('Item name'), 'Snacks');
      await tap(tester, find.text('Save item'));
      expect(repository.lastWriteOwner, 'owner');
      expect(repository.items['trip']!.values.single.name, 'Snacks');
      await tap(tester, find.text('View travel plan'));
      expect(find.text('Shared coast trip'), findsOneWidget);
      expect(find.text('Shared travel plan · View only'), findsOneWidget);
      expect(find.text('Bring water'), findsOneWidget);
      expect(find.text('Edit travel plan'), findsNothing);
      router.go('/shared-packing/owner/trip');
      await tester.pumpAndSettle();
      await tap(tester, find.text('Leave list'));
      await tap(tester, find.text('Leave').last);
      expect(sharingCalls.last, {
        'operation': 'remove',
        'listId': 'trip',
        'ownerUid': 'owner',
        'friendUid': 'friend',
      });
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Packing replaces Saved and lists and items support participant counts and CRUD',
    (tester) async {
      await launch(tester);
      expect(find.byTooltip('Packing'), findsOneWidget);
      expect(find.byTooltip('Saved'), findsNothing);
      expect(find.text('New list'), findsNothing);
      repository.listsById['weekend'] = const PackingList(
        id: 'weekend',
        title: 'Camping weekend',
        participants: 1,
      );
      repository.emit();
      await tester.pumpAndSettle();
      await tap(tester, find.text('Camping weekend'));
      await tap(tester, find.text('Add item'));
      await tester.enterText(field('Item name'), 'Tents');
      await tap(tester, find.byType(DropdownButtonFormField<QuantityMode>));
      await tap(tester, find.text('People per item').last);
      await tester.enterText(field('People per item'), '2');
      expect(field('Unit (items, tents, kg, bottles…)'), findsNothing);
      expect(field('Notes'), findsNothing);
      await tap(tester, find.text('Save item'));
      expect(find.text('1 items'), findsOneWidget);
      expect(find.byType(Checkbox), findsNothing);
      await tap(tester, find.text('Tents'));
      expect(find.text('1 of 1 packed'), findsOneWidget);
      await tap(tester, find.text('Add Friends'));
      await tester.enterText(field('Friends’ mobile numbers'), '0771234567');
      await tap(tester, find.text('Add Friends'));
      await tester.enterText(field('Friends’ mobile numbers'), '0771234569');
      await tap(tester, find.text('Add Friends'));
      await tap(tester, find.byTooltip('Back'));
      expect(find.text('3 participants'), findsOneWidget);
      expect(find.text('2 items'), findsOneWidget);
      expect(find.text('0 of 1 packed'), findsOneWidget);
      await tap(tester, find.text('Add Friends'));
      await tap(tester, find.byTooltip('Remove friend'));
      await tap(tester, find.text('Remove').last);
      await tap(tester, find.byTooltip('Back'));
      expect(find.text('2 participants'), findsOneWidget);
      expect(find.text('1 items'), findsOneWidget);
      expect(find.byTooltip('Edit packing list'), findsNothing);
      expect(find.byTooltip('Delete packing list'), findsNothing);
      await tap(tester, find.byTooltip('Back to Packing'));
      await swipeItem(tester, 'Camping weekend', right: true);
      expect(field('Participants'), findsNothing);
      await tap(tester, find.text('Save list'));
      await tap(tester, find.text('Camping weekend'));
      await swipeItem(tester, 'Tents', right: true);
      await tester.enterText(field('Item name'), 'Large tents');
      await tap(tester, find.text('Save item'));
      expect(find.text('Large tents'), findsOneWidget);
      await swipeItem(tester, 'Large tents');
      await tap(tester, find.text('Cancel'));
      expect(find.text('Large tents'), findsOneWidget);
      await swipeItem(tester, 'Large tents');
      await tap(tester, find.text('Delete').last);
      expect(find.text('0 of 0 packed'), findsOneWidget);
      await tap(tester, find.byTooltip('Back to Packing'));
      await tap(tester, find.text('Camping weekend'));
      expect(find.text('2 participants'), findsOneWidget);
      await tap(tester, find.byTooltip('Back to Packing'));
      await swipeItem(tester, 'Camping weekend');
      await tap(tester, find.text('Delete').last);
      expect(repository.listsById, isEmpty);
      expect(
        find.text('Create a travel plan to start a packing list.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('failed saves keep input and retry without duplicate items', (
    tester,
  ) async {
    repository.listsById['trip'] = const PackingList(
      id: 'trip',
      title: 'Trip',
      participants: 4,
    );
    await launch(tester);
    await tap(tester, find.text('Trip'));
    await tap(tester, find.text('Add item'));
    await tester.enterText(field('Item name'), 'Flashlights');
    repository.failNext = true;
    await tap(tester, find.text('Save item'));
    expect(find.text('Connection failed. Please retry.'), findsOneWidget);
    expect(repository.items, isEmpty);
    await tap(tester, find.text('Save item'));
    expect(repository.items['trip'], hasLength(1));
    expect(repository.items['trip']!.values.single.name, 'Flashlights');
    expect(tester.takeException(), isNull);
  });

  testWidgets('packing details fit a small screen with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    repository.listsById['trip'] = const PackingList(
      id: 'trip',
      title: 'A long camping list title',
      participants: 12,
    );
    repository.items['trip'] = {
      'tent': const PackingItem(
        id: 'tent',
        name: 'Large family tent with extra rain cover',
        category: 'Camping',
        quantity: 4,
        mode: QuantityMode.capacity,
      ),
    };
    await launch(tester);
    await tap(tester, find.text('A long camping list title'));
    expect(tester.takeException(), isNull);
  });
}
