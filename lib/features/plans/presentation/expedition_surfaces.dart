import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../core/widgets/app_icon.dart';

const _lagoon = Color(0xff073748);
const _ink = Color(0xff09232c);
const _citron = Color(0xffe5fd62);

/// Photo-led chapter heading for itinerary and expedition tools.
class ExpeditionHero extends StatelessWidget {
  const ExpeditionHero({
    super.key,
    required this.title,
    required this.kicker,
    required this.description,
    required this.photo,
    this.action,
    this.leading,
    this.bottom,
  });

  final String title, kicker, description, photo;
  final Widget? action, leading, bottom;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth >= 560;
        final heading = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (leading != null && !compact) ...[
                  leading!,
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text(
                    kicker,
                    style: type.labelMedium?.copyWith(
                      color: _citron,
                      letterSpacing: 1.6,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: compact ? 4 : (leading == null ? 27 : 16)),
            Semantics(
              header: true,
              child: Text(
                title,
                style: (compact ? type.headlineMedium : type.displaySmall)
                    ?.copyWith(color: Colors.white, height: 1.05),
              ),
            ),
            SizedBox(height: compact ? 4 : 8),
            Text(
              description,
              style: type.bodyMedium?.copyWith(color: Colors.white),
            ),
            if (bottom != null && !compact) ...[
              const SizedBox(height: 12),
              ExpeditionGlass(child: bottom!),
            ],
          ],
        );
        final button = action == null
            ? null
            : FilledButtonTheme(
                data: FilledButtonThemeData(
                  style: FilledButton.styleFrom(
                    backgroundColor: _citron,
                    foregroundColor: _ink,
                  ),
                ),
                child: action!,
              );
        return ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: ColoredBox(
            color: _lagoon,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Image.asset(
                    'assets/images/$photo',
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                  ),
                ),
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x7009232c), Color(0xe609232c)],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.all(compact ? 14 : 20),
                  child: compact
                      ? Row(
                          children: [
                            if (leading != null) ...[
                              leading!,
                              const SizedBox(width: 10),
                            ],
                            Expanded(child: heading),
                            if (bottom != null) ...[
                              const SizedBox(width: 12),
                              Flexible(child: ExpeditionGlass(child: bottom!)),
                            ],
                            if (button != null) ...[
                              const SizedBox(width: 12),
                              Flexible(child: button),
                            ],
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            heading,
                            if (button != null) ...[
                              const SizedBox(height: 12),
                              Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: button,
                              ),
                            ],
                          ],
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class ExpeditionGlass extends StatelessWidget {
  const ExpeditionGlass({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(18),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0x3d09232c),
          border: Border.all(color: const Color(0x62ffffff)),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: Colors.white),
            child: child,
          ),
        ),
      ),
    ),
  );
}

class ExpeditionProgress extends StatelessWidget {
  const ExpeditionProgress({
    super.key,
    required this.done,
    required this.total,
    required this.label,
  });
  final int done, total;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: const TextStyle(color: Colors.white)),
      const SizedBox(height: 8),
      ExcludeSemantics(
        child: LinearProgressIndicator(
          value: total == 0 ? 0 : (done / total).clamp(0.0, 1.0),
          color: _citron,
          backgroundColor: const Color(0x55ffffff),
          borderRadius: BorderRadius.circular(9),
          minHeight: 6,
        ),
      ),
    ],
  );
}

/// Editorial heading for secondary forms and searchable empty states.
class ExpeditionNote extends StatelessWidget {
  const ExpeditionNote({
    super.key,
    required this.icon,
    required this.title,
    required this.copy,
  });
  final AppIconData icon;
  final String title, copy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surface,
                shape: BoxShape.circle,
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: AppIcon(icon, size: 22, color: colors.primary),
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    copy,
                    style: TextStyle(color: colors.onPrimaryContainer),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
