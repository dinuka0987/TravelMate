import 'package:flutter/material.dart';

import 'app_icon.dart';
import 'atlas_surfaces.dart';
import '../theme/app_colors.dart';

class DetailHeader extends StatelessWidget {
  const DetailHeader({
    super.key,
    required this.title,
    required this.backTooltip,
    required this.onBack,
    this.titleStyle,
    this.action,
  });

  final String title, backTooltip;
  final VoidCallback? onBack;
  final TextStyle? titleStyle;
  final Widget? action;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final stacked =
          constraints.maxWidth < 360 ||
          MediaQuery.textScalerOf(context).scale(14) > 20;
      final button = FilledButtonTheme(
        data: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.sand,
            foregroundColor: AppColors.charcoal,
          ),
        ),
        child: action ?? const SizedBox.shrink(),
      );
      return AtlasPanel(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconButton.filledTonal(
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.forest,
                    foregroundColor: AppColors.white,
                  ),
                  tooltip: backTooltip,
                  onPressed: onBack,
                  icon: const AppIcon(AppIcons.arrow_back),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style:
                        (titleStyle ?? Theme.of(context).textTheme.titleLarge)
                            ?.copyWith(color: AppColors.white),
                  ),
                ),
                if (!stacked && action != null) button,
              ],
            ),
            if (stacked && action != null)
              Align(alignment: Alignment.centerRight, child: button),
          ],
        ),
      );
    },
  );
}
