import 'package:flutter/material.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/appearance_cubit.dart';
import 'account_page.dart';

/// Appearance (B34), frame `account ! appearence-setting-page`: System, Dark
/// or Light, with a check on the chosen one. A tap applies it at once (B31).
class AppearancePage extends StatelessWidget {
  const AppearancePage({
    super.key,
    required this.onBack,
    this.unread = false,
    this.onNotifications,
  });

  final bool unread;
  final VoidCallback? onNotifications;

  /// Back to the account tab.
  final VoidCallback onBack;

  static const _options = [
    (ThemeMode.system, 'System', "Follows your phone's setting"),
    (ThemeMode.dark, 'Dark', 'Light text on a dark background'),
    (ThemeMode.light, 'Light', 'Dark text on a light background'),
  ];

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final chosen = context.watch<AppearanceCubit>().state;
    final small = TextStyle(fontSize: 12, color: c.textSubtle);
    return AccountPage(
      title: 'Appearance',
      onBack: onBack,
      unread: unread,
      onNotifications: onNotifications,
      children: [
        Text(
          'THEME',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: c.textMuted,
          ),
        ),
        const SizedBox(height: 8),
        Material(
          color: c.surfaceRaised,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (final (mode, label, hint) in _options)
                  InkWell(
                    // A failed save throws to the app's toast (B31).
                    onTap: () => context.read<AppearanceCubit>().choose(mode),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  label,
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w500,
                                    color: c.textStrong,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  hint,
                                  // The subtle grey is too faint on a card.
                                  style: small.copyWith(color: c.textMuted),
                                ),
                              ],
                            ),
                          ),
                          if (mode == chosen)
                            Icon(
                              Icons.check,
                              size: 24,
                              color: c.actionPrimary,
                              semanticLabel: 'chosen',
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text('Changes apply right away.', style: small),
      ],
    );
  }
}
