import 'package:flutter/material.dart';

import '../../notifications/bell_button.dart';
import '../../widgets/back_pill.dart';
import '../../core/theme/app_colors.dart';
import '../home_cubit.dart';
import '../models.dart';
import '../task_rules.dart';
import '../widgets/create_menu.dart';
import '../widgets/home_calendar.dart';
import '../../widgets/loading.dart';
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
    this.guest,
  });

  /// Set behind a read-only link (v2-B52): the place's name and who shared it,
  /// with no chips, no My Workbench and nothing to create.
  final ({String? sharedBy, VoidCallback onBack})? guest;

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

  /// A long-press on a chip with a menu, with where the chip is (B40).
  final void Function(TaskTab tab, Rect chip)? onHoldProject;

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
                if (guest case final g?)
                  HomeTitle(
                    title: state.activeTab?.name ?? '',
                    state: state,
                    leading: BackPill(g.onBack, label: 'HOME'),
                    line: g.sharedBy == null
                        ? null
                        : _NameLine('Shared by ${g.sharedBy}', 'Read only'),
                  )
                else
                  HomeTitle(
                    title: 'Home',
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
                  if (guest == null)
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
                        bottomInset: keyboardOpen || guest != null ? 16 : 120,
                        canAdd: guest == null,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (guest == null &&
                !keyboardOpen &&
                !state.loading &&
                !state.failed &&
                state.hasWork)
              Positioned(
                left: 17,
                right: 17,
                bottom: 21,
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
/// which puts a back pill on the left.
class HomeTitle extends StatelessWidget {
  const HomeTitle({
    super.key,
    required this.title,
    required this.state,
    this.unread = false,
    this.leading,
    this.onNotifications,
    this.createActions,
    this.line,
  });

  /// Under the title; the viewer's name and role unless a guest is looking.
  final Widget? line;

  final String title;
  final HomeState state;
  final bool unread;

  /// Left of the top bar: My Workbench's back pill.
  final Widget? leading;

  /// Null hides the bell.
  final VoidCallback? onNotifications;

  /// Null hides the create button.
  final List<CreateAction>? createActions;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final user = state.user;
    final bell = onNotifications;
    return Padding(
      // Frame: the ring 8 into the 60 of the actions strip, the title 18 under
      // it, and 12 below the name.
      padding: const EdgeInsets.fromLTRB(15, 8, 15, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 38,
            child: Row(
              children: [
                ?leading,
                const Spacer(),
                if (bell != null) ...[
                  BellButton(unread: unread, onTap: bell),
                  const SizedBox(width: 4),
                ],
                if (createActions case final actions?)
                  CreateRing(actions: actions),
              ],
            ),
          ),
          const SizedBox(height: 32),
          Text(
            title,
            style: TextStyle(
              fontSize: 28,
              height: 36 / 28,
              fontWeight: FontWeight.w500,
              letterSpacing: -1,
              color: c.textStrong,
            ),
          ),
          if (line case final line?)
            line
          else if (user != null)
            ViewerLine(user: user, tabs: state.tabs),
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
  Widget build(BuildContext context) => _NameLine(user.name, roleLabel(tabs));
}

/// A name and a small pill beside it.
class _NameLine extends StatelessWidget {
  const _NameLine(this.name, this.pill);

  final String name;
  final String? pill;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Row(
      children: [
        Flexible(
          child: Text(
            name,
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
        if (pill case final pill?) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: ShapeDecoration(
              shape: StadiumBorder(side: BorderSide(color: c.borderDefault)),
            ),
            child: Text(
              pill,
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

/// The filter strip's chips: the selected one is blue. A chip with a menu has
/// a ring and opens it when held (rules.md, "Chip menu"); one without is a
/// plain pill. A project's menu is for everyone in it (B40); a division's
/// holds only Share, so only its leads have one (v2-B51).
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

  /// A long-press on a chip with a menu, with the chip's rect on screen.
  final void Function(TaskTab tab, Rect chip)? onLongPress;

  static String label(TaskTab t) => switch (t.kind) {
    TabKind.allTasks => 'All Tasks',
    TabKind.myTasks => 'My Tasks',
    TabKind.private => 'Private',
    _ => t.name,
  };

  @override
  Widget build(BuildContext context) {
    // A handful of chips: built at once, so none is missing off screen.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(15, 4, 15, 8),
      child: Row(
        spacing: 4,
        children: [
          for (final t in tabs)
            _Chip(
              label(t),
              selected: t == active,
              onTap: () => onSelect(t),
              onHold:
                  onLongPress != null &&
                      (t.kind == TabKind.project || canShare(t))
                  ? (rect) => onLongPress!(t, rect)
                  : null,
            ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(
    this.label, {
    required this.selected,
    required this.onTap,
    required this.onHold,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Null: no menu, so no ring.
  final ValueChanged<Rect>? onHold;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final hold = onHold;
    final pill = Container(
      height: hold == null ? 29 : 23,
      alignment: Alignment.center,
      padding: EdgeInsets.symmetric(horizontal: hold == null ? 10 : 8),
      decoration: ShapeDecoration(
        color: selected ? c.actionPrimary : c.surfaceRaised,
        shape: const StadiumBorder(),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          letterSpacing: 0,
          color: selected ? c.textOnColor : c.textStrong,
        ),
      ),
    );
    return Semantics(
      button: true,
      selected: selected,
      onLongPressHint: hold == null ? null : 'Open its menu',
      child: GestureDetector(
        onTap: onTap,
        onLongPress: hold == null
            ? null
            : () {
                final box = context.findRenderObject()! as RenderBox;
                hold(box.localToGlobal(Offset.zero) & box.size);
              },
        child: hold == null
            ? pill
            : Container(
                key: ValueKey('ring $label'),
                padding: const EdgeInsets.all(2),
                decoration: ShapeDecoration(
                  shape: StadiumBorder(side: BorderSide(color: c.borderRing)),
                ),
                child: pill,
              ),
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
    this.canAdd = true,
  });

  /// The empty list says how to add a task.
  final bool canAdd;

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
          _EmptyState(canAdd: canAdd)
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
        borderRadius: BorderRadius.circular(19),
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
                const SizedBox(height: 4),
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
      (workload.dueSoon, 'Due soon', c.textMuted, c.textMuted),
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
                    fontSize: 18,
                    height: 23 / 18,
                    fontWeight: FontWeight.w600,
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
      padding: const EdgeInsets.fromLTRB(15, 10, 15, 4),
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
        padding: const EdgeInsets.fromLTRB(15, 12, 15, 12),
        child: Row(
          children: [
            Text(
              'Completed ($count)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: c.textMuted,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              open ? Icons.expand_less : Icons.expand_more,
              size: 24,
              color: c.iconDefault,
            ),
          ],
        ),
      ),
    );
  }
}

/// `home ! empty`: an inbox, "No tasks here", "Tap + to add one".
class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.canAdd});

  final bool canAdd;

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
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: c.textMuted,
            ),
          ),
          if (canAdd) ...[
            const SizedBox(height: 4),
            Text(
              'Tap + to add one',
              style: TextStyle(fontSize: 13, color: c.textMuted),
            ),
          ],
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
    required this.onNotifications,
    this.onHoldProject,
  });

  final VoidCallback onNotifications;

  /// As on Home (B40).
  final void Function(TaskTab tab, Rect chip)? onHoldProject;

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
                title: 'My Workbench',
                state: state,
                leading: BackPill(onBack, label: 'HOME'),
                unread: state.unread > 0,
                onNotifications: onNotifications,
                createActions: createActions,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(15, 12, 15, 10),
                child: WorkloadRow(state.workload),
              ),
              SearchPill(text: state.query, onChanged: onSearch),
              TabChips(
                tabs: tabs,
                active: active,
                onSelect: onSelectTab,
                onLongPress: onHoldProject,
              ),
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
