import 'package:travelmate/features/auth/presentation/authentication_gate.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:travelmate/app.dart';
import 'package:travelmate/core/router/app_router.dart';
import 'package:travelmate/features/onboarding/data/guide_preferences.dart';
import 'package:travelmate/core/services/backend_providers.dart';

import 'support/preview_user.dart';

class MemoryGuidePreferences implements GuidePreferences {
  bool completed = false;
  bool fail = false;

  @override
  Future<bool> isCompleted() async {
    if (fail) throw StateError('Storage unavailable');
    return completed;
  }

  @override
  Future<void> complete() async {
    if (fail) throw StateError('Storage unavailable');
    completed = true;
  }
}

void main() {
  late MemoryGuidePreferences preferences;

  setUp(() {
    preferences = MemoryGuidePreferences();
    appRouter.go('/');
  });

  Future<void> launch(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mobileProfileCompleteProvider.overrideWithValue(
            const AsyncData(true),
          ),
          authStateProvider.overrideWith((ref) => Stream.value(PreviewUser())),
          currentUidProvider.overrideWithValue(null),
        ],
        child: TravelMateApp(guidePreferences: preferences),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('first launch guide completes and stays dismissed on relaunch', (
    tester,
  ) async {
    await launch(tester);
    expect(find.text('Explore the World'), findsOneWidget);
    expect(find.text('Recommended Places'), findsNothing);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Find Places Around You'), findsOneWidget);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Step 1 of 5'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Plan Your Perfect Trip'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Travel Together'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Your Next Adventure Starts Here'), findsOneWidget);
    expect(find.text('Step 5 of 5'), findsOneWidget);
    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();
    expect(preferences.completed, isTrue);
    expect(find.text('Recommended Places'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await launch(tester);
    expect(find.text('Explore the World'), findsNothing);
    expect(find.text('Recommended Places'), findsOneWidget);
  });

  testWidgets('skip opens Home and Settings opens the practical app guide', (
    tester,
  ) async {
    await launch(tester);
    await tester.tap(find.text('Skip guide'));
    await tester.pumpAndSettle();
    expect(preferences.completed, isTrue);
    expect(find.text('Welcome'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byTooltip('Open app guide'), findsNothing);
    expect(find.byTooltip('Settings'), findsNothing);
    final tabs = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(
      tabs.destinations.cast<NavigationDestination>().map((tab) => tab.label),
      ['Home', 'Plans', 'Map', 'Packing', 'Profile'],
    );
    expect(find.text('Saved'), findsNothing);
    await tester.tap(find.byTooltip('Profile'));
    await tester.pumpAndSettle();
    final dock = tester.getRect(find.byType(NavigationBar));
    final selected = tester.getRect(
      find.byKey(const ValueKey('dock_selection')),
    );
    expect(selected.right, closeTo(dock.right, 1));
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      4,
    );
    expect(find.byType(AppBar), findsNothing);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('App guide'));
    await tester.tap(find.text('App guide'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('guide_search')), findsOneWidget);
    expect(find.text('Get started and sign in'), findsOneWidget);
    expect(find.text('Skip guide'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Home'));
    await tester.pumpAndSettle();
    expect(find.text('Recommended Places'), findsOneWidget);
  });

  testWidgets('storage failure still allows browsing', (tester) async {
    preferences.fail = true;
    await launch(tester);
    await tester.tap(find.text('Skip guide'));
    await tester.pumpAndSettle();
    expect(find.text('Recommended Places'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('horizontal place photos open the matching preview', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.padding = const FakeViewPadding(top: 40, bottom: 24);
    addTearDown(tester.view.resetPadding);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    preferences.completed = true;
    await launch(tester);
    final bar = tester.getSize(find.byType(NavigationBar));
    expect(bar.height, 56);
    final dock = tester.getRect(find.byType(NavigationBar));
    expect(dock.left, greaterThan(0));
    expect(dock.bottom, lessThan(844 - 24));
    final nav = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(nav.labelBehavior, NavigationDestinationLabelBehavior.alwaysHide);
    expect(nav.indicatorColor, Colors.transparent);
    final selected = tester.getRect(
      find.byKey(const ValueKey('dock_selection')),
    );
    expect(selected.left, closeTo(dock.left, 1));
    expect(selected.top, closeTo(dock.top, 1));
    expect(selected.bottom, closeTo(dock.bottom, 1));
    expect(selected.width, closeTo(dock.width / 5, 1));
    final carousel = find.byKey(const Key('place_carousel'));
    expect(tester.widget<ListView>(carousel).scrollDirection, Axis.horizontal);
    await tester.ensureVisible(carousel);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Mirissa Beach'),
      160,
      scrollable: find.descendant(
        of: carousel,
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mirissa Beach'));
    await tester.pumpAndSettle();
    expect(find.text('Photo credit'), findsNothing);
    expect(find.text('Ji-Elle • CC BY-SA 3.0'), findsNothing);
    expect(find.text('1/2'), findsOneWidget);
    expect(find.byTooltip('Previous photo'), findsOneWidget);
    expect(find.byTooltip('Next photo'), findsOneWidget);
    final gallery = find.byKey(const Key('place_photo_gallery'));
    expect(tester.widget<PageView>(gallery).scrollDirection, Axis.horizontal);
    final photoBounds = tester.getRect(gallery);
    final sheetBounds = tester.getRect(find.byType(BottomSheet));
    final tabs = tester.getRect(
      find.byType(NavigationBar, skipOffstage: false),
    );
    expect(sheetBounds.bottom, greaterThan(tabs.center.dy));
    expect(photoBounds.top, closeTo(sheetBounds.top, 1));
    expect(photoBounds.left, closeTo(sheetBounds.left, 1));
    expect(photoBounds.right, closeTo(sheetBounds.right, 1));
    final galleryScroll = tester.state<ScrollableState>(
      find.descendant(of: gallery, matching: find.byType(Scrollable)),
    );
    await tester.drag(gallery, const Offset(-330, 0));
    await tester.pumpAndSettle();
    expect(galleryScroll.position.pixels, greaterThan(0));
    await tester.drag(gallery, const Offset(330, 0));
    await tester.pumpAndSettle();
    expect(galleryScroll.position.pixels, closeTo(0, 1));
    expect(find.byTooltip('Close place details'), findsNothing);
    expect(
      tester.widget<BottomSheet>(find.byType(BottomSheet)).showDragHandle,
      isFalse,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Photo credit'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('guide and photo cards fit a small screen with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await launch(tester);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Skip guide'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -260));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
