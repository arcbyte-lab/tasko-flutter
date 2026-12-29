import 'package:flutter/material.dart';

import '../../widgets/back_pill.dart';
import '../../core/theme/app_colors.dart';
import '../home_cubit.dart';
import '../models.dart';
import '../task_rules.dart';
import '../widgets/create_menu.dart';
import '../widgets/home_calendar.dart';
import '../../widgets/loading.dart';
import '../../widgets/round_button.dart';
import '../widgets/task_row.dart';

/// Home v2 (B38, B41), frames `home ! empty`, `home ! default` and
/// `home ! scrolled-down`, drawn from plain [state]. Wiring lives in
/// HomePanel. The header, chips and calendar stay put; the list scrolls
/// under them, and scrolling it folds the calendar to a week. The MY
/// WORKBENCH card floats over the list.
class HomeView extends StatelessWidget {
  const HomeView({
    super.key,
    required this.state,
    required this.onSelectTab,
    required this.onDayTap,
    required this.onClearDay,
    required this.onMonthChange,
    required this.onWeekChange,
    required this.onToday,
    required this.onOpenMonth,
    required this.onFoldToWeek,
    required this.onToggleCompleted,
    required this.onOpen,
    required this.onNotifications,
    required this.createActions,
    required this.onSearch,
    required this.onOpenWorkbench,
    required this.onRetry,
    this.onHoldProject,
    this.keyboardOpen = false,
  });

  final HomeState state;
  final ValueChanged<TaskTab> onSelectTab;
  final ValueChanged<DateTime> onDayTap;
  final VoidCallback onClearDay;
  final ValueChanged<int> onMonthChange;
  final ValueChanged<int> onWeekChange;
  final VoidCallback onToday;
  final VoidCallback onOpenMonth;
  final VoidCallback onFoldToWeek;
  final VoidCallback onToggleCompleted;
  final ValueChanged<Task> onOpen;
  final VoidCallback onNotifications;

  /// The create menu's items, already narrowed to what the viewer may do.
  final List<CreateAction> createActions;

  /// "" ends the search.
  final ValueChanged<String> onSearch;
  final VoidCallback onOpenWorkbench;
  final VoidCallback onRetry;

  /// A long-press on a project chip, with where the chip is (B40).
  final void Function(TaskTab project, Rect chip)? onHoldProject;

