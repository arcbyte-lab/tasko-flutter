import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/late_answers.dart';
import 'http_tasks_api.dart' show ApiException;
import 'models.dart';
import 'task_rules.dart';
import 'tasks_api.dart';
import 'view_options.dart';

class HomeState {
  const HomeState({
    required this.today,
    required this.month,
    required this.week,
    this.user,
    this.tabs = const [],
    this.activeTab,
    this.tasksByTab = const {},
    this.selectedDay,
    this.showCompleted = false,
    this.unread = 0,
    this.view = ViewOptions.defaults,
    this.query,
    this.membersByTab = const {},
    this.calendarExpanded = false,
    this.monthOpen = true,
    this.workspaceOpen = false,
    this.homeTab,
    this.chatsUnread = 0,
    this.failed = false,
  });

  /// The last load failed; home shows a retry banner.
  final bool failed;

  /// Midnight of the current day; the cubit reads the clock once per load.
  final DateTime today;

  /// The first of the month the calendar shows.
  final DateTime month;

  /// The Monday of the week the collapsed calendar shows. Apart from
  /// [selectedDay]: swiping the strip moves the week, not the selection
  /// (arcbyte decision 0016).
  final DateTime week;
  final User? user;
  final List<TaskTab> tabs;
  final TaskTab? activeTab;

  List<TaskTab> _of(TabKind kind) => tabs.where((t) => t.kind == kind).toList();

  /// Home's chips: All Tasks, then each division (v2-B47) and project.
  List<TaskTab> get homeTabs => [
    TaskTab.allTasks,
    ..._of(TabKind.division),
    ..._of(TabKind.project),
  ];

  /// My Workbench's chips: My Tasks, Private, then the same.
  List<TaskTab> get workspaceTabs => [
    TaskTab.myTasks,
    ..._of(TabKind.private),
    ..._of(TabKind.division),
    ..._of(TabKind.project),
  ];

  /// My Workspace is pulled down over home.
  final bool workspaceOpen;

  /// The home tab that was open when My Workspace was pulled down.
  final TaskTab? homeTab;

  /// Every tab's tasks, unfiltered, so the pages beside the current one are
  /// ready while a swipe drags them into view.
  final Map<TaskTab, List<Task>> tasksByTab;

  bool get _myTasks => activeTab?.kind == TabKind.myTasks;

  /// "my tasks" or "all tasks": gathered from the other tabs.
  bool get _gathers => _myTasks || activeTab?.kind == TabKind.allTasks;

  /// Every task in [activeTab], unfiltered. For "my tasks", the user's
  /// tasks gathered from every other tab (decision 0017); for "all tasks",
  /// every division and project task (0033).
  // ponytail: gathered on every read; keep it in the state if users in many
  // tabs find the list slow.
  List<Task> get tasks => switch (activeTab?.kind) {
    TabKind.myTasks => [
      for (final MapEntry(key: tab, value: list) in tasksByTab.entries)
        for (final t in list)
          if (user != null && isMine(t, tab, user!.id)) t,
    ],
    TabKind.allTasks => [
      for (final MapEntry(key: tab, value: list) in tasksByTab.entries)
        if (tab.kind != TabKind.private) ...list,
    ],
    _ => tasksByTab[activeTab] ?? const [],
  };

  /// The strip's counts: over every tab, whichever is active (decision 0018).
  Workload get workload => user == null
      ? const Workload()
      : countWorkload(
          [
            for (final MapEntry(key: tab, value: list) in tasksByTab.entries)
              for (final t in list) (t, tab),
          ],
          user!.id,
          today,
        );

  /// Whether the workbench card shows: some task is assigned to the viewer,
  /// is their personal one, or was created by them (owner, 2026-12-03).
  bool get hasWork =>
      user != null &&
      tasksByTab.entries.any(
        (e) => e.value.any(
          (t) => t.creatorId == user!.id || isMine(t, e.key, user!.id),
        ),
      );

  /// The tab [t] lives in: the active one, except in "my tasks".
  TaskTab? tabOf(Task t) {
    for (final MapEntry(key: tab, value: list) in tasksByTab.entries) {
      if (list.any((x) => x.id == t.id && x.personal == t.personal)) {
        return tab;
      }
    }
    return null;
  }

  final DateTime? selectedDay;
  final bool showCompleted;

  /// Unread notifications, for the bell's dot.
  final int unread;

  /// Chats with something unread: the dot on the nav bar's Discussion
  /// icon (owner, 2026-12-04).
  final int chatsUnread;

  /// Group, sort and filter from the view-options sheet.
  final ViewOptions view;

