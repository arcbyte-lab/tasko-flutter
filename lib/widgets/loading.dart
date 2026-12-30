import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// One grey block of a loading skeleton (v2-B5). [width] null fills the row.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = 6,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: AppColors.of(context).surfaceRaised,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

/// A list on its way (the hi-fi's `… ! loading`): its count, then rows.
class RowsSkeleton extends StatelessWidget {
  const RowsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    Widget bar(double width, [double height = 10]) =>
        SkeletonBox(width: width, height: height, radius: 100);
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(15, 14, 15, 0),
      children: [
        Align(alignment: Alignment.centerLeft, child: bar(190, 12)),
        const SizedBox(height: 11),
        for (var i = 0; i < 5; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 13),
            child: Row(
              children: [
                bar(16, 16),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [bar(150, 12), bar(104)],
                  ),
                ),
                bar(34, 12),
                const SizedBox(width: 12),
                bar(20, 20),
              ],
            ),
          ),
      ],
    );
  }
}

/// Nothing to list (the hi-fi's `… ! empty` and `… ! no-match`): an inbox,
/// [text], and what to do about it.
class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key, this.hint});

  final String text;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.inbox_outlined, size: 36, color: c.textFaint),
        const SizedBox(height: 12),
        Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: c.textMuted,
          ),
        ),
        if (hint case final hint?) ...[
          const SizedBox(height: 4),
          Text(
            hint,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: c.textMuted),
          ),
        ],
      ],
    );
  }
}

/// [EmptyNote] in the middle of what is left of a page. It scrolls, for when
/// the keyboard leaves little.
class EmptyPage extends StatelessWidget {
  const EmptyPage(this.text, {super.key, this.hint});

  final String text;
  final String? hint;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 60),
      child: EmptyNote(text, hint: hint),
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