  /// The keyboard leaves no room for the calendar and the workbench card, so
  /// they go and the search's results show (v2-B37).
  final bool keyboardOpen;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final tabs = state.homeTabs;
    final active = tabs.contains(state.activeTab)
        ? state.activeTab!
        : tabs.first;
    return Material(
      color: c.surfaceBase,
      child: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HomeTitle(
                  title: 'HOME',
                  state: state,
                  unread: state.unread > 0,
                  onNotifications: onNotifications,
                  createActions: createActions,
                ),
                SearchPill(text: state.query, onChanged: onSearch),
                if (state.failed)
                  RetryBanner(
                    message: "Couldn't load your tasks",
                    onRetry: onRetry,
                  )
                else if (state.loading)
                  const Expanded(child: _Skeleton())
                else ...[
                  TabChips(
                    tabs: tabs,
                    active: active,
                    onSelect: onSelectTab,
                    onLongPress: onHoldProject,
                  ),
                  if (!keyboardOpen)
                    HomeCalendar(
                      month: state.month,
                      week: state.week,
                      today: state.today,
                      taskDays: state.taskDays,
                      selectedDay: state.selectedDay,
                      showsWeek: state.showsWeek,
                      onDayTap: onDayTap,
                      onMonthChange: onMonthChange,
                      onWeekChange: onWeekChange,
                      onToday: onToday,
                    ),
                  Expanded(
                    child: NotificationListener<ScrollNotification>(
                      onNotification: (n) {
                        if (n.metrics.axis != Axis.vertical) return false;
                        // Scrolling the list up folds the month to a week;
                        // pulling down at the top opens it again.
                        if (n is ScrollUpdateNotification &&
                            n.dragDetails != null &&
                            (n.scrollDelta ?? 0) > 0 &&
                            !state.showsWeek) {
                          onFoldToWeek();
                        }
                        if (n is OverscrollNotification &&
                            n.dragDetails != null &&
                            n.overscroll < 0 &&
                            state.showsWeek) {
                          onOpenMonth();
                        }
                        return false;
                      },
                      child: TaskList(
                        page: state,
                        onClearDay: onClearDay,
                        onToggleCompleted: onToggleCompleted,
                        onOpen: onOpen,
                        // Room for the floating card.
                        bottomInset: keyboardOpen ? 16 : 120,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (!keyboardOpen &&
                !state.loading &&
                !state.failed &&
                state.hasWork)
              Positioned(
                left: 15,
                right: 15,
                bottom: 12,
                child: WorkbenchCard(
                  workload: state.workload,
                  onTap: onOpenWorkbench,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The top bar's bell and create buttons, the page title, and the viewer's
/// name with their role pill ("Supervisor @tech"). Shared with My Workbench,
/// which puts a back pill on the left and has no bell.
class HomeTitle extends StatelessWidget {
  const HomeTitle({
    super.key,
    required this.title,
    required this.state,
    this.unread = false,
    this.leading,
    this.onNotifications,
    required this.createActions,
  });

  final String title;
  final HomeState state;
  final bool unread;

  /// Left of the top bar: My Workbench's back pill.
  final Widget? leading;

  /// Null hides the bell.
  final VoidCallback? onNotifications;
  final List<CreateAction> createActions;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final user = state.user;
    final bell = onNotifications;
    return Padding(
      padding: const EdgeInsets.fromLTRB(15, 8, 15, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 44,
            child: Row(
              children: [
                ?leading,
                const Spacer(),
                if (bell != null) ...[
                  RoundButton(
                    size: const Size(36, 28),
                    tooltip: unread ? 'Notifications, unread' : 'Notifications',
                    onTap: bell,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Icon(
                          Icons.notifications_none,
                          size: 22,
                          color: c.iconDefault,
                        ),
                        if (unread)
                          Positioned(
                            right: 1,
                            top: 1,
                            child: Container(
                              key: const Key('bell-dot'),
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: c.actionDanger,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                CreateRing(actions: createActions),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Text(
            title,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w500,
              letterSpacing: -1,
              color: c.textStrong,
            ),
          ),
          if (user != null) ViewerLine(user: user, tabs: state.tabs),
        ],
      ),
    );
  }
}

/// The viewer's name and their role pill ("Supervisor @tech"), under a page
/// title: Home, My Workbench and My Account.
class ViewerLine extends StatelessWidget {
  const ViewerLine({super.key, required this.user, required this.tabs});

  final User user;
  final List<TaskTab> tabs;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final role = roleLabel(tabs);
    return Row(
      children: [
        Flexible(
          child: Text(
            user.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              letterSpacing: -0.5,
              color: c.textStrong,
            ),
          ),
        ),
        if (role != null) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: ShapeDecoration(
              shape: StadiumBorder(side: BorderSide(color: c.borderDefault)),
            ),
            child: Text(
              role,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: c.textStrong,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// The viewer's role in their one division (0039): "Member @tech".
String? roleLabel(List<TaskTab> tabs) {
  final d = tabs
      .where((t) => t.kind == TabKind.division && t.role != null)
      .firstOrNull;
  if (d == null) return null;
  final r = d.role!;
  return '${r.isEmpty ? r : r[0].toUpperCase() + r.substring(1)} @${d.name}';
}

/// The `filter-strip ! search-bar`: typing filters the list by task name.
class SearchPill extends StatelessWidget {
  const SearchPill({super.key, this.text, required this.onChanged});

  /// The search still on when the box is built again, after another tab.
  final String? text;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(15, 4, 15, 8),
      child: SizedBox(
        height: 32,
        child: TextFormField(
          initialValue: text,
          onChanged: onChanged,
          style: TextStyle(fontSize: 14, color: c.textStrong),
          decoration: InputDecoration(
            filled: true,
            fillColor: c.surfaceRaised,
            contentPadding: EdgeInsets.zero,
            hintText: 'Search tasks',
            hintStyle: TextStyle(color: c.textSubtle),
            // `filter-strip ! search-bar`: icon/default at half opacity.
            prefixIcon: Icon(
              Icons.search,
              color: c.iconDefault.withValues(alpha: 0.5),
            ),
            prefixIconConstraints: const BoxConstraints(minWidth: 32),
            border: const OutlineInputBorder(
              borderRadius: BorderRadius.all(Radius.circular(100)),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ),
    );
  }
}

/// The filter strip's chips: the selected one is blue. [onLongPress] is
/// for a project's actions menu (B40).
class TabChips extends StatelessWidget {
  const TabChips({
    super.key,
    required this.tabs,
    required this.active,
    required this.onSelect,
    this.onLongPress,
  });

  final List<TaskTab> tabs;
  final TaskTab active;
  final ValueChanged<TaskTab> onSelect;

  /// A long-press on a project chip, with the chip's rect on screen.
  final void Function(TaskTab project, Rect chip)? onLongPress;

  static String label(TaskTab t) => switch (t.kind) {
    TabKind.allTasks => 'All Tasks',
    TabKind.myTasks => 'My Tasks',
    TabKind.private => 'Private',
    _ => t.name,
  };

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final hold = onLongPress;
    // A handful of chips: built at once, so none is missing off screen.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(15, 4, 15, 8),
      child: Row(
        children: [
          for (final t in tabs)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Semantics(
                button: true,
                selected: t == active,
                child: Builder(
                  builder: (chip) => GestureDetector(
                    onTap: () => onSelect(t),
                    onLongPress: hold == null || t.kind != TabKind.project
                        ? null
                        : () {
                            final box = chip.findRenderObject()! as RenderBox;
                            hold(t, box.localToGlobal(Offset.zero) & box.size);
                          },
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: ShapeDecoration(
                        shape: StadiumBorder(
                          side: BorderSide(color: c.borderDefault),
                        ),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: ShapeDecoration(
                          color: t == active
                              ? c.actionPrimary
                              : c.surfaceRaised,
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          label(t),
                          style: TextStyle(
                            fontSize: 12,
                            color: t == active ? c.textOnColor : c.textStrong,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The grouped list of [page]'s tab: OVERDUE / TODAY / TOMORROW / LATER,
/// then "Completed (n)" folded. A selected day shows its chip first.
class TaskList extends StatelessWidget {
  const TaskList({
    super.key,
    required this.page,
    required this.onClearDay,
    required this.onToggleCompleted,
    required this.onOpen,
    this.bottomInset = 16,
  });

  final HomeState page;
  final VoidCallback onClearDay;
  final VoidCallback onToggleCompleted;
  final ValueChanged<Task> onOpen;
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    final listed = page.listed;
    final completed = page.completed;
    final day = page.selectedDay;

    // A personal task is the viewer's; a team task's assignee is a member.
    final byId = {for (final m in page.members) m.user.id: m.user};
    Widget row(Task t) {
      final assignee = t.personal ? page.user : byId[t.assigneeId];
      return TaskRow(
        task: t,
        assignee: assignee,
        mine: assignee != null && assignee.id == page.user?.id,
        tabName: page.tabOf(t)?.name,
        now: page.today,
        onTap: () => onOpen(t),
      );
    }

    return ListView(
      // A ListView otherwise pads itself by the screen's insets.
      padding: EdgeInsets.only(bottom: bottomInset),
      key: PageStorageKey(page.activeTab),
      children: [
        if (day != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(15, 4, 15, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: _DayChip(
                label: shortDate(day, page.today),
                onClear: onClearDay,
              ),
            ),
          ),
        if (listed.isEmpty && completed.isEmpty)
          const _EmptyState()
        else
          for (final s in page.sections) ...[
            if (s.label != null) _GroupHeader(s.label!, alert: s.alert),
            ...s.tasks.map(row),
          ],
        if (completed.isNotEmpty) ...[
          _CompletedRow(
            count: completed.length,
            open: page.showCompleted,
            onTap: onToggleCompleted,
          ),
          if (page.showCompleted) ...completed.map(row),
        ],
      ],
    );
  }
}

/// The floating `my-workbench ! stats` card: four counts over every tab
/// (decision 0018). Tapping it opens My Workbench.
class WorkbenchCard extends StatelessWidget {
  const WorkbenchCard({super.key, required this.workload, required this.onTap});

  final Workload workload;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Semantics(
      button: true,
      label: 'My Workbench',
      child: Material(
        color: c.surfacePure,
        // Lifts the card off the list; in light it is white on white.
        elevation: 6,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'MY WORKBENCH',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.5,
                    color: c.textMuted,
                  ),
                ),
                const SizedBox(height: 6),
                WorkloadRow(workload),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// In progress, To review, Due soon, Overdue: a coloured count over a dot
/// and its label. On the home card and at the top of My Workbench.
class WorkloadRow extends StatelessWidget {
  const WorkloadRow(this.workload, {super.key});

  final Workload workload;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final stats = [
      (workload.inProgress, 'In progress', c.tintBlueText, c.actionPrimary),
      (workload.toReview, 'To review', c.tintOrangeText, c.tintOrangeText),
      (workload.dueSoon, 'Due soon', c.tintAmberText, c.tintAmberText),
      (workload.overdue, 'Overdue', c.tintRedText, c.actionDanger),
    ];
    return Row(
      children: [
        for (final (n, label, count, dot) in stats)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$n',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w500,
                    color: count,
                  ),
                ),
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: dot,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: c.textMuted),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({required this.label, required this.onClear});

  final String label;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Material(
      color: c.actionPrimary,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onClear,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: TextStyle(fontSize: 12, color: c.textOnColor)),
              const SizedBox(width: 4),
              Icon(
                Icons.close,
                size: 14,
                color: c.textOnColor,
                semanticLabel: 'Clear day',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader(this.label, {required this.alert});

  final String label;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(15, 14, 15, 6),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.5,
          color: alert ? c.tintRedText : c.textMuted,
        ),
      ),
    );
  }
}

class _CompletedRow extends StatelessWidget {
  const _CompletedRow({
    required this.count,
    required this.open,
    required this.onTap,
  });

  final int count;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 14, 15, 10),
        child: Row(
          children: [
            Text(
              'Completed ($count)',
              style: TextStyle(fontSize: 13, color: c.textMuted),
            ),
            const SizedBox(width: 6),
            Icon(
              open ? Icons.expand_less : Icons.expand_more,
              size: 18,
              color: c.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}

/// `home ! empty`: an inbox, "No tasks here", "Tap + to add one".
class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 56),
      child: Column(
        children: [
          Icon(Icons.inbox_outlined, size: 36, color: c.textFaint),
          const SizedBox(height: 12),
          Text(
            'No tasks here',
            style: TextStyle(fontSize: 15, color: c.textFaint),
          ),
          const SizedBox(height: 4),
          Text(
            'Tap + to add one',
            style: TextStyle(fontSize: 13, color: c.textSubtle),
          ),
        ],
      ),
    );
  }
}

/// Loading: grey rows where the list will be.
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    Widget box(double w, double h) => SkeletonBox(width: w, height: h);
    return ListView(
      key: const Key('home-skeleton'),
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(15, 12, 15, 0),
      children: [
        for (var i = 0; i < 5; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(
              children: [
                box(24, 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      box(180, 14),
                      const SizedBox(height: 8),
                      box(120, 10),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// My Workbench (B42), frame `home ! my-workbench`: opened from home's card,
/// back to home with the "‹ HOME" pill or the back gesture. The four counts
/// under the title, then search, the My Tasks / Private / project chips, and
/// the grouped list. No calendar. Replaces My Workspace (0020, 0027).
class WorkbenchView extends StatelessWidget {
  const WorkbenchView({
    super.key,
    required this.state,
    required this.onBack,
    required this.onSelectTab,
    required this.onToggleCompleted,
    required this.onOpen,
    required this.createActions,
    required this.onSearch,
  });

  final HomeState state;
  final VoidCallback onBack;
  final ValueChanged<TaskTab> onSelectTab;
  final VoidCallback onToggleCompleted;
  final ValueChanged<Task> onOpen;
  final List<CreateAction> createActions;

  /// "" ends the search.
  final ValueChanged<String> onSearch;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final tabs = state.workspaceTabs;
    final active = tabs.contains(state.activeTab)
        ? state.activeTab!
        : tabs.first;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) onBack();
      },
      child: Material(
        // Pure black (white in light), as the task detail it opens (owner,
        // 2026-12-07).
        color: c.surfacePure,
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              HomeTitle(
                title: 'MY WORKBENCH',
                state: state,
                leading: BackPill(onBack, label: 'HOME'),
                createActions: createActions,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(15, 0, 15, 12),
                child: WorkloadRow(state.workload),
              ),
              SearchPill(text: state.query, onChanged: onSearch),
              TabChips(tabs: tabs, active: active, onSelect: onSelectTab),
              Expanded(
                child: TaskList(
                  page: state,
                  // No calendar here, so no day to clear.
                  onClearDay: () {},
                  onToggleCompleted: onToggleCompleted,
                  onOpen: onOpen,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
