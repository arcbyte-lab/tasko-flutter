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

/// One item of a [MoreMenu]; [danger] draws it red, and a null [onTap] greys
/// it out.
typedef MoreAction = ({
  IconData icon,
  String label,
  bool danger,
  VoidCallback? onTap,
});

/// The "…" of a top bar, blue while its menu is open under it.
class MoreMenu extends StatelessWidget {
  const MoreMenu(this.actions, {super.key});

  final List<MoreAction> actions;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return MenuAnchor(
      alignmentOffset: const Offset(-124, 8),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(c.surfaceRaised),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(4)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
      ),
      menuChildren: [
        for (final a in actions)
          MenuItemButton(
            onPressed: a.onTap,
            style: ButtonStyle(
              minimumSize: const WidgetStatePropertyAll(Size(152, 40)),
              maximumSize: const WidgetStatePropertyAll(Size(152, 40)),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 8),
              ),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            leadingIcon: Icon(
              a.icon,
              size: 24,
              color: a.danger ? c.tintRedText : c.iconDefault,
            ),
            child: Text(
              a.label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: a.danger ? c.tintRedText : c.textStrong,
              ),
            ),
          ),
      ],
      builder: (context, menu, _) => RoundButton(
        icon: Icons.more_horiz,
        tooltip: 'More',
        active: menu.isOpen,
        onTap: () => menu.isOpen ? menu.close() : menu.open(),
      ),
    );
  }
}
