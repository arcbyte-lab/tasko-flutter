import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart' show fontFamily;
import '../notifications/bell_button.dart';
import '../widgets/back_pill.dart';

/// What the pages under My Account share: the back pill and the bell, the
/// title, the body, and buttons that stay at the bottom.
class AccountPage extends StatelessWidget {
  const AccountPage({
    super.key,
    required this.title,
    required this.children,
    this.onBack,
    this.unread = false,
    this.onNotifications,
    this.footer,
  });

  final String title;
  final List<Widget> children;

  /// Null: no way back (the forced password change).
  final VoidCallback? onBack;
  final bool unread;

  /// Null hides the bell.
  final VoidCallback? onNotifications;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.surfaceBase,
      body: SafeArea(
        // The hi-fi's own spacing: Material's default text style sets letters
        // and lines wider.
        child: DefaultTextStyle(
          style: const TextStyle(fontFamily: fontFamily),
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  // Frame: the back pill 13 into the actions strip, the title
                  // at 78, the body at 160.
                  padding: const EdgeInsets.fromLTRB(15, 13, 15, 24),
                  children: [
                    SizedBox(
                      height: 28,
                      child: Row(
                        children: [
                          if (onBack case final back?) BackPill(back),
                          const Spacer(),
                          if (onNotifications case final open?)
                            BellButton(unread: unread, onTap: open),
                        ],
                      ),
                    ),
                    const SizedBox(height: 37),
                    Semantics(
                      header: true,
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 28,
                          height: 36 / 28,
                          letterSpacing: -1,
                          fontWeight: FontWeight.w500,
                          color: c.textStrong,
                        ),
                      ),
                    ),
                    const SizedBox(height: 46),
                    ...children,
                  ],
                ),
              ),
              if (footer case final f?)
                Padding(
                  padding: const EdgeInsets.fromLTRB(15, 8, 15, 12),
                  child: f,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
