import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart' show fontFamily;

/// The hi-fi's full-width buttons: blue for the main action, grey with a
/// border beside it. Off, either is grey with muted text.
class PillButton extends StatelessWidget {
  const PillButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.secondary = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool secondary;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(44),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const StadiumBorder(),
        side: secondary ? BorderSide(color: c.borderDefault) : null,
        backgroundColor: secondary ? c.surfaceRaised : c.actionPrimary,
        foregroundColor: secondary ? c.textStrong : c.textOnColor,
        disabledBackgroundColor: c.surfaceRaised,
        disabledForegroundColor: c.textMuted,
        textStyle: const TextStyle(
          fontFamily: fontFamily,
          fontSize: 15,
          fontWeight: FontWeight.w500,
        ),
      ),
      child: Text(label),
    );
  }
}

/// Cancel and the main action side by side, as under every form.
class PillButtons extends StatelessWidget {
  const PillButtons({
    super.key,
    required this.onCancel,
    required this.label,
    required this.onPressed,
  });

  final VoidCallback onCancel;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 12,
    children: [
      Expanded(
        child: PillButton('Cancel', onPressed: onCancel, secondary: true),
      ),
      Expanded(child: PillButton(label, onPressed: onPressed)),
    ],
  );
}
