import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelmate/core/services/external_links.dart';
import 'package:travelmate/features/settings/data/theme_controller.dart';
import 'package:travelmate/features/settings/presentation/settings_screen.dart';

import 'backend_ui_test.dart' show MemoryThemePreferences;
import 'home_places_test.dart' show RecordingLinks;

void main() {
  testWidgets('Settings keeps map attribution and reporting links accessible', (
    tester,
  ) async {
    final links = RecordingLinks();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          themePreferencesProvider.overrideWithValue(MemoryThemePreferences()),
          externalLinksProvider.overrideWithValue(links),
        ],
        child: const MaterialApp(home: SettingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Map credits'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Map credits'));
    await tester.pumpAndSettle();
    expect(
      find.text('© OpenStreetMap contributors · OSRM / FOSSGIS'),
      findsOneWidget,
    );
    await tester.tap(find.text('OpenStreetMap credits'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Report a map issue'));
    await tester.pumpAndSettle();
    expect(links.opened.map((uri) => uri.toString()).toList(), [
      'https://www.openstreetmap.org/copyright',
      'https://www.openstreetmap.org/fixthemap',
    ]);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
