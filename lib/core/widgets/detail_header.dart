import 'package:flutter/material.dart';

import 'app_icon.dart';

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
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: backTooltip,
                onPressed: onBack,
                icon: const AppIcon(AppIcons.arrow_back),
              ),
              Expanded(child: Text(title, style: titleStyle)),
              if (!stacked && action != null) action!,
            ],
          ),
          if (stacked && action != null)
            Align(alignment: Alignment.centerRight, child: action),
        ],
      );
    },
  );
}