  /// Non-null while searching ("" before anything is typed).
  final String? query;

  /// Each tab's members, for assignee names. Empty for `private`.
  final Map<TaskTab, List<Member>> membersByTab;

  /// The active tab's members; in "my tasks" and "all tasks", everyone in
  /// any tab, once.
  List<Member> get members => _gathers
      ? {
          for (final list in membersByTab.values)
            for (final m in list) m.user.id: m,
        }.values.toList()
      : membersByTab[activeTab] ?? const [];

  /// The calendar fills the screen; tabs and list are hidden.
  final bool calendarExpanded;

  /// The whole month shows; when false the calendar is folded to [week].
  final bool monthOpen;
  bool get showsWeek => !monthOpen;

  bool get loading => user == null && !failed;
  bool get searching => query != null;

  bool _shown(Task t) =>
      (selectedDay == null ||
          (t.dueDate != null && isSameDay(t.dueDate!, selectedDay!))) &&
      (query == null ||
          t.name.toLowerCase().contains(query!.trim().toLowerCase())) &&
      view.matches(t);

  /// Not done, filtered and sorted.
  List<Task> get listed =>
      view.sort(tasks.where((t) => t.status != TaskStatus.done && _shown(t)));

  List<Task> get completed =>
      view.sort(tasks.where((t) => t.status == TaskStatus.done && _shown(t)));

  /// [listed] under headers. A selected day or a search shows one flat
  /// block, as the mockups do.
  List<Section> get sections => selectedDay != null || searching
      ? [(label: null, alert: false, tasks: listed)]
      : view.sections(
          listed,
          now: today,
          names: {
            for (final m in members)
              m.user.id: m.user.id == user?.id ? 'me' : m.user.name,
          },
        );

  /// This state as the page for [tab] shows it: what [HomeCubit.selectTab]
  /// will produce once that page settles. The selected day stays (0016).
  HomeState pageFor(TaskTab tab) => tab == activeTab
      ? this
      : copyWith(
          activeTab: tab,
          showCompleted: false,
          view: view.withoutFilters(),
        );

  Map<int, int> get dueCountsThisMonth => dueCounts(tasks, month);

  /// Open tasks by due day, for the calendar's dots and full-screen titles.
  /// Not just [month]: the week strip can cross into the next one.
  /// In "my tasks" a review counts too: it is open for its reviewer.
  Map<DateTime, List<Task>> get dueOn =>
      dueByDate(tasks, counts: _myTasks ? isOpenOrReview : isOpen);

  /// Every task by due day, whatever its status, for the calendar's rings.
  Map<DateTime, List<Task>> get taskDays =>
      dueByDate(tasks, counts: (_) => true);

  HomeState copyWith({
    DateTime? month,
    DateTime? week,
    User? user,
    List<TaskTab>? tabs,
    TaskTab? activeTab,
    Map<TaskTab, List<Task>>? tasksByTab,
    DateTime? Function()? selectedDay,
    bool? showCompleted,
    int? unread,
    ViewOptions? view,
    String? Function()? query,
    Map<TaskTab, List<Member>>? membersByTab,
    bool? calendarExpanded,
    bool? monthOpen,
    bool? workspaceOpen,
    TaskTab? homeTab,
    int? chatsUnread,
    bool? failed,
  }) => HomeState(
    today: today,
    month: month ?? this.month,
    week: week ?? this.week,
    user: user ?? this.user,
    tabs: tabs ?? this.tabs,
    activeTab: activeTab ?? this.activeTab,
    tasksByTab: tasksByTab ?? this.tasksByTab,
    selectedDay: selectedDay != null ? selectedDay() : this.selectedDay,
    showCompleted: showCompleted ?? this.showCompleted,
    unread: unread ?? this.unread,
    view: view ?? this.view,
    query: query != null ? query() : this.query,
    membersByTab: membersByTab ?? this.membersByTab,
    calendarExpanded: calendarExpanded ?? this.calendarExpanded,
    monthOpen: monthOpen ?? this.monthOpen,
    workspaceOpen: workspaceOpen ?? this.workspaceOpen,
    homeTab: homeTab ?? this.homeTab,
    chatsUnread: chatsUnread ?? this.chatsUnread,
    failed: failed ?? this.failed,
  );
}

class HomeCubit extends Cubit<HomeState> with LateAnswers<HomeState> {
  HomeCubit(this._api, {DateTime Function() now = DateTime.now})
    : super(_initial(now()));

  final TasksApi _api;

  static HomeState _initial(DateTime now) => HomeState(
    today: dateOnly(now),
    month: DateTime(now.year, now.month),
    week: mondayOf(now),
  );

