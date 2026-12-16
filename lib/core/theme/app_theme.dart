import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/app_icon.dart';

import 'app_colors.dart';

SystemUiOverlayStyle travelMateSystemOverlay(
  ColorScheme colors, {
  bool onBrand = false,
}) {
  final dark = colors.brightness == Brightness.dark;
  final lightStatusIcons = dark || onBrand;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: lightStatusIcons
        ? Brightness.light
        : Brightness.dark,
    statusBarBrightness: lightStatusIcons ? Brightness.dark : Brightness.light,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: dark
        ? Brightness.light
        : Brightness.dark,
    systemNavigationBarDividerColor: Colors.transparent,
  );
}

ThemeData travelMateTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final colors = dark ? AppColors.dark : AppColors.light;
  final disabled = dark ? AppColors.darkMuted : AppColors.disabled;
  final controlBorder = dark ? colors.outline : colors.onSurfaceVariant;
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    fontFamily: 'DM Sans',
  );
  final type = base.textTheme.apply(
    bodyColor: colors.onSurface,
    displayColor: colors.onSurface,
  );
  final text = type.copyWith(
    displaySmall: type.displaySmall?.copyWith(
      fontFamily: 'Instrument Serif',
      color: colors.primary,
      fontSize: 42,
      height: 1.02,
      letterSpacing: -.7,
      fontWeight: FontWeight.w400,
    ),
    headlineMedium: type.headlineMedium?.copyWith(
      color: colors.primary,
      fontSize: 22,
      height: 1.2,
      letterSpacing: -.4,
      fontWeight: FontWeight.w700,
    ),
    headlineSmall: type.headlineSmall?.copyWith(
      color: colors.primary,
      fontSize: 19,
      height: 1.25,
      letterSpacing: -.3,
      fontWeight: FontWeight.w700,
    ),
    titleLarge: type.titleLarge?.copyWith(
      color: colors.primary,
      fontWeight: FontWeight.w600,
      fontSize: 18,
      letterSpacing: -.25,
    ),
    titleMedium: type.titleMedium?.copyWith(
      color: colors.primary,
      fontWeight: FontWeight.w600,
      letterSpacing: -.2,
    ),
    bodyMedium: type.bodyMedium?.copyWith(height: 1.4),
    labelLarge: type.labelLarge?.copyWith(fontWeight: FontWeight.w600),
  );
  final field = OutlineInputBorder(
    borderRadius: BorderRadius.circular(18),
    borderSide: BorderSide(color: colors.outline),
  );
  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: colors.surface,
    disabledColor: disabled,
    appBarTheme: AppBarThemeData(
      backgroundColor: colors.surface,
      foregroundColor: colors.onSurface,
      systemOverlayStyle: travelMateSystemOverlay(colors),
      surfaceTintColor: Colors.transparent,
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: colors.primary,
      selectionColor: colors.primary.withValues(alpha: .25),
      selectionHandleColor: colors.primary,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: colors.primary,
      linearTrackColor: colors.surfaceContainerHighest,
    ),
    iconTheme: IconThemeData(color: colors.onSurface),
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const AppIcon(AppIcons.arrow_back),
      closeButtonIconBuilder: (_) => const AppIcon(AppIcons.close),
      drawerButtonIconBuilder: (_) => const AppIcon(AppIcons.menu),
      endDrawerButtonIconBuilder: (_) => const AppIcon(AppIcons.menu),
    ),
    cardTheme: CardThemeData(
      color: colors.surfaceContainerLow,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: colors.surfaceContainerLow,
      border: field,
      enabledBorder: field,
      disabledBorder: field.copyWith(
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      errorBorder: field.copyWith(borderSide: BorderSide(color: colors.error)),
      labelStyle: TextStyle(color: colors.onSurfaceVariant),
      hintStyle: TextStyle(color: colors.onSurfaceVariant),
      prefixIconColor: colors.onSurfaceVariant,
      suffixIconColor: colors.onSurfaceVariant,
      errorStyle: TextStyle(color: colors.error),
      focusedBorder: field.copyWith(
        borderSide: BorderSide(color: colors.primary, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        textStyle: text.labelLarge,
        disabledForegroundColor: disabled,
        disabledBackgroundColor: colors.surfaceContainerHighest,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        side: BorderSide(color: controlBorder),
        foregroundColor: colors.onSurface,
        disabledForegroundColor: disabled,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        textStyle: text.labelLarge,
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: const StadiumBorder(),
      side: WidgetStateBorderSide.resolveWith(
        (states) => BorderSide(
          color: states.contains(WidgetState.selected)
              ? colors.tertiary
              : colors.outline,
        ),
      ),
      backgroundColor: colors.surfaceContainerLow,
      selectedColor: colors.primaryContainer,
      labelStyle: text.labelMedium?.copyWith(color: colors.onSurface),
      iconTheme: IconThemeData(color: colors.secondary),
      showCheckmark: false,
    ),
    dividerTheme: DividerThemeData(
      color: colors.outlineVariant,
      thickness: 1,
      space: 24,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: colors.secondary,
      titleTextStyle: text.titleMedium,
      subtitleTextStyle: text.bodyMedium?.copyWith(
        color: colors.onSurfaceVariant,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: colors.inverseSurface,
      contentTextStyle: text.bodyMedium?.copyWith(
        color: colors.onInverseSurface,
      ),
      actionTextColor: colors.inversePrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: dark
          ? colors.surfaceContainerHighest
          : colors.surfaceContainerLow,
      titleTextStyle: text.headlineSmall?.copyWith(color: colors.onSurface),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(iconSize: 22),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      clipBehavior: Clip.antiAlias,
    ),
    searchBarTheme: SearchBarThemeData(
      backgroundColor: WidgetStatePropertyAll(colors.surfaceContainerLow),
      hintStyle: WidgetStatePropertyAll(
        text.bodyLarge?.copyWith(color: colors.onSurfaceVariant),
      ),
      side: WidgetStatePropertyAll(BorderSide(color: colors.outline)),
      elevation: const WidgetStatePropertyAll(0),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 64,
      elevation: 0,
      backgroundColor: Colors.transparent,
      indicatorColor: AppColors.citron,
      indicatorShape: const StadiumBorder(),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected)
              ? AppColors.lagoonInk
              : colors.onSurfaceVariant,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => text.labelSmall?.copyWith(
          color: states.contains(WidgetState.selected)
              ? colors.primary
              : colors.onSurfaceVariant,
          fontSize: 11,
          letterSpacing: 0,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      side: BorderSide(width: 1.5, color: controlBorder),
    ),
  );
}
