import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../core/widgets/app_icon.dart';

const mapLagoon = Color(0xff073748);
const mapInk = Color(0xff09232c);
const mapCitron = Color(0xffe5fd62);

/// A restrained translucent surface for controls that sit above the map.
class MapGlass extends StatelessWidget {
  const MapGlass({
    super.key,
    required this.child,
    this.radius = 24,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    final highContrast = MediaQuery.highContrastOf(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(color: color.outlineVariant.withValues(alpha: .75)),
    );
    final surface = Material(
      color: color.surfaceContainerLowest.withValues(
        alpha: highContrast ? 1 : .91,
      ),
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: highContrast
          ? surface
          : BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: surface,
            ),
    );
  }
}

class MapKicker extends StatelessWidget {
  const MapKicker(this.label, {super.key, this.onDark = false});
  final String label;
  final bool onDark;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      label,
      style: theme.textTheme.labelSmall?.copyWith(
        color: onDark ? mapCitron : theme.colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.6,
      ),
    );
  }
}

class MapPinTile extends StatelessWidget {
  const MapPinTile(this.icon, {super.key});
  final AppIconData icon;
  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.primaryContainer,
        borderRadius: BorderRadius.circular(15),
      ),
      child: SizedBox.square(
        dimension: 44,
        child: Center(
          child: AppIcon(icon, color: color.onPrimaryContainer, size: 20),
        ),
      ),
    );
  }
}

class MapStopNumber extends StatelessWidget {
  const MapStopNumber(this.index, {super.key});
  final int index;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: index == 0 ? mapCitron : colors.primaryContainer,
          shape: BoxShape.circle,
        ),
        child: SizedBox.square(
          dimension: 33,
          child: Center(
            child: Text(
              '${index + 1}',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: index == 0 ? mapInk : colors.onPrimaryContainer,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
