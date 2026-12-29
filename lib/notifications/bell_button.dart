import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../widgets/round_button.dart';

/// The bell in a top bar (`button ! notification`), with a red dot while
/// something is unread.
class BellButton extends StatelessWidget {
  const BellButton({super.key, required this.unread, required this.onTap});

  final bool unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return RoundButton(
      size: const Size(36, 28),
      tooltip: unread ? 'Notifications, unread' : 'Notifications',
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(Icons.notifications_none, size: 22, color: c.iconDefault),
          if (unread)
            Positioned(
              right: 1,
              top: 1,
              child: Container(
                key: const Key('bell-dot'),
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: c.actionDanger,
                  shape: BoxShape.circle,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
