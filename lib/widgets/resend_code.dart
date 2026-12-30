import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// Under the field for an emailed code: "Resend code in 60 s", then "Resend
/// code" to tap. A null [onResend] keeps it from being tapped.
class ResendCode extends StatelessWidget {
  const ResendCode({super.key, required this.seconds, required this.onResend});

  final int seconds;
  final VoidCallback? onResend;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    if (seconds > 0) {
      return Text(
        'Resend code in $seconds s',
        style: TextStyle(fontSize: 12, color: c.textMuted),
      );
    }
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onResend,
        child: Text(
          'Resend code',
          style: TextStyle(fontSize: 12, color: c.tintBlueText),
        ),
      ),
    );
  }
}
