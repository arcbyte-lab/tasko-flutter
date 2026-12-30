import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../account/account_tab.dart';
import '../tasks/home_cubit.dart';
import '../tasks/screens/discussion_screen.dart';
import '../tasks/screens/home_panel.dart';
import '../tasks/screens/media_screen.dart';
import '../tasks/screens/recurring_screen.dart';
import '../tasks/screens/shared_panel.dart';
import 'nav_bar.dart';

/// The v2 app shell (B32): one page per tab under the nav bar. Home opens
/// first. Only the open tab is built, so Discussion reloads each time it
/// opens; Home's state lives in [HomeCubit], above the shell.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.onLogOut, this.link});

  final VoidCallback onLogOut;

  /// The read-only link to show in Home's place (v2-B51); null shows Home.
  final ValueNotifier<String?>? link;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  // UI state: the open tab.
  var _tab = NavTab.home;

  @override
  void initState() {
    super.initState();
    widget.link?.addListener(_linkChanged);
  }

  @override
  void dispose() {
    widget.link?.removeListener(_linkChanged);
    super.dispose();
  }

  /// A link was opened, over whatever was on screen, or closed.
  void _linkChanged() {
    if (widget.link!.value != null) {
      Navigator.of(context).popUntil((r) => r.isFirst);
      _tab = NavTab.home;
    }
    setState(() {});
  }

  void _home() {
    if (mounted) setState(() => _tab = NavTab.home);
  }

  @override
  Widget build(BuildContext context) {
    final link = widget.link?.value;
    final user = context.select((HomeCubit c) => c.state.user);
    final tabs = context.select((HomeCubit c) => c.state.tabs);
    final unreadChats = context.select(
      (HomeCubit c) => c.state.chatsUnread > 0,
    );
    // Read here: the Scaffold takes it away from the tab it resizes.
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      body: switch (_tab) {
        NavTab.home when link != null => SharedPanel(
          key: ValueKey(link),
          code: link,
          onHome: () => widget.link!.value = null,
          keyboardOpen: keyboardOpen,
        ),
        NavTab.home => HomePanel(keyboardOpen: keyboardOpen),
        NavTab.discussion => DiscussionTab(onHome: _home),
        NavTab.media => MediaTab(onHome: _home),
        NavTab.account => AccountTab(
          onLogOut: widget.onLogOut,
          user: user,
          tabs: tabs,
          unread: context.select((HomeCubit c) => c.state.unread > 0),
          onNotifications: () async {
            // A project's row leads to Home, which now shows it.
            if (await openNotifications(context)) _home();
          },
        ),
        NavTab.recurring => RecurringTab(onHome: _home),
      },
      bottomNavigationBar: NavBar(
        active: _tab,
        initial: user?.name.characters.firstOrNull?.toUpperCase() ?? '',
        photo: user?.avatar,
        unreadChats: unreadChats,
        onSelect: (tab) {
          widget.link?.value = null;
          setState(() => _tab = tab);
        },
      ),
    );
  }
}
