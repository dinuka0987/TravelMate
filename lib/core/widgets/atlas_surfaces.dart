import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'app_icon.dart';

/// A high-contrast header. Its content determines the height at large text sizes.
class AtlasPanel extends StatelessWidget {
  const AtlasPanel({
    super.key,
    required this.child,
    this.photo,
    this.padding = const EdgeInsets.all(20),
    this.radius = 24,
  });
  final Widget child;
  final Widget? photo;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: ColoredBox(
      color: AppColors.evergreen,
      child: Stack(
        children: [
          if (photo != null)
            Positioned.fill(child: ExcludeSemantics(child: photo!)),
          if (photo != null)
            Positioned.fill(
              child: ColoredBox(
                color: AppColors.darkBackground.withValues(alpha: .68),
              ),
            )
          else
            const Positioned.fill(
              child: CustomPaint(painter: _ContourPainter()),
            ),
          Padding(
            padding: padding,
            child: IconTheme.merge(
              data: const IconThemeData(color: AppColors.white),
              child: child,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Offset contour lines give non-photographic screens a quiet map motif.
class _ContourPainter extends CustomPainter {
  const _ContourPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = AppColors.sage.withValues(alpha: .24)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.save();
    canvas.translate(size.width * .9, size.height * .13);
    canvas.rotate(-.37);
    for (var i = 1; i <= 12; i++) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(i * 1.4, 0),
          width: 32.0 * i,
          height: 19.0 * i,
        ),
        pen,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ContourPainter oldDelegate) => false;
}

class AtlasAppBar extends StatelessWidget implements PreferredSizeWidget {
  const AtlasAppBar({super.key, required this.title, this.leading});
  final Widget title;
  final Widget? leading;
  @override
  Size get preferredSize => const Size.fromHeight(56);
  @override
  Widget build(BuildContext context) => AppBar(
    title: title,
    leading: leading,
    centerTitle: false,
    toolbarHeight: 56,
    foregroundColor: Theme.of(context).colorScheme.onSurface,
    backgroundColor: Theme.of(context).colorScheme.surface,
    surfaceTintColor: Colors.transparent,
    titleTextStyle: Theme.of(context).textTheme.headlineMedium
        ?.copyWith(color: Theme.of(context).colorScheme.primary),
  );
}

/// Keeps forms reachable above the system navigation area and readable on tablets.
class AtlasPage extends StatelessWidget {
  const AtlasPage({super.key, required this.appBar, required this.body});
  final PreferredSizeWidget appBar;
  final Widget body;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: appBar,
    body: SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: SizedBox(width: double.infinity, child: body),
        ),
      ),
    ),
  );
}

class AtlasIconTile extends StatelessWidget {
  const AtlasIconTile(this.icon, {super.key});
  final AppIconData icon;
  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.primaryContainer,
      borderRadius: BorderRadius.circular(14),
    ),
    child: AppIcon(
      icon,
      size: 23,
      color: Theme.of(context).colorScheme.onPrimaryContainer,
    ),
  );
}

class TripProgress extends StatelessWidget {
  const TripProgress({
    super.key,
    required this.done,
    required this.total,
    required this.label,
  });
  final int done, total;
  final String label;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 7),
        ExcludeSemantics(
          child: LinearProgressIndicator(
            value: total == 0 ? 0 : done / total,
            minHeight: 6,
            borderRadius: BorderRadius.circular(6),
            color: dark ? AppColors.darkBrand : AppColors.success,
            backgroundColor: dark
                ? AppColors.darkElevated
                : AppColors.successBackground,
          ),
        ),
      ],
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.label, {super.key});
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
    child: Semantics(
      header: true,
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(color: Theme.of(context).colorScheme.secondary),
      ),
    ),
  );
}
