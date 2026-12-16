import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/onboarding/presentation/first_launch_gate.dart';
import 'features/onboarding/data/guide_preferences.dart';
import 'features/settings/data/theme_controller.dart';
import 'features/auth/presentation/authentication_gate.dart';

class TravelMateApp extends ConsumerWidget {
  const TravelMateApp({super.key, this.guidePreferences});

  final GuidePreferences? guidePreferences;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'TravelMate',
      debugShowCheckedModeBanner: false,
      theme: travelMateTheme(Brightness.light),
      darkTheme: travelMateTheme(Brightness.dark),
      themeMode: ref.watch(themeProvider),
      routerConfig: appRouter,
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: travelMateSystemOverlay(Theme.of(context).colorScheme),
        child: Overlay.wrap(
          child: FirstLaunchGate(
            preferences: guidePreferences,
            child: AuthenticationGate(
              onAuthenticated: () => appRouter.go('/'),
              child: child!,
            ),
          ),
        ),
      ),
    );
  }
}
