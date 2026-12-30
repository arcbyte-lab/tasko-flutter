import 'package:flutter/material.dart';

import 'app_colors.dart';

/// v2 themes (B30): every colour comes from [AppColors].
final ThemeData darkTheme = _v2Theme(Brightness.dark, AppColors.dark);
final ThemeData lightTheme = _v2Theme(Brightness.light, AppColors.light);

ThemeData _v2Theme(Brightness brightness, AppColors c) => ThemeData(
  useMaterial3: true,
  brightness: brightness,
  fontFamily: fontFamily,
  extensions: [c],
  scaffoldBackgroundColor: c.surfaceBase,
  colorScheme: ColorScheme(
    brightness: brightness,
    primary: c.actionPrimary,
    onPrimary: c.textOnColor,
    secondary: c.brand,
    onSecondary: c.textOnColor,
    error: c.actionDanger,
    onError: c.textOnColor,
    surface: c.surfaceBase,
    onSurface: c.textDefault,
    onSurfaceVariant: c.textMuted,
    surfaceContainer: c.surfaceRaised,
    outline: c.borderDefault,
    outlineVariant: c.borderDefault,
  ),
  dividerTheme: DividerThemeData(
    color: c.borderDefault,
    thickness: 1,
    space: 1,
  ),
  iconTheme: IconThemeData(color: c.iconDefault),
  bottomSheetTheme: BottomSheetThemeData(
    dragHandleColor: c.textFaint,
    dragHandleSize: const Size(36, 4),
    modalBarrierColor: const Color(0x99000000),
  ),
  // The button blue is too dark to read as text on dark.
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(foregroundColor: c.tintBlueText),
  ),
);

/// Space Grotesk for all text (owner, 2026-11-10), the font of the pen file.
const fontFamily = 'SpaceGrotesk';
