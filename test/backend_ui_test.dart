import 'package:travelmate/features/auth/presentation/authentication_gate.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:travelmate/core/services/backend_providers.dart';
import 'package:travelmate/features/places/presentation/add_place_screen.dart';
import 'package:travelmate/features/profile/presentation/profile_screen.dart';
import 'package:travelmate/features/profile/data/profile_repository.dart';
import 'package:travelmate/features/profile/domain/user_profile.dart';
import 'package:travelmate/features/saved/data/travel_repository.dart';
import 'package:travelmate/app.dart';
import 'package:travelmate/core/router/app_router.dart';
import 'package:travelmate/features/onboarding/data/guide_preferences.dart';
import 'package:travelmate/features/settings/data/theme_controller.dart';

import 'support/preview_user.dart';

class CompletedGuide implements GuidePreferences {
  @override
  Future<bool> isCompleted() async => true;
  @override
  Future<void> complete() async {}
}

class TestUser implements User {
  @override
  String get uid => 'test-user';
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected user property');
}

class MemoryThemePreferences implements ThemePreferences {
  String? value;
  Completer<String?>? delayedLoad;
  @override
  Future<String?> load() async =>
      delayedLoad == null ? value : delayedLoad!.future;
  @override
  Future<void> save(String value) async {
    this.value = value;
  }
}

void main() {
  setUp(() => appRouter.go('/'));

  testWidgets(
    'signed-in profile shows private account fields and travel counts',
    (tester) async {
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
                const UserProfile(
                  name: 'Traveler Name',
                  email: 'traveler@example.com',
                  mobileNumber: '+94771234567',
                ),
              ),
            ),
            savedIdsProvider.overrideWith(
              (ref) => Stream.value({'one', 'two'}),
            ),
            visitedIdsProvider.overrideWith((ref) => Stream.value({'one'})),
          ],
          child: const MaterialApp(home: Scaffold(body: ProfileScreen())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Traveler Name'), findsOneWidget);
      expect(find.text('traveler@example.com'), findsOneWidget);
      expect(find.text('+94771234567'), findsOneWidget);
      expect(find.text('2 places'), findsOneWidget);
      expect(find.text('1 places'), findsOneWidget);
      expect(
        tester.widget<Text>(find.text('Traveler Name')).textAlign,
        TextAlign.center,
      );
      final passport = find.byKey(const ValueKey('profile_passport'));
      final centerX = tester.getCenter(passport).dx;
      for (final child in [
        find.text('TRAVELER PASSPORT'),
        find.byType(ClipOval),
        find.text('Traveler Name'),
        find.widgetWithText(OutlinedButton, 'Edit profile'),
      ]) {
        expect(tester.getCenter(child).dx, closeTo(centerX, 1));
      }
      expect(
        find.descendant(
          of: passport,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Image &&
                widget.image is AssetImage &&
                (widget.image as AssetImage).assetName ==
                    'assets/images/haputale-passport.jpg',
          ),
        ),
        findsOneWidget,
      );
      expect(tester.getSize(find.byType(ClipOval)).width, 100);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'profile content remains accessible on small screens with large text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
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
                const UserProfile(
                  name: 'Traveler with a long full name',
                  email: 'traveler@example.com',
                  mobileNumber: '+94771234567',
                ),
              ),
            ),
            savedIdsProvider.overrideWith((ref) => Stream.value({'one'})),
            visitedIdsProvider.overrideWith((ref) => Stream.value({'one'})),
          ],
          child: const MaterialApp(home: Scaffold(body: ProfileScreen())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.widgetWithText(OutlinedButton, 'Settings'), findsOneWidget);
      final edit = find.widgetWithText(OutlinedButton, 'Edit profile');
      await tester.scrollUntilVisible(
        edit,
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(edit);
      await tester.pumpAndSettle();
      final nameField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == 'Name',
      );
      await tester.scrollUntilVisible(
        nameField,
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        tester.widget<TextField>(nameField).controller!.text,
        'Traveler with a long full name',
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Visited places'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ListTile, 'Visited places'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'photo submission is explicitly unavailable without server capabilities',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            backendReadyProvider.overrideWithValue(true),
            mobileProfileCompleteProvider.overrideWithValue(
              const AsyncData(true),
            ),
            authStateProvider.overrideWith((ref) => Stream.value(TestUser())),
            backendFeaturesProvider.overrideWith(
              (ref) => Stream.value({'serverFeaturesEnabled': false}),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: AddPlaceScreen())),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Photo uploads are not enabled yet'),
        findsOneWidget,
      );
      expect(find.text('Publish place'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  test('appearance persists across provider containers and a late load cannot override a choice', () async {
    final preferences = MemoryThemePreferences();
    final first = ProviderContainer(
      overrides: [themePreferencesProvider.overrideWithValue(preferences)],
    );
    first.read(themeProvider);
    await Future<void>.delayed(Duration.zero);
    await first.read(themeProvider.notifier).setMode(ThemeMode.dark);
    expect(first.read(themeProvider), ThemeMode.dark);
    first.dispose();
    final next = ProviderContainer(
      overrides: [themePreferencesProvider.overrideWithValue(preferences)],
    );
    addTearDown(next.dispose);
    next.read(themeProvider);
    await Future<void>.delayed(Duration.zero);
    expect(next.read(themeProvider), ThemeMode.dark);

    preferences.delayedLoad = Completer<String?>();
    final racing = ProviderContainer(
      overrides: [themePreferencesProvider.overrideWithValue(preferences)],
    );
    addTearDown(racing.dispose);
    racing.read(themeProvider);
    await racing.read(themeProvider.notifier).setMode(ThemeMode.light);
    preferences.delayedLoad!.complete('dark');
    await Future<void>.delayed(Duration.zero);
    expect(racing.read(themeProvider), ThemeMode.light);
  });

  testWidgets(
    'unconfigured account features explain setup and Settings can change appearance',
    (tester) async {
      final preferences = MemoryThemePreferences();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            themePreferencesProvider.overrideWithValue(preferences),
            mobileProfileCompleteProvider.overrideWithValue(
              const AsyncData(true),
            ),
            authStateProvider.overrideWith(
              (ref) => Stream.value(PreviewUser()),
            ),
            currentUidProvider.overrideWithValue(null),
          ],
          child: TravelMateApp(guidePreferences: CompletedGuide()),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Connect TravelMate to Firebase'), findsOneWidget);
      expect(find.text('Continue with Google'), findsNothing);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Use device theme'), findsNothing);
      expect(find.text('Light'), findsNothing);
      expect(find.text('Dark'), findsNothing);
      await tester.tap(find.text('Appearance'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(preferences.value, 'dark');
      expect(
        Theme.of(tester.element(find.text('Appearance'))).brightness,
        Brightness.dark,
      );
      expect(find.text('Dark'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('legacy search links open the Plans tab instead of search', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          mobileProfileCompleteProvider.overrideWithValue(
            const AsyncData(true),
          ),
          authStateProvider.overrideWith((ref) => Stream.value(PreviewUser())),
          currentUidProvider.overrideWithValue(null),
        ],
        child: TravelMateApp(guidePreferences: CompletedGuide()),
      ),
    );
    await tester.pumpAndSettle();
    appRouter.go('/search');
    await tester.pumpAndSettle();
    expect(appRouter.routeInformationProvider.value.uri.path, '/plans');
    expect(find.byTooltip('Plans'), findsOneWidget);
    expect(find.text('Search'), findsNothing);
    expect(find.text('Connect TravelMate to Firebase'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
