import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:travelmate/core/services/backend_providers.dart';
import 'package:travelmate/features/packing/data/packing_sharing.dart';
import 'package:travelmate/features/packing/presentation/packing_friends_screen.dart';

void main() {
  testWidgets('a number on the profile is not enough to add friends', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          phoneSharingEnabledProvider.overrideWithValue(true),
          verifiedMobileProvider.overrideWith((ref) => Stream.value(null)),
          planMembersProvider.overrideWith((ref, key) => Stream.value([])),
        ],
        child: const MaterialApp(
          home: PackingFriendsScreen(
            ownerUid: 'owner',
            listId: 'trip',
            forPlan: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Verify my mobile'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Add Friends'),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets(
    'picked contacts show their saved names and share only normalized numbers',
    (tester) async {
      final contacts = <Map<String, dynamic>>[];
      const channel = MethodChannel('travelmate/contacts');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'pickPhoneContact');
        return {'name': 'Amy from school', 'number': '077 123 4567'};
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final client = MockClient((request) async {
        contacts.add(jsonDecode(request.body) as Map<String, dynamic>);
        return http.Response(_success, 200);
      });
      addTearDown(client.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            phoneSharingEnabledProvider.overrideWithValue(true),
            verifiedMobileProvider.overrideWith(
              (ref) => Stream.value('+16505550199'),
            ),
            packingSharingProvider.overrideWithValue(
              PackingSharing(
                client,
                Uri.parse('https://example.test'),
                () async => 'test-token',
              ),
            ),
            packingMembersProvider.overrideWith((ref, key) => Stream.value([])),
          ],
          child: const MaterialApp(
            home: PackingFriendsScreen(ownerUid: 'owner', listId: 'trip'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose from contacts'));
      await tester.pumpAndSettle();
      expect(find.text('Amy from school'), findsOneWidget);
      expect(find.text('+94771234567'), findsOneWidget);
      final field = find.byType(TextFormField);
      final add = find.widgetWithText(FilledButton, 'Add Friends');
      await tester.enterText(field, '077 123 4567, invalid');
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(contacts, isEmpty);
      await tester.enterText(
        field,
        '077 123 4567, +94 77 123 4567\n0044 7700 900123',
      );
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(contacts, [
        {'listId': 'trip', 'phoneNumber': '+94771234567'},
        {'listId': 'trip', 'phoneNumber': '+447700900123'},
      ]);
      expect(find.text('Added 2 friends.'), findsOneWidget);
      expect(find.text('Amy from school'), findsNothing);
    },
  );

  for (final forPlan in [false, true]) {
    testWidgets(
      '${forPlan ? 'plan' : 'packing'} adds multiple real-account results and retries only failed numbers',
      (tester) async {
        final members = <Map<String, dynamic>>[];
        final changes = StreamController<void>.broadcast();
        final calls = <Map<String, dynamic>>[];
        var missingRegistered = false;
        Stream<List<Map<String, dynamic>>> watch(String id) async* {
          yield id == 'trip' ? [...members] : [];
          yield* changes.stream.map(
            (_) => id == 'trip' ? [...members] : <Map<String, dynamic>>[],
          );
        }

        final client = MockClient((request) async {
          final data = jsonDecode(request.body) as Map<String, dynamic>;
          calls.add(data);
          expect(
            request.url.path,
            forPlan ? '/v1/plan-sharing/share' : '/v1/packing/share',
          );
          expect(data[forPlan ? 'planId' : 'listId'], 'trip');
          final number = data['phoneNumber'] as String;
          if (number == '+94771234568' && !missingRegistered) {
            return http.Response(
              jsonEncode({
                'error': {'message': 'Account not registered.'},
              }),
              400,
            );
          }
          final name = switch (number) {
            '+94771234567' => 'Amy Traveler',
            '+94771234569' => 'Ben Hiker',
            _ => 'New Friend',
          };
          members.add({'uid': number, 'displayName': name});
          changes.add(null);
          return http.Response(_success, 200);
        });
        final sharing = PackingSharing(
          client,
          Uri.parse('https://example.test'),
          () async => 'test-token',
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              phoneSharingEnabledProvider.overrideWithValue(true),
              verifiedMobileProvider.overrideWith(
                (ref) => Stream.value('+16505550199'),
              ),
              packingSharingProvider.overrideWithValue(sharing),
              packingMembersProvider.overrideWith(
                (ref, key) => watch(key.listId),
              ),
              planMembersProvider.overrideWith((ref, key) => watch(key.planId)),
            ],
            child: MaterialApp(
              home: PackingFriendsScreen(
                ownerUid: 'owner',
                listId: 'trip',
                forPlan: forPlan,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('No friends added yet.'), findsOneWidget);
        final field = find.byType(TextFormField);
        await tester.enterText(
          field,
          '0771234567, 0771234568\n0771234569; +94771234567',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Add Friends'));
        await tester.pumpAndSettle();
        expect(calls.map((c) => c['phoneNumber']), [
          '+94771234567',
          '+94771234568',
          '+94771234569',
        ]);
        expect(find.text('Amy Traveler'), findsOneWidget);
        expect(find.text('Ben Hiker'), findsOneWidget);
        expect(find.text('Friends on this trip (2)'), findsOneWidget);
        expect(
          tester.widget<TextFormField>(field).controller!.text,
          '+94771234568',
        );
        missingRegistered = true;
        await tester.tap(find.widgetWithText(FilledButton, 'Add Friends'));
        await tester.pumpAndSettle();
        expect(calls.length, 4);
        expect(find.text('New Friend'), findsOneWidget);
        expect(find.text('Friends on this trip (3)'), findsOneWidget);
        expect(tester.widget<TextFormField>(field).controller!.text, isEmpty);
        await tester.enterText(field, 'invalid-number, 0771234567');
        await tester.tap(find.widgetWithText(FilledButton, 'Add Friends'));
        await tester.pumpAndSettle();
        expect(calls.length, 4);
        expect(
          find.text('Check the numbers and country codes.'),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await changes.close();
        client.close();
      },
    );
  }
}

const _success = '{"shared":true}';
