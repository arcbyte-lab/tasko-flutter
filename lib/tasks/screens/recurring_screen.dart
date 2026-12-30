import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/theme/app_colors.dart';
import '../../widgets/chips.dart';
import '../../widgets/loading.dart';
import '../../widgets/user_avatar.dart';
import '../home_cubit.dart';
import '../models.dart';
import '../recurring_cubits.dart';
import '../recurring_rules.dart';
import '../tasks_api.dart';
import '../widgets/task_badges.dart';
import 'recurring_detail_page.dart';
import 'tab_top.dart';

/// The Recurring tab (F8, frame `recurring ! setup-list ! schedule-rows`):
/// the viewer's division's recurring tasks. Every member reads the list; a
/// lead makes one with the create button (0012; owner, 2026-12-07). The viewer
/// is in one division (0039).
class RecurringTab extends StatelessWidget {
  const RecurringTab({super.key, required this.onHome, this.now});

  final VoidCallback onHome;

  /// For tests; the clock otherwise.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final home = context.watch<HomeCubit>();
    final me = home.state.user;
    final division = home.state.tabs
        .where((t) => t.kind == TabKind.division)
        .firstOrNull;
    return ColoredBox(
      color: AppColors.of(context).surfaceBase,
      child: SafeArea(
        bottom: false,
        child: me != null && division != null
            ? BlocProvider(
                create: (context) =>
                    RecurringListCubit(context.read<TasksApi>(), division)
                      ..load(),
                child: _List(
                  division: division,
                  me: me,
                  now: now ?? DateTime.now(),
                  onHome: onHome,
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TabTop(title: 'Recurring', onHome: onHome),
                  Expanded(
                    child: me != null
                        ? const EmptyPage(
                            'You are in no division, so no recurring tasks',
                          )
                        : home.state.failed
                        ? Align(
                            alignment: Alignment.topCenter,
                            child: RetryBanner(
                              message: "Couldn't load recurring tasks",
                              onRetry: home.load,
                            ),
                          )
                        : const RowsSkeleton(),
                  ),
                ],
              ),
      ),
    );
  }
}

class _List extends StatelessWidget {
  const _List({
    required this.division,
    required this.me,
    required this.now,
    required this.onHome,
  });

  final TaskTab division;
  final User me;
  final DateTime now;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<RecurringListCubit>();
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TabTop(
          title: 'Recurring',
          line: PlacePill(division),
          onHome: onHome,
          onCreated: cubit.load,
        ),
        Expanded(
          child: BlocBuilder<RecurringListCubit, RecurringListState>(
            builder: (context, state) => switch (state.list) {
              _ when state.failed => Align(
                alignment: Alignment.topCenter,
                child: RetryBanner(
                  message: "Couldn't load recurring tasks",
                  onRetry: cubit.retry,
                ),
              ),
              null => const RowsSkeleton(),
              (schedules: [], :final canManage) => EmptyPage(
                'No recurring tasks yet',
                hint: canManage ? 'Make one with the + button' : null,
              ),
              (:final schedules, canManage: _) => RefreshIndicator(
                onRefresh: cubit.load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(15, 8, 15, 16),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 10),
                      child: Text(
                        state.counts,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.5,
                          color: c.textMuted,
                        ),
                      ),
                    ),
                    for (final s in schedules)
                      ScheduleRow(
                        s,
                        now: now,
                        mine: s.assigneeId == me.id,
                        onTap: () async {
                          await openRecurringDetail(
                            context,
                            api: context.read<TasksApi>(),
                            id: s.id,
                            place: division.name,
                            today: now,
                          );
                          await cubit.load();
                        },
                      ),
                  ],
                ),
              ),
            },
          ),
        ),
      ],
    );
  }
}

/// One schedule (frame `series-row`): the assignee's avatar, the name and
/// its line, then its task count and state. An ended one is drawn at half.
class ScheduleRow extends StatelessWidget {
  const ScheduleRow(
    this.schedule, {
    super.key,
    required this.now,
    this.mine = false,
    this.onTap,
  });

  final RecurringTask schedule;
  final DateTime now;
  final bool mine;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final s = schedule;
    final muted = TextStyle(fontSize: 12, color: c.textMuted);
    return Opacity(
      opacity: s.status == RecurringStatus.ended ? 0.5 : 1,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              UserAvatar(
                s.assigneeId == null
                    ? null
                    : User(id: s.assigneeId!, name: s.assigneeName ?? '?'),
                mine: mine,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    Text(
                      s.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15, color: c.textDefault),
                    ),
                    Text(
                      scheduleLine(s, now),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: muted,
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 6,
                children: [
                  Text(scheduleCount(s), style: muted),
                  RecurringBadge(s.status),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