  /// Loads every tab at once, so a swipe never waits on the network.
  // ponytail: one request per tab on load; fine for a handful of tabs, page
  // them in lazily if users end up in dozens of projects.
  /// "my tasks" and "all tasks" come first in [HomeState.tabs]; they have
  /// no tasks or members of their own. Home opens on "all tasks" (0033).
  /// A failure shows the retry banner; [load] again retries.
  Future<void> load() async {
    emit(state.copyWith(failed: false));
    try {
      await _load();
    } catch (_) {
      emit(state.copyWith(failed: true));
      rethrow;
    }
  }

  Future<void> _load() async {
    final user = await _api.me();
    final tabs = await _api.myTabs();
    final tasks = await Future.wait(tabs.map(_api.tasksFor));
    final members = await Future.wait(tabs.map(_api.membersOf));
    final loaded = state.copyWith(
      user: user,
      tabs: [TaskTab.myTasks, TaskTab.allTasks, ...tabs],
      tasksByTab: Map.fromIterables(tabs, tasks),
      membersByTab: Map.fromIterables(tabs, members),
      unread: await _unread(),
      chatsUnread: await _chatsUnread(),
    );
    emit(
      loaded.copyWith(
        activeTab: loaded.homeTabs.firstOrNull ?? TaskTab.myTasks,
      ),
    );
  }

  /// A project the viewer just created: last, where projects go, and shown.
  Future<void> addTab(TaskTab tab) async {
    final members = await _api.membersOf(tab);
    emit(
      state.copyWith(
        tabs: [...state.tabs, tab],
        tasksByTab: {...state.tasksByTab, tab: const []},
        membersByTab: {...state.membersByTab, tab: members},
      ),
    );
    await selectTab(tab);
  }

  /// Pulls My Workspace down over home; it opens on "my tasks".
  void openWorkspace() => emit(
    state
        .pageFor(TaskTab.myTasks)
        .copyWith(
          workspaceOpen: true,
          homeTab: state.activeTab?.kind == TabKind.myTasks
              ? null
              : state.activeTab,
        ),
  );

  /// Back to home; "my tasks" is not a home tab, so the first one shows.
  void closeWorkspace() {
    final next = state.activeTab?.kind == TabKind.myTasks
        ? state.pageFor(
            state.homeTab ?? state.homeTabs.firstOrNull ?? TaskTab.myTasks,
          )
        : state;
    emit(next.copyWith(workspaceOpen: false));
  }

  /// Switches at once from what is loaded, then refreshes that tab.
  Future<void> selectTab(TaskTab tab) async {
    if (tab == state.activeTab) return;
    emit(state.pageFor(tab));
    await _refresh(tab);
  }

  /// Home on project [id]'s chip, from a notification (0038). False when the
  /// viewer no longer has that project.
  Future<bool> showProject(int id) async {
    final tab = state.tabs
        .where((t) => t.kind == TabKind.project && t.id == id)
        .firstOrNull;
    if (tab == null) return false;
    if (state.workspaceOpen) closeWorkspace();
    await selectTab(tab);
    return true;
  }

  /// Fetches the tab list again after a project was joined, left or
  /// re-roled. Known tabs keep their tasks; new ones are loaded; every tab's
  /// members are fetched again. If the active tab is gone, the first shows.
  Future<void> reloadTabs() async {
    final tabs = await _api.myTabs();
    final known = state.tasksByTab;
    final tasks = await Future.wait([
      for (final t in tabs)
        if (known[t] case final cached?)
          Future.value(cached)
        else
          _api.tasksFor(t),
    ]);
    final members = await Future.wait(tabs.map(_api.membersOf));
    final next = state.copyWith(
      tabs: [TaskTab.myTasks, TaskTab.allTasks, ...tabs],
      tasksByTab: Map.fromIterables(tabs, tasks),
      membersByTab: Map.fromIterables(tabs, members),
    );
    final active = next.tabs.firstWhere(
      (t) => t == state.activeTab,
      orElse: () => next.homeTabs.firstOrNull ?? TaskTab.myTasks,
    );
    // Same tab: take the fresh object, which carries the viewer's new role.
    emit(
      active == state.activeTab
          ? next.copyWith(activeTab: active)
          : next.pageFor(active),
    );
  }

  /// Cancel [project] (v2-B17, 0029): the owner only. It leaves the chips,
  /// the calendar, the counts and My Tasks; Home moves off it if it was
  /// open. Throws the server's refusal for the sheet to show.
  Future<void> cancelProject(TaskTab project) async {
    await _api.cancelProject(project);
    await reloadTabs();
  }

