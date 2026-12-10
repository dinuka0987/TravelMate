import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelmate/features/onboarding/presentation/app_guide_screen.dart';

void main() {
  testWidgets('guide topics expand, search their instructions and clear', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: AppGuideScreen()));
    await tester.tap(find.text('Search and discover places'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('search bar below your account details'),
      findsOneWidget,
    );
    final search = find.byKey(const Key('guide_search'));
    await tester.enterText(search, 'favorites');
    await tester.pumpAndSettle();
    expect(find.text('Save favorites and visited places'), findsOneWidget);
    expect(find.textContaining('Tap Save place'), findsOneWidget);
    expect(find.text('Get started and sign in'), findsNothing);
    await tester.enterText(search, 'unmatchedword');
    await tester.pumpAndSettle();
    expect(
      find.text('No matching guide topics. Try another word.'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Clear guide search'));
    await tester.pumpAndSettle();
    expect(find.text('Get started and sign in'), findsOneWidget);
    await tester.enterText(search, 'New travel plan');
    await tester.pumpAndSettle();
    expect(find.text('Create and manage travel plans'), findsOneWidget);
    expect(find.textContaining('tap Save plan'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'guide explains sharing roles and card gestures on small screens',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(const MaterialApp(home: AppGuideScreen()));
      final search = find.byKey(const Key('guide_search'));
      await tester.enterText(search, 'share a trip');
      await tester.pumpAndSettle();
      expect(
        find.textContaining('separated by commas or new lines'),
        findsOneWidget,
      );
      expect(
        find.textContaining('A friend added to a travel plan can view'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.enterText(search, 'reorder');
      await tester.pumpAndSettle();
      expect(find.textContaining('Long-press and drag stops'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
