import 'package:flutter/material.dart';

/// The v2 colour tokens: collection "tasko" (modes dark and light) on the
/// Color guide page of tasko-figcraft.figcraft, plus the palette's
/// brand/orange. Generated from FigCraft's variable export; when the
/// colour guide changes, export again rather than editing a hex by hand.
/// Read them with [AppColors.of].
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.brand,
    required this.actionDanger,
    required this.actionDangerDisabled,
    required this.actionDangerPressed,
    required this.actionPrimary,
    required this.actionPrimaryDisabled,
    required this.actionPrimaryPressed,
    required this.borderDefault,
    required this.iconDefault,
    required this.surfaceBase,
    required this.surfacePure,
    required this.surfaceRaised,
    required this.surfaceRaisedPressed,
    required this.textDefault,
    required this.textDisabled,
    required this.textFaint,
    required this.textMuted,
    required this.textOnColor,
    required this.textStrong,
    required this.textSubtle,
    required this.tintAmberBg,
    required this.tintAmberBorder,
    required this.tintAmberText,
    required this.tintBlueBg,
    required this.tintBlueBorder,
    required this.tintBlueText,
    required this.tintEmeraldBg,
    required this.tintEmeraldBorder,
    required this.tintEmeraldText,
    required this.tintOrangeBg,
    required this.tintOrangeBorder,
    required this.tintOrangeText,
    required this.tintRedBg,
    required this.tintRedBorder,
    required this.tintRedText,
    required this.tintRoseBg,
    required this.tintRoseBorder,
    required this.tintRoseText,
    required this.tintSlateBg,
    required this.tintSlateBorder,
    required this.tintSlateText,
  });

  /// `palette brand/orange`
  final Color brand;

  /// `action/danger`
  final Color actionDanger;

  /// `action/danger-disabled`
  final Color actionDangerDisabled;

  /// `action/danger-pressed`
  final Color actionDangerPressed;

  /// `action/primary`
  final Color actionPrimary;

  /// `action/primary-disabled`
  final Color actionPrimaryDisabled;

  /// `action/primary-pressed`
  final Color actionPrimaryPressed;

  /// `border/default`
  final Color borderDefault;

  /// `icon/default`
  final Color iconDefault;

  /// `surface/base`
  final Color surfaceBase;

  /// `surface/pure`
  final Color surfacePure;

  /// `surface/raised`
  final Color surfaceRaised;

  /// `surface/raised-pressed`
  final Color surfaceRaisedPressed;

  /// `text/default`
  final Color textDefault;

  /// `text/disabled`
  final Color textDisabled;

  /// `text/faint`
  final Color textFaint;

  /// `text/muted`
  final Color textMuted;

  /// `text/on-color`
  final Color textOnColor;

  /// `text/strong`
  final Color textStrong;

  /// `text/subtle`
  final Color textSubtle;

  /// `tint/amber/bg`
  final Color tintAmberBg;

  /// `tint/amber/border`
  final Color tintAmberBorder;

  /// `tint/amber/text`
  final Color tintAmberText;

  /// `tint/blue/bg`
  final Color tintBlueBg;

  /// `tint/blue/border`
  final Color tintBlueBorder;

  /// `tint/blue/text`
  final Color tintBlueText;

  /// `tint/emerald/bg`
  final Color tintEmeraldBg;

  /// `tint/emerald/border`
  final Color tintEmeraldBorder;

  /// `tint/emerald/text`
  final Color tintEmeraldText;

  /// `tint/orange/bg`
  final Color tintOrangeBg;

  /// `tint/orange/border`
  final Color tintOrangeBorder;

  /// `tint/orange/text`
  final Color tintOrangeText;

  /// `tint/red/bg`
  final Color tintRedBg;

  /// `tint/red/border`
  final Color tintRedBorder;

  /// `tint/red/text`
  final Color tintRedText;

  /// `tint/rose/bg`
  final Color tintRoseBg;

  /// `tint/rose/border`
  final Color tintRoseBorder;

  /// `tint/rose/text`
  final Color tintRoseText;

  /// `tint/slate/bg`
  final Color tintSlateBg;

  /// `tint/slate/border`
  final Color tintSlateBorder;

  /// `tint/slate/text`
  final Color tintSlateText;

  static const dark = AppColors(
    brand: Color(0xFFFE5900),
    actionDanger: Color(0xFFEF4444),
    actionDangerDisabled: Color(0x66EF4444),
    actionDangerPressed: Color(0xFFBF3636),
    actionPrimary: Color(0xFF2563EB),
    actionPrimaryDisabled: Color(0x662563EB),
    actionPrimaryPressed: Color(0xFF1E4FBC),
    borderDefault: Color(0xFF262626),
    iconDefault: Color(0xFFFFFFFF),
    surfaceBase: Color(0xFF131313),
    surfacePure: Color(0xFF000000),
    surfaceRaised: Color(0xFF262626),
    surfaceRaisedPressed: Color(0xFF404040),
    textDefault: Color(0xFFE5E5E5),
    textDisabled: Color(0x66FFFFFF),
    textFaint: Color(0xFF404040),
    textMuted: Color(0xFFA3A3A3),
    textOnColor: Color(0xFFFFFFFF),
    textStrong: Color(0xFFFFFFFF),
    textSubtle: Color(0xFF808080),
    tintAmberBg: Color(0x26F59E0B),
    tintAmberBorder: Color(0x4DF59E0B),
    tintAmberText: Color(0xFFFBBF24),
    tintBlueBg: Color(0x263B82F6),
    tintBlueBorder: Color(0x4D3B82F6),
    tintBlueText: Color(0xFF60A5FA),
    tintEmeraldBg: Color(0x2610B981),
    tintEmeraldBorder: Color(0x4D10B981),
    tintEmeraldText: Color(0xFF34D399),
    tintOrangeBg: Color(0x26F97316),
    tintOrangeBorder: Color(0x4DF97316),
    tintOrangeText: Color(0xFFFB923C),
    tintRedBg: Color(0x26EF4444),
    tintRedBorder: Color(0x4DEF4444),
    tintRedText: Color(0xFFF87171),
    tintRoseBg: Color(0x26F43F5E),
    tintRoseBorder: Color(0x4DF43F5E),
    tintRoseText: Color(0xFFFB7185),
    tintSlateBg: Color(0x2664748B),
    tintSlateBorder: Color(0x4D64748B),
    tintSlateText: Color(0xFF94A3B8),
  );

  static const light = AppColors(
    brand: Color(0xFFFE5900),
    actionDanger: Color(0xFFEF4444),
    actionDangerDisabled: Color(0x66EF4444),
    actionDangerPressed: Color(0xFFBF3636),
    actionPrimary: Color(0xFF2563EB),
    actionPrimaryDisabled: Color(0x662563EB),
    actionPrimaryPressed: Color(0xFF1E4FBC),
    borderDefault: Color(0xFFE5E7EB),
    iconDefault: Color(0xFF6B7280),
    surfaceBase: Color(0xFFFAFAFA),
    surfacePure: Color(0xFFFFFFFF),
    surfaceRaised: Color(0xFFF3F4F6),
    surfaceRaisedPressed: Color(0xFFC2C3C5),
    textDefault: Color(0xFF333333),
    textDisabled: Color(0x66333333),
    textFaint: Color(0xFFD1D5DB),
    textMuted: Color(0xFF6B7280),
    textOnColor: Color(0xFFFFFFFF),
    textStrong: Color(0xFF333333),
    textSubtle: Color(0xFF9CA3AF),
    tintAmberBg: Color(0x1AF59E0B),
    tintAmberBorder: Color(0x4DF59E0B),
    tintAmberText: Color(0xFF92400E),
    tintBlueBg: Color(0x1A3B82F6),
    tintBlueBorder: Color(0x4D3B82F6),
    tintBlueText: Color(0xFF1D4ED8),
    tintEmeraldBg: Color(0x1A10B981),
    tintEmeraldBorder: Color(0x4D10B981),
    tintEmeraldText: Color(0xFF047857),
    tintOrangeBg: Color(0x1AF97316),
    tintOrangeBorder: Color(0x4DF97316),
    tintOrangeText: Color(0xFF92400E),
    tintRedBg: Color(0x1AEF4444),
    tintRedBorder: Color(0x4DEF4444),
    tintRedText: Color(0xFFB91C1C),
    tintRoseBg: Color(0x1AF43F5E),
    tintRoseBorder: Color(0x4DF43F5E),
    tintRoseText: Color(0xFFBE123C),
    tintSlateBg: Color(0x1A64748B),
    tintSlateBorder: Color(0x4D64748B),
    tintSlateText: Color(0xFF475569),
  );

  /// Every token by its FigCraft name (collection `palette` for brand,
  /// `tasko` for the rest), for the check against `fixtures/tokens.json`.
  Map<String, Color> get tokens => {
    'brand/orange': brand,
    'action/danger': actionDanger,
    'action/danger-disabled': actionDangerDisabled,
    'action/danger-pressed': actionDangerPressed,
    'action/primary': actionPrimary,
    'action/primary-disabled': actionPrimaryDisabled,
    'action/primary-pressed': actionPrimaryPressed,
    'border/default': borderDefault,
    'icon/default': iconDefault,
    'surface/base': surfaceBase,
    'surface/pure': surfacePure,
    'surface/raised': surfaceRaised,
    'surface/raised-pressed': surfaceRaisedPressed,
    'text/default': textDefault,
    'text/disabled': textDisabled,
    'text/faint': textFaint,
    'text/muted': textMuted,
    'text/on-color': textOnColor,
    'text/strong': textStrong,
    'text/subtle': textSubtle,
    'tint/amber/bg': tintAmberBg,
    'tint/amber/border': tintAmberBorder,
    'tint/amber/text': tintAmberText,
    'tint/blue/bg': tintBlueBg,
    'tint/blue/border': tintBlueBorder,
    'tint/blue/text': tintBlueText,
    'tint/emerald/bg': tintEmeraldBg,
    'tint/emerald/border': tintEmeraldBorder,
    'tint/emerald/text': tintEmeraldText,
    'tint/orange/bg': tintOrangeBg,
    'tint/orange/border': tintOrangeBorder,
    'tint/orange/text': tintOrangeText,
    'tint/red/bg': tintRedBg,
    'tint/red/border': tintRedBorder,
    'tint/red/text': tintRedText,
    'tint/rose/bg': tintRoseBg,
    'tint/rose/border': tintRoseBorder,
    'tint/rose/text': tintRoseText,
    'tint/slate/bg': tintSlateBg,
    'tint/slate/border': tintSlateBorder,
    'tint/slate/text': tintSlateText,
  };

  static AppColors of(BuildContext context) =>
      Theme.of(context).extension<AppColors>()!;

  // ponytail: no per-field copyWith; nothing overrides one token. Add the
  // fields when something does.
  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    return AppColors(
      brand: Color.lerp(brand, other.brand, t)!,
      actionDanger: Color.lerp(actionDanger, other.actionDanger, t)!,
      actionDangerDisabled: Color.lerp(
        actionDangerDisabled,
        other.actionDangerDisabled,
        t,
      )!,
      actionDangerPressed: Color.lerp(
        actionDangerPressed,
        other.actionDangerPressed,
        t,
      )!,
      actionPrimary: Color.lerp(actionPrimary, other.actionPrimary, t)!,
      actionPrimaryDisabled: Color.lerp(
        actionPrimaryDisabled,
        other.actionPrimaryDisabled,
        t,
      )!,
      actionPrimaryPressed: Color.lerp(
        actionPrimaryPressed,
        other.actionPrimaryPressed,
        t,
      )!,
      borderDefault: Color.lerp(borderDefault, other.borderDefault, t)!,
      iconDefault: Color.lerp(iconDefault, other.iconDefault, t)!,
      surfaceBase: Color.lerp(surfaceBase, other.surfaceBase, t)!,
      surfacePure: Color.lerp(surfacePure, other.surfacePure, t)!,
      surfaceRaised: Color.lerp(surfaceRaised, other.surfaceRaised, t)!,
      surfaceRaisedPressed: Color.lerp(
        surfaceRaisedPressed,
        other.surfaceRaisedPressed,
        t,
      )!,
      textDefault: Color.lerp(textDefault, other.textDefault, t)!,
      textDisabled: Color.lerp(textDisabled, other.textDisabled, t)!,
      textFaint: Color.lerp(textFaint, other.textFaint, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      textOnColor: Color.lerp(textOnColor, other.textOnColor, t)!,
      textStrong: Color.lerp(textStrong, other.textStrong, t)!,
      textSubtle: Color.lerp(textSubtle, other.textSubtle, t)!,
      tintAmberBg: Color.lerp(tintAmberBg, other.tintAmberBg, t)!,
      tintAmberBorder: Color.lerp(tintAmberBorder, other.tintAmberBorder, t)!,
      tintAmberText: Color.lerp(tintAmberText, other.tintAmberText, t)!,
      tintBlueBg: Color.lerp(tintBlueBg, other.tintBlueBg, t)!,
      tintBlueBorder: Color.lerp(tintBlueBorder, other.tintBlueBorder, t)!,
      tintBlueText: Color.lerp(tintBlueText, other.tintBlueText, t)!,
      tintEmeraldBg: Color.lerp(tintEmeraldBg, other.tintEmeraldBg, t)!,
      tintEmeraldBorder: Color.lerp(
        tintEmeraldBorder,
        other.tintEmeraldBorder,
        t,
      )!,
      tintEmeraldText: Color.lerp(tintEmeraldText, other.tintEmeraldText, t)!,
      tintOrangeBg: Color.lerp(tintOrangeBg, other.tintOrangeBg, t)!,
      tintOrangeBorder: Color.lerp(
        tintOrangeBorder,
        other.tintOrangeBorder,
        t,
      )!,
      tintOrangeText: Color.lerp(tintOrangeText, other.tintOrangeText, t)!,
      tintRedBg: Color.lerp(tintRedBg, other.tintRedBg, t)!,
      tintRedBorder: Color.lerp(tintRedBorder, other.tintRedBorder, t)!,
      tintRedText: Color.lerp(tintRedText, other.tintRedText, t)!,
      tintRoseBg: Color.lerp(tintRoseBg, other.tintRoseBg, t)!,
      tintRoseBorder: Color.lerp(tintRoseBorder, other.tintRoseBorder, t)!,
      tintRoseText: Color.lerp(tintRoseText, other.tintRoseText, t)!,
      tintSlateBg: Color.lerp(tintSlateBg, other.tintSlateBg, t)!,
      tintSlateBorder: Color.lerp(tintSlateBorder, other.tintSlateBorder, t)!,
      tintSlateText: Color.lerp(tintSlateText, other.tintSlateText, t)!,
    );
  }
}
