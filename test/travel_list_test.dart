import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelmate/core/services/backend_providers.dart';
import 'package:travelmate/core/widgets/app_icon.dart';
import 'package:travelmate/features/places/domain/place.dart';
import 'package:travelmate/features/places/presentation/place_details.dart';
import 'package:travelmate/features/saved/data/travel_repository.dart';
import 'package:travelmate/features/saved/presentation/travel_list.dart';

import 'backend_ui_test.dart' show TestUser;

void main() {
  for (final visited in [false, true]) {
    testWidgets(
      '${visited ? 'visited' : 'saved'} place cards match plan styling and open details',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        const place = Place(
          id: 'beach',
          name: 'Mirissa Beach',
          location: 'Southern Province, Sri Lanka',
          category: 'Beach',
          description: 'A beach destination.',
          imageAsset: 'assets/images/mirissa.jpg',
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              backendReadyProvider.overrideWithValue(true),
              authStateProvider.overrideWith((ref) => Stream.value(TestUser())),
              savedPlacesProvider.overrideWith((ref) async => [place]),
              visitedPlacesProvider.overrideWith((ref) async => [place]),
              savedIdsProvider.overrideWith((ref) => Stream.value({'beach'})),
              visitedIdsProvider.overrideWith((ref) => Stream.value({'beach'})),
            ],
            child: MaterialApp(
              home: Scaffold(body: TravelList(visited: visited)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final card = find.byKey(const ValueKey('travel_place_beach'));
        expect(tester.widget<Card>(card).clipBehavior, Clip.antiAlias);
        expect(find.text('Beach'), findsOneWidget);
        expect(
          find.byWidgetPredicate(
            (w) => w is AppIcon && w.glyph == AppIcons.chevron_right,
          ),
          findsNothing,
        );
        expect(find.byType(Image), findsOneWidget);
        final surface = find.descendant(
          of: card,
          matching: find.byType(InkWell),
        );
        final bounds = tester.getRect(surface);
        final imageBounds = tester.getRect(find.byType(Image));
        expect(imageBounds.left, bounds.left);
        expect(imageBounds.top, bounds.top);
        expect(imageBounds.bottom, bounds.bottom);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(card);
        await tester.pumpAndSettle();
        await tester.tap(card);
        await tester.pumpAndSettle();
        expect(find.byType(PlaceDetails), findsOneWidget);
        expect(find.text('A beach destination.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
