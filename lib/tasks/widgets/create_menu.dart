import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

/// One item of the create menu.
typedef CreateAction = ({IconData icon, String label, VoidCallback onTap});

/// The top bar's create ring (B39, frame `overlay ! create-menu`): a blue
/// button in a ring. Tapping it opens [actions] in a card under it; the button
/// is darker while the menu is open, and a tap anywhere else closes it.
class CreateRing extends StatefulWidget {
  const CreateRing({super.key, required this.actions});

  final List<CreateAction> actions;

  @override
  State<CreateRing> createState() => _CreateRingState();
}

class _CreateRingState extends State<CreateRing> {
  var _open = false;

  Future<void> _show() async {
    final box = context.findRenderObject()! as RenderBox;
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final button = box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
    final c = AppColors.of(context);
    setState(() => _open = true);
    final picked = await showMenu<CreateAction>(
      context: context,
      // Under the ring, right edges aligned, as drawn.
      position: RelativeRect.fromRect(
        Rect.fromLTWH(button.right - 190, button.bottom + 9, 190, 0),
        Offset.zero & overlay.size,
      ),
      color: c.surfaceRaised,
      elevation: 4,
      menuPadding: const EdgeInsets.all(4),
      constraints: const BoxConstraints.tightFor(width: 190),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      items: [
        for (final a in widget.actions)
          PopupMenuItem(
            value: a,
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                Icon(a.icon, size: 24, color: c.iconDefault),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    a.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: c.textStrong,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
    if (!mounted) return;
    setState(() => _open = false);
    picked?.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: ShapeDecoration(
        shape: StadiumBorder(side: BorderSide(color: c.borderRing)),
      ),
      child: Tooltip(
        message: 'Create',
        child: Material(
          color: _open ? c.actionPrimaryPressed : c.actionPrimary,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.actions.isEmpty ? null : _show,
            child: SizedBox(
              width: 36,
              height: 28,
              child: Icon(
                Icons.add_box_outlined,
                size: 22,
                color: c.textOnColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
