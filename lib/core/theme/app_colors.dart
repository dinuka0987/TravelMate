import 'package:flutter/material.dart';

/// TravelMate's official palette. Theme roles pair these exact colors for contrast.
abstract final class AppColors {
  static const evergreen = Color(0xff244b40);
  static const forest = Color(0xff356557);
  static const sage = Color(0xffa8b9a5);
  static const terracotta = Color(0xffa9573c);
  static const sand = Color(0xffd9a17e);

  static const ivory = Color(0xfff7f5ef);
  static const white = Color(0xffffffff);
  static const beige = Color(0xffeee9de);
  static const selected = Color(0xffe5ebe3);
  static const border = Color(0xffe4ded2);

  static const charcoal = Color(0xff292c28);
  static const secondaryText = Color(0xff626860);
  static const muted = Color(0xff858a81);
  static const disabled = Color(0xffa6aaa2);

  static const success = Color(0xff347653);
  static const successBackground = Color(0xffe4f0e7);
  static const warning = Color(0xffa66a20);
  static const warningBackground = Color(0xfff8eedc);
  static const error = Color(0xffb8423c);
  static const errorBackground = Color(0xfff8e7e4);
  static const information = Color(0xff426d78);
  static const informationBackground = Color(0xffe6eff0);

  static const darkBackground = Color(0xff171f1b);
  static const darkSecondaryBackground = Color(0xff202b25);
  static const darkCard = Color(0xff28352e);
  static const darkElevated = Color(0xff324239);
  static const darkBrand = Color(0xffa8c3ad);
  static const darkAccent = Color(0xffd58a6b);
  static const darkText = Color(0xfff2f1e9);
  static const darkSecondaryText = Color(0xffb4bdb4);
  static const darkMuted = Color(0xff89968c);
  static const darkBorder = Color(0xff3c4b42);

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
