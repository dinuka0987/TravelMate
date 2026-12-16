import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelmate/core/theme/app_theme.dart';
import 'package:travelmate/core/services/backend_providers.dart';
import 'package:travelmate/features/home/presentation/home_screen.dart';
import 'package:travelmate/features/profile/presentation/profile_screen.dart';
import 'package:travelmate/features/profile/data/profile_repository.dart';
import 'package:travelmate/features/profile/domain/user_profile.dart';
import 'package:travelmate/features/saved/data/travel_repository.dart';
import 'package:travelmate/features/plans/presentation/plan_editor.dart';
import 'package:travelmate/features/onboarding/presentation/welcome_guide.dart';

import 'backend_ui_test.dart' show TestUser;

void main() {
  test('official palette roles keep body text and controls readable', () {
    double contrast(Color a, Color b) {
      final first = a.computeLuminance();
      final second = b.computeLuminance();
      return first >= second
          ? (first + .05) / (second + .05)
          : (second + .05) / (first + .05);
    }

    final light = travelMateTheme(Brightness.light);
    final dark = travelMateTheme(Brightness.dark);
    expect(light.scaffoldBackgroundColor, const Color(0xfff6f7f2));
    expect(dark.scaffoldBackgroundColor, const Color(0xff091d24));
    expect(light.colorScheme.primary, const Color(0xff073748));
    expect(dark.colorScheme.primary, const Color(0xffa3d8d5));

    for (final theme in [light, dark]) {
      final colors = theme.colorScheme;
      for (final surface in [
        colors.surface,
        colors.surfaceContainerLow,
        colors.surfaceContainerHighest,
      ]) {
        expect(contrast(colors.onSurface, surface), greaterThanOrEqualTo(4.5));
        expect(
          contrast(colors.onSurfaceVariant, surface),
          greaterThanOrEqualTo(4.5),
        );
        expect(contrast(colors.primary, surface), greaterThanOrEqualTo(4.5));
      }
      expect(
        contrast(colors.onPrimary, colors.primary),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(colors.onErrorContainer, colors.errorContainer),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(colors.outline, colors.surfaceContainerLow),
        greaterThanOrEqualTo(3),
      );
      expect(
        contrast(colors.tertiary, colors.primaryContainer),
        greaterThanOrEqualTo(3),
      );
      expect(
        contrast(colors.onPrimaryContainer, colors.primaryContainer),
        greaterThanOrEqualTo(4.5),
      );
    }
  });

  for (final brightness in Brightness.values) {
    testWidgets(
      'redesigned screens fit small devices with large text in $brightness',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        for (final screen in <Widget>[
          const HomeScreen(),
          const ProfileScreen(),
          PlanEditor(uid: 'test-user'),
          WelcomeGuide(onComplete: () async {}),
        ]) {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                backendReadyProvider.overrideWithValue(false),
                authStateProvider.overrideWith(
                  (ref) => Stream.value(TestUser()),
                ),
                profileProvider.overrideWith(
                  (ref) => Stream.value(
                    const UserProfile(
                      name: 'Traveler with a long name',
                      email: 'traveler@example.com',
                      mobileNumber: '+94771234567',
                    ),
                  ),
                ),
                savedIdsProvider.overrideWith((ref) => Stream.value({})),
                visitedIdsProvider.overrideWith((ref) => Stream.value({})),
                savedPlacesProvider.overrideWith((ref) async => []),
              ],
              child: MaterialApp(
                theme: travelMateTheme(brightness),
                home: Scaffold(body: screen),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: screen.runtimeType.toString(),
          );
          final scrolls = find.byType(Scrollable);
          if (scrolls.evaluate().isNotEmpty) {
            await tester.drag(scrolls.first, const Offset(0, -240));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
          await tester.pumpWidget(const SizedBox.shrink());
        }
      },
    );
  }
}
