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
  // The button blue is too dark to read as text on dark.
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(foregroundColor: c.tintBlueText),
  ),
);

/// v1 light-theme tokens from modern-minimal.css, in the hex the hifi frames
/// use (arcbyte: ideas/tasko/hipster/hifi-mockup-tickets-for-pen-dev.md).
/// v1 screens read these until their v2 assembler ticket restyles them on
/// [AppColors]; delete this and [v1Theme] when the last one is gone.
abstract final class V1Colors {
  static const background = Color(0xFFFFFFFF);
  static const foreground = Color(0xFF333333);
  static const mutedForeground = Color(0xFF6B7280);
  static const muted = Color(0xFFF9FAFB);
  static const secondary = Color(0xFFF3F4F6);
  static const secondaryForeground = Color(0xFF4B5563);
  static const accent = Color(0xFFE0F2FE);
  static const accentForeground = Color(0xFF1E3A8A);
  static const primary = Color(0xFF2563EB);
  static const destructive = Color(0xFFEF4444);
  static const border = Color(0xFFE5E7EB);
  static const controlBorder = Color(0xFFD1D5DB);
  static const placeholder = Color(0xFF9CA3AF);
}

/// Space Grotesk for all text (owner, 2026-11-10), the font of the pen file.
const fontFamily = 'SpaceGrotesk';

/// Group labels: "WORKSPACES", "OVERDUE", "MONTHLY".
TextStyle groupLabelStyle({Color color = V1Colors.mutedForeground}) =>
    TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      letterSpacing: 0.5,
      color: color.withValues(alpha: 0.5),
    );

final ThemeData v1Theme = ThemeData(
  useMaterial3: true,
  fontFamily: fontFamily,
  // v2 parts drawn inside v1 screens (the nav bar) read these; the app swaps
  // in the tokens of the appearance just picked (main.dart's builder).
  extensions: const [AppColors.dark],
  scaffoldBackgroundColor: V1Colors.background,
  colorScheme: const ColorScheme.light(
    primary: V1Colors.primary,
    onPrimary: Colors.white,
    surface: V1Colors.background,
    onSurface: V1Colors.foreground,
    error: V1Colors.destructive,
    outline: V1Colors.border,
  ),
  dividerTheme: const DividerThemeData(
    color: V1Colors.border,
    thickness: 1,
    space: 1,
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    dragHandleColor: V1Colors.border,
    dragHandleSize: Size(36, 4),
    modalBarrierColor: Color(0x66000000), // scrim: black at 40%
  ),
  radioTheme: RadioThemeData(
    fillColor: WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.selected)
          ? V1Colors.primary
          : V1Colors.controlBorder,
    ),
  ),
  snackBarTheme: SnackBarThemeData(
    backgroundColor: V1Colors.foreground,
    contentTextStyle: const TextStyle(
      fontFamily: fontFamily,
      fontSize: 15,
      color: Colors.white,
    ),
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
  ),
);

/// A v1 screen on the v1 theme, with the v2 tokens of the appearance just
/// picked riding along for the v2 parts inside it. The app's base theme is v2
/// (v2-B4); each v1 screen wraps itself until its feature restyles it, and
/// this goes with the last one.
class V1Screen extends StatelessWidget {
  const V1Screen(this.child, {super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(
    data: v1Theme.copyWith(extensions: [AppColors.of(context)]),
    child: child,
  );
}
