import 'package:flutter/material.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart' show fontFamily;
import '../core/theme/appearance_cubit.dart';
import '../core/toast.dart';
import '../tasks/models.dart';
import '../auth/session_cubit.dart';
import '../tasks/home_cubit.dart';
import '../tasks/screens/home_view.dart' show ViewerLine, roleLabel;
import 'edit_profile_page.dart';
import 'profile_cubit.dart';
import '../tasks/tasks_api.dart';
import 'appearance_page.dart';
import 'change_password_page.dart';

/// My Account (v2-B14), frame `account ! main`: the viewer's name and role,
/// PROFILE (Edit profile, Change password), PREFERENCES (Appearance and its
/// choice) and Log out. The open page is UI state; the nav bar stays below
/// it, as drawn.
class AccountTab extends StatefulWidget {
  const AccountTab({
    super.key,
    required this.onLogOut,
    this.user,
    this.tabs = const [],
    this.unread = false,
    this.onNotifications,
  });

  /// For the bell on the pages under it.
  final bool unread;
  final VoidCallback? onNotifications;

  final VoidCallback onLogOut;

  /// The viewer, and their tabs for the role pill (0039: one division).
  final User? user;
  final List<TaskTab> tabs;

  @override
  State<AccountTab> createState() => _AccountTabState();
}

enum _Page { profile, appearance, password }

class _AccountTabState extends State<AccountTab> {
  _Page? _page;

  @override
  Widget build(BuildContext context) {
    if (_page case final page?) {
      void back() => setState(() => _page = null);
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (_, _) => back(),
        child: switch (page) {
          _Page.profile => BlocProvider(
            create: (_) => ProfileCubit(
              context.read<TasksApi>(),
              widget.user!,
              onSaved: (user) {
                context.read<SessionCubit>().userChanged(user);
                context.read<HomeCubit>().userChanged(user);
                back();
                showToast(context, 'Profile updated', up: aboveNavBar);
              },
              // The nav bar's avatar follows at once; the page stays.
              onPhotoChanged: (user) {
                context.read<SessionCubit>().userChanged(user);
                context.read<HomeCubit>().userChanged(user);
              },
            ),
            child: EditProfilePage(
              role: roleLabel(widget.tabs),
              onBack: back,
              unread: widget.unread,
              onNotifications: widget.onNotifications,
            ),
          ),
          _Page.appearance => AppearancePage(
            onBack: back,
            unread: widget.unread,
            onNotifications: widget.onNotifications,
          ),
          _Page.password => ChangePasswordPage(
            onChange: (current, next) async {
              await context.read<TasksApi>().changePassword(current, next);
              if (context.mounted) {
                showToast(context, 'Password updated', up: aboveNavBar);
              }
            },
            onBack: back,
            unread: widget.unread,
            onNotifications: widget.onNotifications,
          ),
        },
      );
    }
    final c = AppColors.of(context);
    final user = widget.user;
    final theme = switch (context.watch<AppearanceCubit>().state) {
      ThemeMode.system => 'System',
      ThemeMode.dark => 'Dark',
      ThemeMode.light => 'Light',
    };
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: c.textMuted,
        ),
      ),
    );
    Widget card(List<Widget> rows) => Material(
      color: c.surfaceRaised,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(children: rows),
      ),
    );
    return ColoredBox(
      color: c.surfaceBase,
      child: SafeArea(
        bottom: false,
        // The hi-fi's own spacing, not Material's wider one.
        child: DefaultTextStyle(
          style: const TextStyle(fontFamily: fontFamily),
          child: ListView(
            // Frame `account ! main`: an empty actions strip (60), then the
            // context strip's 18 above the title.
            padding: const EdgeInsets.fromLTRB(15, 78, 15, 24),
            children: [
              Text(
                'My Account',
                style: TextStyle(
                  fontSize: 28,
                  // The frame's title box: 36 tall.
                  height: 36 / 28,
                  fontWeight: FontWeight.w500,
                  letterSpacing: -1,
                  color: c.textStrong,
                ),
              ),
              if (user != null) ViewerLine(user: user, tabs: widget.tabs),
              const SizedBox(height: 28),
              label('PROFILE'),
              card([
                _Row(
                  icon: Icons.person_outline,
                  label: 'Edit profile',
                  onTap: user == null
                      ? null
                      : () => setState(() => _page = _Page.profile),
                ),
                _Row(
                  icon: Icons.lock_outline,
                  label: 'Change password',
                  onTap: () => setState(() => _page = _Page.password),
                ),
              ]),
              const SizedBox(height: 20),
              label('PREFERENCES'),
              card([
                _Row(
                  icon: Icons.dark_mode_outlined,
                  label: 'Appearance',
                  value: theme,
                  onTap: () => setState(() => _page = _Page.appearance),
                ),
              ]),
              const SizedBox(height: 20),
              card([
                _Row(
                  icon: Icons.logout,
                  label: 'Log out',
                  danger: true,
                  onTap: widget.onLogOut,
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row of the frame's cards: an icon, the label, an optional value, and a
/// chevron where it opens a page. Log out is red and has no chevron.
class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.label,
    this.value,
    this.danger = false,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String? value;
  final bool danger;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(
              icon,
              size: 24,
              color: danger ? c.actionDanger : c.iconDefault,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: danger ? c.actionDanger : c.textStrong,
                ),
              ),
            ),
            if (value case final v?) ...[
              const SizedBox(width: 12),
              Text(v, style: TextStyle(fontSize: 13, color: c.textMuted)),
            ],
            if (!danger) ...[
              const SizedBox(width: 12),
              Icon(Icons.chevron_right, size: 24, color: c.textSubtle),
            ],
          ],
        ),
      ),
    );
  }
}
