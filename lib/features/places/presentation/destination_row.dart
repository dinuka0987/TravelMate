import 'package:flutter/material.dart';

import '../../../core/widgets/app_icon.dart';
import '../domain/place.dart';
import 'place_details.dart';

/// Compact photo-led row shared by destination discovery and collections.
class DestinationRow extends StatelessWidget {
  const DestinationRow({super.key, required this.place, this.cardKey});
  final Place place;
  final Key? cardKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      key: cardKey,
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      color: colors.surfaceContainerLow,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: InkWell(
        onTap: () => openPlace(context, place),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 98),
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              PositionedDirectional(
                start: 0,
                top: 0,
                bottom: 0,
                width: 92,
                child: ColoredBox(
                  color: colors.primaryContainer,
                  child: placePhoto(place),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(105, 11, 12, 11),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (place.category.isNotEmpty) ...[
                      Text(
                        place.category,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                    ],
                    Text(place.name, style: theme.textTheme.titleMedium),
                    if (place.location.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        place.location,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DestinationStatus extends StatelessWidget {
  const DestinationStatus({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.action,
  });

  final AppIconData icon;
  final String title;
  final String description;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: AppIcon(icon, color: colors.onPrimaryContainer, size: 26),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(
            description,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          if (action != null) ...[const SizedBox(height: 8), action!],
        ],
      ),
    );
  }
}
