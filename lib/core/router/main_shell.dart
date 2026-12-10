import 'package:flutter/material.dart';

import 'package:go_router/go_router.dart';

import '../widgets/app_icon.dart';

import '../../features/onboarding/presentation/welcome_guide.dart';
import '../../features/settings/presentation/settings_screen.dart';

class MainShell extends StatelessWidget {
  final Widget child;

  const MainShell({super.key, required this.child});

  static const paths = ['/', '/plans', '/map', '/packing', '/profile'];

  int getSelectedIndex(String location) {
    if (location.startsWith('/plans')) return 1;
    if (location.startsWith('/shared-travel-plan')) return 1;
    if (location.startsWith('/map')) return 2;
    if (location.startsWith('/packing')) return 3;
    if (location.startsWith('/shared-packing') ||
        location.startsWith('/shared-plan')) {
      return 3;
    }
    if (location.startsWith('/saved')) return 4;
    if (location.startsWith('/profile')) return 4;
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;
    final hideTopBar =
        location == '/' ||
        location.startsWith('/plans') ||
        location.startsWith('/shared-travel-plan') ||
        location.startsWith('/map') ||
        location.startsWith('/packing') ||
        location.startsWith('/shared-packing') ||
        location.startsWith('/shared-plan') ||
        location.startsWith('/profile');

    return Scaffold(
      appBar: hideTopBar
          ? null
          : AppBar(
              title: const Text('TravelMate'),
              backgroundColor: Colors.teal,
              foregroundColor: Colors.white,
              actions: [
                IconButton(
                  tooltip: 'Settings',
                  icon: const AppIcon(AppIcons.settings_outlined),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (context) => const SettingsScreen(),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Open app guide',
                  icon: const AppIcon(AppIcons.help_outline),
                  onPressed: () {
                    Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (guideContext) => WelcomeGuide(
                          onComplete: () async =>
                              Navigator.of(guideContext).pop(),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
      body: SafeArea(top: hideTopBar, bottom: false, child: child),
      bottomNavigationBar: NavigationBar(
        selectedIndex: getSelectedIndex(location),
        onDestinationSelected: (index) {
          context.go(paths[index]);
        },
        destinations: const [
          NavigationDestination(
            icon: AppIcon(AppIcons.home_outlined),
            selectedIcon: AppIcon(AppIcons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: AppIcon(AppIcons.route_outlined),
            label: 'Plans',
          ),
          NavigationDestination(
            icon: AppIcon(AppIcons.map_outlined),
            label: 'Map',
          ),
          NavigationDestination(
            icon: AppIcon(AppIcons.check_circle_outline),
            label: 'Packing',
          ),
          NavigationDestination(
            icon: AppIcon(AppIcons.person_outline),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
