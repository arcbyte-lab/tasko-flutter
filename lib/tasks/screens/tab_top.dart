import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../home_cubit.dart';
import 'home_panel.dart';
import 'home_view.dart';

/// The top of Recurring, Discussion and Media: Home's bell and create button
/// (v2-B54), then the title. [onHome] opens Home, for what is shown there: a
/// new project, or the one a notification is about.
class TabTop extends StatelessWidget {
  const TabTop({
    super.key,
    required this.title,
    required this.onHome,
    this.line,
    this.onCreated,
  });

  final String title;
  final VoidCallback onHome;

  /// Under the title.
  final Widget? line;

  /// A task or a recurring task may have been made.
  final VoidCallback? onCreated;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<HomeCubit>().state;
    return HomeTitle(
      title: title,
      state: state,
      line: line ?? const SizedBox.shrink(),
      unread: state.unread > 0,
      onNotifications: () async {
        if (await openNotifications(context)) onHome();
      },
      // Who may make what is known once Home has loaded.
      createActions: state.user == null
          ? const []
          : createActions(
              context,
              state,
              onProject: onHome,
              onCreated: onCreated,
            ),
    );
  }
}
