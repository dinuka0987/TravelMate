import 'dart:ui' as ui;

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
      extendBody: location == '/',
      bottomNavigationBar: MediaQuery.viewInsetsOf(context).bottom > 0
          ? null
          : _FloatingDock(
              selectedIndex: getSelectedIndex(location),
              onSelect: (index) => context.go(paths[index]),
            ),
    );
  }
}

/// Keep Flutter's accessible destination semantics and keyboard handling, while
/// replacing its opaque edge-to-edge treatment with one bounded glass surface.
class _FloatingDock extends StatelessWidget {
  const _FloatingDock({required this.selectedIndex, required this.onSelect});

  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final contrast = MediaQuery.highContrastOf(context);
    final viewBottom = MediaQuery.viewPaddingOf(context).bottom;
    final paddingBottom = MediaQuery.paddingOf(context).bottom;
    final bottom = viewBottom > paddingBottom ? viewBottom : paddingBottom;
    const radius = BorderRadius.all(Radius.circular(36));
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 190);
    return Padding(
      padding: EdgeInsets.fromLTRB(12, 4, 12, bottom + 8),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: [
                BoxShadow(
                  color: AppColors.lagoonInk.withValues(alpha: .19),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 15, sigmaY: 15),
                enabled: !contrast,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow.withValues(
                      alpha: contrast ? 1 : (dark ? .86 : .82),
                    ),
                    borderRadius: radius,
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: .86),
                    ),
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final tabWidth =
                          constraints.maxWidth / MainShell.paths.length;
                      return Stack(
                        children: [
                          AnimatedPositionedDirectional(
                            duration: duration,
                            curve: Curves.easeOutCubic,
                            start: selectedIndex * tabWidth,
                            width: tabWidth,
                            top: 0,
                            bottom: 0,
                            child: const IgnorePointer(
                              child: DecoratedBox(
                                key: ValueKey('dock_selection'),
                                decoration: ShapeDecoration(
                                  color: AppColors.citron,
                                  shape: StadiumBorder(),
                                ),
                              ),
                            ),
                          ),
                          MediaQuery.removePadding(
                            context: context,
                            removeTop: true,
                            removeBottom: true,
                            child: NavigationBar(
                              height: 56,
                              labelBehavior:
                                  NavigationDestinationLabelBehavior.alwaysHide,
                              indicatorColor: Colors.transparent,
                              animationDuration: duration,
                              selectedIndex: selectedIndex,
                              onDestinationSelected: onSelect,
                              destinations: const [
                                NavigationDestination(
                                  icon: AppIcon(AppIcons.home_outlined),
                                  label: 'Home',
                                ),
                                NavigationDestination(
                                  icon: AppIcon(
                                    AppIcons.calendar_today_outlined,
                                  ),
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
                                  icon: AppIcon(
                                    AppIcons.account_circle_outlined,
                                  ),
                                  label: 'Profile',
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
