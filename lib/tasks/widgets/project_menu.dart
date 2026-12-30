import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// One item of a project's actions menu. [danger] draws it red.
typedef ProjectAction = ({
  IconData icon,
  String label,
  bool danger,
  VoidCallback onTap,
});

/// The actions menu of a held project chip (B40, frame `home !
/// project-on-hold ! actions-menu`): the screen dims, the chip stays lit
/// where it was, and the menu opens under it. A tap outside closes it.
Future<void> showProjectMenu(
  BuildContext context, {
  required Rect chip,
  required String label,
  required List<ProjectAction> actions,
}) async {
  final picked = await showGeneralDialog<ProjectAction>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close menu',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 150),
    pageBuilder: (context, _, _) {
      final c = AppColors.of(context);
      const width = 226.0;
      final screen = MediaQuery.sizeOf(context);
      final left = math.min(chip.left, screen.width - 15 - width);
      return Stack(
        children: [
          // The held chip, lit above the dim.
          Positioned.fromRect(
            rect: chip,
            child: IgnorePointer(
              // A Material, for the app's font: nothing else is above it here.
              child: Material(
                color: c.surfaceRaisedPressed,
                shape: const StadiumBorder(),
                child: Center(
                  child: Text(
                    label,
                    style: TextStyle(fontSize: 12, color: c.textStrong),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: left,
            top: chip.bottom + 8,
            width: width,
            child: Material(
              color: c.surfaceRaised,
              elevation: 4,
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final a in actions)
                      InkWell(
                        borderRadius: BorderRadius.circular(100),
                        onTap: () => Navigator.of(context).pop(a),
                        child: SizedBox(
                          height: 40,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Row(
                              children: [
                                Icon(
                                  a.icon,
                                  size: 20,
                                  color: a.danger
                                      ? c.actionDanger
                                      : c.iconDefault,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    a.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: a.danger
                                          ? c.actionDanger
                                          : c.textStrong,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
  picked?.onTap();
}
