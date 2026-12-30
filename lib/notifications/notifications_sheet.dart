import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart' show fontFamily;
import '../core/toast.dart';
import '../tasks/http_tasks_api.dart' show ApiException;
import '../tasks/models.dart';
import '../tasks/screens/task_detail_page.dart';
import '../tasks/task_rules.dart';
import '../tasks/tasks_api.dart';
import '../widgets/loading.dart';
import '../widgets/user_avatar.dart';
import 'notifications_cubit.dart';

/// Opens the notifications sheet over Home and its nav bar (0038, frame
/// `home ! notifications-sheet`). Completes when it closes, with the id of a
/// project whose row was tapped, for Home to show.
Future<int?> showNotificationsSheet(
  BuildContext context, {
  DateTime Function() now = DateTime.now,
}) {
  final api = context.read<TasksApi>();
  return showModalBottomSheet<int>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => BlocProvider(
      create: (_) => NotificationsCubit(api)..load(),
      child: NotificationsSheet(api: api, now: now()),
    ),
  );
}

/// Grabber, the title and "Mark all read", then the rows grouped TODAY,
/// YESTERDAY and by date, a page at a time; or Loading, nothing, or Retry.
class NotificationsSheet extends StatefulWidget {
  const NotificationsSheet({super.key, required this.api, required this.now});

  /// Passed in: the sheet's route sits outside Home's providers.
  final TasksApi api;
  final DateTime now;

  /// Rows per "Load more". The server sends its newest 100 (v2-B11).
  static const page = 10;

  @override
  State<NotificationsSheet> createState() => _NotificationsSheetState();
}

class _NotificationsSheetState extends State<NotificationsSheet> {
  var _shown = NotificationsSheet.page;

  /// A row opens what it is about (0038, v2-B9): the task's detail, or back
  /// to Home on the project's chip. A task the viewer lost says so.
  Future<void> _open(AppNotification n) async {
    final ({Task? task, int? projectId}) target;
    try {
      target = await context.read<NotificationsCubit>().open(n);
    } on ApiException {
      if (mounted) showToast(context, 'You can no longer open this task');
      return;
    }
    if (!mounted) return;
    if (target.task case final task?) {
      await openTaskDetail(
        context,
        api: widget.api,
        task: task,
        today: widget.now,
        from: 'NOTIFICATIONS',
      );
    } else if (target.projectId case final id?) {
      Navigator.of(context).pop(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final cubit = context.read<NotificationsCubit>();
    return BlocBuilder<NotificationsCubit, NotificationsState>(
      builder: (context, state) {
        final items = state.items;
        return Container(
          // As tall as what it shows, up to the frame's 766 of 930.
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.82,
          ),
          width: double.infinity,
          decoration: BoxDecoration(
            color: c.surfaceBase,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            border: Border(top: BorderSide(color: c.borderDefault)),
          ),
          child: SafeArea(
            top: false,
            child: DefaultTextStyle(
              style: const TextStyle(fontFamily: fontFamily),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 8, bottom: 16),
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: c.textFaint,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 15),
                    child: Row(
                      children: [
                        // Gives way first under large text sizes.
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              'Notifications',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 20,
                                letterSpacing: -1,
                                fontWeight: FontWeight.w600,
                                color: c.textStrong,
                              ),
                            ),
                          ),
                        ),
                        // Nothing to mark while loading or after a failure.
                        if (items != null) ...[
                          const SizedBox(width: 12),
                          _Link(
                            'Mark all read',
                            onTap: items.any((n) => n.unread)
                                ? cubit.markAllRead
                                : null,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (state.failed)
                    Padding(
                      padding: const EdgeInsets.only(top: 16, bottom: 24),
                      child: RetryBanner(
                        message: "Couldn't load notifications",
                        onRetry: cubit.load,
                      ),
                    )
                  else if (items == null)
                    _Message(
                      'Loading…',
                      icon: SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: c.textMuted,
                        ),
                      ),
                    )
                  else if (items.isEmpty)
                    _Message(
                      'No notifications',
                      icon: Icon(
                        Icons.notifications_none,
                        size: 24,
                        color: c.textMuted,
                      ),
                    )
                  else ...[
                    const SizedBox(height: 16),
                    Flexible(
                      child: _List(
                        rows: items.take(_shown).toList(),
                        now: widget.now,
                        onTap: _open,
                        onLoadMore: items.length > _shown
                            ? () => setState(
                                () => _shown += NotificationsSheet.page,
                              )
                            : null,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// An icon over a word, where the list would be.
class _Message extends StatelessWidget {
  const _Message(this.text, {required this.icon});

  final String text;
  final Widget icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 52, bottom: 44),
    child: Column(
      children: [
        SizedBox.square(dimension: 24, child: Center(child: icon)),
        const SizedBox(height: 8),
        Text(
          text,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: AppColors.of(context).textMuted,
          ),
        ),
      ],
    ),
  );
}

/// The rows under their day labels, and "Load more" while there is more.
class _List extends StatelessWidget {
  const _List({
    required this.rows,
    required this.now,
    required this.onTap,
    required this.onLoadMore,
  });

  final List<AppNotification> rows;
  final DateTime now;
  final ValueChanged<AppNotification> onTap;
  final VoidCallback? onLoadMore;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    // Newest first, so each day's rows are already together.
    final days = <String, List<AppNotification>>{};
    for (final n in rows) {
      (days[notificationDay(n.createdAt, now)] ??= []).add(n);
    }
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(15, 0, 15, 24),
      children: [
        for (final MapEntry(key: day, value: group) in days.entries) ...[
          Text(
            day,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.5,
              color: c.textMuted,
            ),
          ),
          const SizedBox(height: 14),
          for (final n in group) ...[
            _Row(n, onTap: () => onTap(n)),
            const SizedBox(height: 20),
          ],
        ],
        if (onLoadMore != null)
          Center(child: SmallPill('Load more', onTap: onLoadMore!)),
      ],
    );
  }
}

/// `notification ! item`: the actor's initial, the sentence and the time;
/// `state=unread` adds a red dot on the sentence's line.
class _Row extends StatelessWidget {
  const _Row(this.n, {required this.onTap});

  final AppNotification n;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return InkWell(
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UserAvatar(n.actor),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  n.text,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: n.unread ? FontWeight.w500 : null,
                    color: n.unread ? c.textStrong : c.textDefault,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  clockTime(n.createdAt),
                  style: TextStyle(fontSize: 12, color: c.textMuted),
                ),
              ],
            ),
          ),
          if (n.unread) ...[
            const SizedBox(width: 12),
            SizedBox(
              height: 19,
              child: Center(
                child: Container(
                  key: const Key('unread'),
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: c.actionDanger,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A blue text action; greyed when there is nothing to do.
class _Link extends StatelessWidget {
  const _Link(this.label, {required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: GestureDetector(
        onTap: onTap,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: onTap == null ? c.textDisabled : c.tintBlueText,
          ),
        ),
      ),
    );
  }
}
