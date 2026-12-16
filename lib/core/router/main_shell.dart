import 'package:flutter/material.dart';

import 'package:go_router/go_router.dart';

import '../widgets/app_icon.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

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
              backgroundColor: AppColors.evergreen,
              foregroundColor: AppColors.white,
              systemOverlayStyle: travelMateSystemOverlay(
                Theme.of(context).colorScheme,
                onBrand: true,
              ),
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
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.only(top: 1),
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: NavigationBar(
              animationDuration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              selectedIndex: getSelectedIndex(location),
              onDestinationSelected: (index) {
                context.go(paths[index]);
              },
              destinations: const [
                NavigationDestination(
                  icon: AppIcon(AppIcons.travel_explore),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: AppIcon(AppIcons.calendar_today_outlined),
                  label: 'Plans',
                ),
                NavigationDestination(
                  icon: AppIcon(AppIcons.map_outlined),
                  label: 'Map',
                ),
                NavigationDestination(
                  icon: AppIcon(AppIcons.backpack_outlined),
                  label: 'Packing',
                ),
                NavigationDestination(
                  icon: AppIcon(AppIcons.account_circle_outlined),
                  label: 'Profile',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
