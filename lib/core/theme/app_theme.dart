import 'package:flutter/material.dart';

import '../widgets/app_icon.dart';

ThemeData travelMateTheme(Brightness brightness) {
  final colors = ColorScheme.fromSeed(
    seedColor: Colors.teal,
    brightness: brightness,
  );
  return ThemeData(
    colorScheme: colors,
    useMaterial3: true,
    iconTheme: IconThemeData(color: colors.onSurface),
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const AppIcon(AppIcons.arrow_back),
      closeButtonIconBuilder: (_) => const AppIcon(AppIcons.close),
      drawerButtonIconBuilder: (_) => const AppIcon(AppIcons.menu),
      endDrawerButtonIconBuilder: (_) => const AppIcon(AppIcons.menu),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      side: BorderSide(width: 1.5, color: colors.onSurfaceVariant),
    ),
  );
}
