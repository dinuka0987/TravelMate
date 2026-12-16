import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelmate/core/services/backend_providers.dart';
import 'package:travelmate/core/theme/app_theme.dart';
import 'package:travelmate/core/widgets/app_icon.dart';
import 'package:travelmate/core/widgets/atlas_surfaces.dart';
import 'package:travelmate/features/settings/presentation/settings_screen.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      'account action icons align in ${brightness.name} mode and deletion still asks for confirmation',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              currentUidProvider.overrideWithValue('test-traveler'),
              serverFeaturesReadyProvider.overrideWithValue(true),
            ],
            child: MaterialApp(
              theme: travelMateTheme(brightness),
              home: const SettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final signOut = find.widgetWithText(ListTile, 'Sign out');
        final delete = find.widgetWithText(ListTile, 'Delete account');
        await tester.scrollUntilVisible(
          delete,
          175,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        final signOutTile = find.descendant(
          of: signOut,
          matching: find.byType(AtlasIconTile),
        );
        final deleteTile = find.descendant(
          of: delete,
          matching: find.byType(AtlasIconTile),
        );
        expect(
          tester.widget<AtlasIconTile>(deleteTile).icon,
          AppIcons.delete_outline,
        );
        expect(tester.getSize(deleteTile), tester.getSize(signOutTile));
        expect(
          tester.getCenter(deleteTile).dx,
          tester.getCenter(signOutTile).dx,
        );
        expect(
          tester.getRect(find.text('Delete account')).left,
          tester.getRect(find.text('Sign out')).left,
        );

        await tester.tap(delete);
        await tester.pumpAndSettle();
        expect(find.text('Delete your account?'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.text('Delete your account?'), findsNothing);
        expect(delete, findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
