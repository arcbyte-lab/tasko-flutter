import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// One grey block of a loading skeleton (v2-B5). [width] null fills the row.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width, required this.height});

  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: AppColors.of(context).surfaceRaised,
      borderRadius: BorderRadius.circular(6),
    ),
  );
}

/// A failed load (v2-B5): what failed, in a red banner, and Retry.
class RetryBanner extends StatelessWidget {
  const RetryBanner({super.key, required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.fromLTRB(15, 8, 15, 0),
        padding: const EdgeInsets.fromLTRB(17, 12, 12, 12),
        decoration: BoxDecoration(
          color: c.tintRedBg,
          border: Border.all(color: c.tintRedBorder),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          spacing: 12,
          children: [
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0,
                  color: c.tintRedText,
                ),
              ),
            ),
            SmallPill('Retry', onTap: onRetry),
          ],
        ),
      ),
    );
  }
}

/// The hi-fi's small grey button: Retry, Load more.
class SmallPill extends StatelessWidget {
  const SmallPill(this.label, {super.key, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Semantics(
      button: true,
      child: Material(
        color: c.surfaceRaised,
        shape: StadiumBorder(side: BorderSide(color: c.borderDefault)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 9),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                height: 17 / 13,
                letterSpacing: 0,
                fontWeight: FontWeight.w500,
                color: c.textStrong,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
