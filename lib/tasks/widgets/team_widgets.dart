import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../widgets/user_avatar.dart';
import '../models.dart';

/// A project role as the frames write it.
String projectRoleLabel(String role) => switch (role) {
  'owner' => 'Owner',
  'person-in-charge' => 'PIC',
  'viewer' => 'Viewer',
  _ => 'Member',
};

/// `members ! role-pill`: the role, and a chevron when [onTap] can change it.
class RolePill extends StatelessWidget {
  const RolePill(this.role, {super.key, this.onTap});

  final String role;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Material(
      color: c.surfaceRaised,
      shape: StadiumBorder(side: BorderSide(color: c.borderDefault)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(12, 6, onTap == null ? 12 : 10, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                projectRoleLabel(role),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: c.textDefault,
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 6),
                Icon(Icons.expand_more, size: 16, color: c.textMuted),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// What [showRoleMenu] resolves to when Remove is picked.
const removeFromTeam = 'remove';

/// `members ! role-menu`: [roles] under the pill at [anchor], the current
/// one lit and ticked; Owner carries its hint (0023); Remove in red when [canRemove].
/// Resolves to the role picked, [removeFromTeam], or null.
Future<String?> showRoleMenu(
  BuildContext context, {
  required Rect anchor,
  required List<String> roles,
  required String current,
  bool canRemove = false,
}) {
  final c = AppColors.of(context);
  final screen = MediaQuery.sizeOf(context);
  PopupMenuItem<String> option(
    String value,
    String label, {
    String? hint,
    bool danger = false,
  }) => PopupMenuItem(
    value: value,
    height: 33,
    padding: EdgeInsets.zero,
    child: Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: value == current ? c.surfaceRaisedPressed : null,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: danger ? c.tintRedText : c.textStrong,
                  ),
                ),
              ),
              if (value == current)
                Icon(Icons.check, size: 16, color: c.tintBlueText),
            ],
          ),
          if (hint != null) ...[
            const SizedBox(height: 2),
            Text(hint, style: TextStyle(fontSize: 11, color: c.textMuted)),
          ],
        ],
      ),
    ),
  );
  return showMenu<String>(
    context: context,
    color: c.surfaceRaised,
    constraints: const BoxConstraints.tightFor(width: 160),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    position: RelativeRect.fromLTRB(
      anchor.right - 160,
      anchor.bottom + 4,
      screen.width - anchor.right,
      0,
    ),
    items: [
      for (final r in roles)
        option(
          r,
          projectRoleLabel(r),
          hint: r == 'owner'
              ? 'Hands over ownership. You become Member.'
              : null,
        ),
      if (canRemove) option(removeFromTeam, 'Remove', danger: true),
    ],
  );
}

/// A team or members-sheet row (`Component 1` in the frames): the avatar,
/// the name ("Me" for the viewer), a line under it (their division, or an
/// email when adding), then [trailing]. [selected] lights the row.
class TeamRow extends StatelessWidget {
  const TeamRow({
    super.key,
    required this.user,
    required this.subtitle,
    required this.isMe,
    this.selected = false,
    this.onTap,
    this.trailing = const [],
  });

  final User user;
  final String subtitle;
  final bool isMe;
  final bool selected;
  final VoidCallback? onTap;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Material(
      color: selected ? c.tintBlueBg : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
          child: Row(
            children: [
              UserAvatar(user, mine: isMe, size: 32, label: isMe ? 'Me' : null),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isMe ? 'Me' : user.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15, color: c.textDefault),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: c.textMuted),
                    ),
                  ],
                ),
              ),
              for (final t in trailing) ...[const SizedBox(width: 12), t],
            ],
          ),
        ),
      ),
    );
  }
}

/// The role of someone just picked, as PIC or Member: a new project's owner
/// is its creator, and a project is handed over from its team (0023).
class PickedRolePill extends StatelessWidget {
  const PickedRolePill(this.role, {super.key, required this.onRole});

  final String role;
  final ValueChanged<String> onRole;

  @override
  Widget build(BuildContext context) => RolePill(
    role,
    onTap: () async {
      final box = context.findRenderObject()! as RenderBox;
      final picked = await showRoleMenu(
        context,
        anchor: box.localToGlobal(Offset.zero) & box.size,
        roles: const ['person-in-charge', 'member'],
        current: role,
      );
      if (picked != null) onRole(picked);
    },
  );
}
