import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart' show fontFamily;

/// The hi-fi's full-width buttons: blue for the main action, grey with a
/// border beside it, and red on grey for what takes something away ([danger]).
/// Off, each is grey with muted text. [color] is a status's own fill.
class PillButton extends StatelessWidget {
  const PillButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.secondary = false,
    this.danger = false,
    this.icon,
    this.color,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool secondary;
  final bool danger;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final grey = secondary || danger;
    return FilledButton.icon(
      onPressed: onPressed,
      icon: icon == null ? null : Icon(icon, size: 18),
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(44),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const StadiumBorder(),
        side: grey ? BorderSide(color: c.borderDefault) : null,
        backgroundColor: grey ? c.surfaceRaised : color ?? c.actionPrimary,
        foregroundColor: danger
            ? c.tintRedText
            : secondary
            ? c.textStrong
            : c.textOnColor,
        disabledBackgroundColor: c.surfaceRaised,
        disabledForegroundColor: c.textMuted,
        textStyle: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
      ),
      label: Text(label),
    );
  }
}

/// Cancel and the main action side by side, as under every form.
class PillButtons extends StatelessWidget {
  const PillButtons({
    super.key,
    required this.onCancel,
    this.cancel = 'Cancel',
    required this.label,
    required this.onPressed,
    this.danger = false,
  });

  final VoidCallback onCancel;
  final String cancel;
  final String label;
  final VoidCallback? onPressed;
  final bool danger;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 12,
    children: [
      Expanded(child: PillButton(cancel, onPressed: onCancel, secondary: true)),
      Expanded(
        child: PillButton(label, onPressed: onPressed, danger: danger),
      ),
    ],
  );
}