  /// Discussion loaded its list: the nav bar's dot follows it.
  void chatsChanged(int unread) => emit(state.copyWith(chatsUnread: unread));

  /// Fetches the active tab's tasks and the unread count again, after a
  /// sheet or screen closes.
  Future<void> reload() async {
    await _refresh(state.activeTab!);
    emit(
      state.copyWith(
        unread: await _unread(),
        chatsUnread: await _chatsUnread(),
      ),
    );
  }

  /// "my tasks" and "all tasks" refresh every tab they gather from.
  Future<void> _refresh(TaskTab tab) async {
    final tabs = switch (tab.kind) {
      TabKind.myTasks => state.tasksByTab.keys.toList(),
      TabKind.allTasks => [
        for (final t in state.tasksByTab.keys)
          if (t.kind != TabKind.private) t,
      ],
      _ => [tab],
    };
    final tasks = await Future.wait(tabs.map(_api.tasksFor));
    emit(
      state.copyWith(
        tasksByTab: {...state.tasksByTab, ...Map.fromIterables(tabs, tasks)},
      ),
    );
  }

  // ponytail: fetches the whole list for one number; ask the API for a count if the list grows.
  Future<int> _chatsUnread() async => (await _api.discussions()).unread;

  Future<int> _unread() async =>
      (await _api.notifications()).where((n) => n.unread).length;

  /// Selects [day], always: a second tap does not clear it (decision 0016).
  /// The calendar collapses to the day's week, out of full screen too.
  void selectDay(DateTime day) => emit(
    state.copyWith(
      selectedDay: () => dateOnly(day),
      week: mondayOf(day),
      month: DateTime(day.year, day.month),
      monthOpen: false,
      calendarExpanded: false,
    ),
  );

  void goToToday() => selectDay(state.today);

  /// The profile was saved (v2-B12): Home's name and the nav bar's initial.
  void userChanged(User user) => emit(state.copyWith(user: user));

  /// Moves the collapsed calendar by weeks. The selected day and the list
  /// stay; only a tap selects (decision 0016).
  void changeWeek(int delta) {
    final w = state.week;
    final week = DateTime(w.year, w.month, w.day + 7 * delta);
    // The month the week unfolds to: its Thursday's, as the header names it.
    final thu = DateTime(week.year, week.month, week.day + 3);
    emit(state.copyWith(week: week, month: DateTime(thu.year, thu.month)));
  }

  void openMonth() => emit(state.copyWith(monthOpen: true));

  /// Folds the month to a week by dragging up: the selected day's, else
  /// today's, else the month's first.
  void foldToWeek() {
    final week = foldWeek(state.month, state.selectedDay, state.today);
    emit(state.copyWith(week: week, monthOpen: false));
  }

  void toggleCalendar() =>
      emit(state.copyWith(calendarExpanded: !state.calendarExpanded));

  void clearDay() =>
      emit(state.copyWith(selectedDay: () => null, monthOpen: true));

  void changeMonth(int delta) => emit(
    state.copyWith(
      month: DateTime(state.month.year, state.month.month + delta),
    ),
  );

  void setView(ViewOptions v) => emit(state.copyWith(view: v));

  void startSearch() => emit(state.copyWith(query: () => ''));
  void search(String q) => emit(state.copyWith(query: () => q));
  void stopSearch() => emit(state.copyWith(query: () => null));

  void toggleCompleted() =>
      emit(state.copyWith(showCompleted: !state.showCompleted));
}

/// Home for a guest (v2-B52): the one place behind a read-only link, with the
/// same calendar, search and list. Nothing here changes a task.
class SharedCubit extends HomeCubit {
  SharedCubit(super.api, this.code, {super.now});

  final String code;

  /// Who shared it; null until loaded.
  String? sharedBy;

  /// The link was turned off, or never was one.
  bool off = false;

  @override
  Future<void> _load() async {
    final SharedPlace place;
    final User user;
    try {
      user = await _api.me();
      place = await _api.openLink(code);
    } on ApiException catch (e) {
      if (e.status != 404) rethrow;
      off = true;
      emit(state.copyWith(failed: true));
      return;
    }
    off = false;
    sharedBy = place.sharedBy.name;
    emit(
      state.copyWith(
        user: user,
        tabs: [place.tab],
        activeTab: place.tab,
        tasksByTab: {place.tab: place.tasks},
        membersByTab: {
          place.tab: [for (final u in place.people) Member(u, 'member')],
        },
      ),
    );
  }
}
