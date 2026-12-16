import 'package:flutter/material.dart';

/// TravelMate's official palette. Theme roles pair these exact colors for contrast.
abstract final class AppColors {
  static const citron = Color(0xffe5fd62);
  static const lagoonInk = Color(0xff09232c);
  static const evergreen = Color(0xff073748);
  static const forest = Color(0xff295a64);
  static const sage = Color(0xffa6c5c4);
  static const terracotta = Color(0xff963e39);
  static const sand = Color(0xffeca38f);

  static const ivory = Color(0xfff6f7f2);
  static const white = Color(0xffffffff);
  static const beige = Color(0xffe9eeea);
  static const selected = Color(0xffdbeae8);
  static const border = Color(0xffd3dfdc);

  static const charcoal = Color(0xff09232c);
  static const secondaryText = Color(0xff486066);
  static const muted = Color(0xff667d82);
  static const disabled = Color(0xff708085);

  static const success = Color(0xff347653);
  static const successBackground = Color(0xffe4f0e7);
  static const warning = Color(0xffa66a20);
  static const warningBackground = Color(0xfff8eedc);
  static const error = Color(0xffb8423c);
  static const errorBackground = Color(0xfff8e7e4);
  static const information = Color(0xff426d78);
  static const informationBackground = Color(0xffe6eff0);

  static const darkBackground = Color(0xff091d24);
  static const darkSecondaryBackground = Color(0xff102b34);
  static const darkCard = Color(0xff173943);
  static const darkElevated = Color(0xff22515a);
  static const darkBrand = Color(0xffa3d8d5);
  static const darkAccent = Color(0xfff3ab98);
  static const darkText = Color(0xfff2f9f7);
  static const darkSecondaryText = Color(0xffbbcfd2);
  static const darkMuted = Color(0xff91aab0);
  static const darkBorder = Color(0xff385963);

  static const light = ColorScheme.light(
    primary: evergreen,
    onPrimary: white,
    primaryContainer: selected,
    onPrimaryContainer: evergreen,
    secondary: forest,
    onSecondary: white,
    secondaryContainer: beige,
    onSecondaryContainer: charcoal,
    tertiary: terracotta,
    onTertiary: white,
    tertiaryContainer: sand,
    onTertiaryContainer: charcoal,
    error: error,
    onError: white,
    errorContainer: errorBackground,
    onErrorContainer: error,
    surface: ivory,
    onSurface: charcoal,
    onSurfaceVariant: secondaryText,
    surfaceDim: beige,
    surfaceBright: white,
    surfaceContainerLowest: white,
    surfaceContainerLow: white,
    surfaceContainer: ivory,
    surfaceContainerHigh: beige,
    surfaceContainerHighest: beige,
    outline: muted,
    outlineVariant: border,
    inverseSurface: evergreen,
    onInverseSurface: white,
    inversePrimary: sand,
    shadow: charcoal,
    scrim: darkBackground,
    surfaceTint: evergreen,
  );

  static const dark = ColorScheme.dark(
    primary: darkBrand,
    onPrimary: darkBackground,
    primaryContainer: darkElevated,
    onPrimaryContainer: darkBrand,
    secondary: darkSecondaryText,
    onSecondary: darkBackground,
    secondaryContainer: darkElevated,
    onSecondaryContainer: darkText,
    tertiary: darkAccent,
    onTertiary: darkBackground,
    tertiaryContainer: darkElevated,
    onTertiaryContainer: darkText,
    error: errorBackground,
    onError: darkBackground,
    errorContainer: error,
    onErrorContainer: white,
    surface: darkBackground,
    onSurface: darkText,
    onSurfaceVariant: darkSecondaryText,
    surfaceDim: darkBackground,
    surfaceBright: darkElevated,
    surfaceContainerLowest: darkBackground,
    surfaceContainerLow: darkCard,
    surfaceContainer: darkSecondaryBackground,
    surfaceContainerHigh: darkCard,
    surfaceContainerHighest: darkElevated,
    outline: darkMuted,
    outlineVariant: darkBorder,
    inverseSurface: darkElevated,
    onInverseSurface: darkText,
    inversePrimary: darkBrand,
    shadow: darkBackground,
    scrim: darkBackground,
    surfaceTint: darkBrand,
  );
}
