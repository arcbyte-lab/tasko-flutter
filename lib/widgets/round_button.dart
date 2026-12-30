import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// A raised round icon button (v2-B5): the top bars' actions. [size] is
/// 36×28 (a pill). A null [onTap]
/// greys it out.
class RoundButton extends StatelessWidget {
  const RoundButton({
    super.key,
    required this.tooltip,
    required this.onTap,
    this.icon,
    this.child,
    this.size = const Size(36, 28),
    this.active = false,
  }) : assert(icon != null || child != null);

  /// The mode it opened is on (`quick ! edit` while editing): filled blue.
  final bool active;

  final String tooltip;
  final VoidCallback? onTap;
  final IconData? icon;

  /// Drawn instead of [icon] (a badge over the bell, the create ring).
  final Widget? child;
  final Size size;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? c.actionPrimary : c.surfaceRaised,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.fromSize(
            size: size,
            child: Center(
              child:
                  child ??
                  Icon(
                    icon,
                    size: 18,
                    color: active
                        ? c.textOnColor
                        : onTap == null
                        ? c.textDisabled
                        : c.iconDefault,
                  ),
            ),
          ),
        ),
      ),
    );
  }
}
