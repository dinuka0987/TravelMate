import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:travelmate/features/packing/data/packing_sharing.dart';
import 'package:travelmate/features/packing/presentation/packing_friends_screen.dart';

void main() {
  for (final forPlan in [false, true]) {
    testWidgets(
      '${forPlan ? 'plan' : 'packing'} adds multiple real-account results and retries only failed emails',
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
          final email = data['email'] as String;
          if (email == 'missing@example.com' && !missingRegistered) {
            return http.Response(
              jsonEncode({
                'error': {'message': 'Account not registered.'},
              }),
              400,
            );
          }
          final name = switch (email) {
            'amy@example.com' => 'Amy Traveler',
            'ben@example.com' => 'Ben Hiker',
            _ => 'New Friend',
          };
          members.add({'uid': email, 'email': email, 'displayName': name});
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
          'amy@example.com, missing@example.com\nben@example.com; AMY@example.com',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Add Friends'));
        await tester.pumpAndSettle();
        expect(calls.map((c) => c['email']), [
          'amy@example.com',
          'missing@example.com',
          'ben@example.com',
        ]);
        expect(find.text('Amy Traveler'), findsOneWidget);
        expect(find.text('Ben Hiker'), findsOneWidget);
        expect(find.text('Friends on this trip (2)'), findsOneWidget);
        expect(
          tester.widget<TextFormField>(field).controller!.text,
          'missing@example.com',
        );
        missingRegistered = true;
        await tester.tap(find.widgetWithText(FilledButton, 'Add Friends'));
        await tester.pumpAndSettle();
        expect(calls.length, 4);
        expect(find.text('New Friend'), findsOneWidget);
        expect(find.text('Friends on this trip (3)'), findsOneWidget);
        expect(tester.widget<TextFormField>(field).controller!.text, isEmpty);
        await tester.enterText(field, 'invalid-email, amy@example.com');
        await tester.tap(find.widgetWithText(FilledButton, 'Add Friends'));
        await tester.pumpAndSettle();
        expect(calls.length, 4);
        expect(
          find.text(
            'Enter valid email addresses, separated by commas or new lines.',
          ),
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
