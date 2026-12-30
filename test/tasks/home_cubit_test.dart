import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/tasks/fixture_tasks_api.dart';
import 'package:tasko/tasks/home_cubit.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/task_rules.dart';

import '../fixture.dart';

/// Home and My Workbench on the exported variants (v2-B8), as Mira.
void main() {
  final now = DateTime(2026, 10, 7, 10); // a Wednesday
  late FixtureTasksApi api;
  late HomeCubit cubit;

  setUp(() async {
    api = fixtureApi(today: now);
    cubit = HomeCubit(api, now: () => now);
    await cubit.load();
  });

  TaskTab tab(String name) =>
      cubit.state.tabs.firstWhere((t) => t.name == name);
  final slugOf = {
    for (final r in (fixtureJson()['tasks'] as List).cast<Map>())
      r['id'] as int: r['slug'] as String,
  };
  Set<String> slugs(Iterable<Task> tasks) => {
    for (final t in tasks)
      if (!t.personal) ?slugOf[t.id],
  };

  test('signed out while Home reloads: nothing is thrown', () async {
    final reloading = cubit.reload();
    await cubit.close();
    await expectLater(reloading, completes);
  });

  test('home opens on All Tasks, then the projects; My Workbench has My '
      'Tasks, Private, then the same (0033, v2-B47)', () {
    expect(cubit.state.tabs.map((t) => t.name), [
      'my tasks',
      'all tasks',
      'private',
      'tech',
      'tasko-web',
      'tasko-app',
      'old-site',
    ]);
    expect(cubit.state.activeTab, TaskTab.allTasks);
    expect(cubit.state.homeTabs, [
      TaskTab.allTasks,
      tab('tech'),
      tab('tasko-web'),
      tab('tasko-app'),
      tab('old-site'),
    ]);
    expect(cubit.state.workspaceTabs, [
      TaskTab.myTasks,
      TaskTab.private,
      tab('tech'),
      tab('tasko-web'),
      tab('tasko-app'),
      tab('old-site'),
    ]);
    expect(cubit.state.tasksByTab.keys, isNot(contains(TaskTab.allTasks)));
    cubit.openWorkspace();
    expect(cubit.state.activeTab, TaskTab.myTasks);
    cubit.closeWorkspace();
    expect(cubit.state.activeTab, TaskTab.allTasks);
  });

  test('a cancelled project never reaches home: no chip, no task, no ring, '
      'no count (0029, v2-A7)', () {
    final cms = api.idOf('tasks', 'cms-frozen');
    expect(cubit.state.tabs.map((t) => t.name), isNot(contains('legacy-cms')));
    final everywhere = [
      for (final list in cubit.state.tasksByTab.values) ...list,
    ];
    expect(everywhere.map((t) => t.id), isNot(contains(cms)));
    expect(
      cubit.state.taskDays.values.expand((d) => d).map((t) => t.id),
      isNot(contains(cms)),
    );
    // cms-frozen is Mira's and six days late; only web-overdue counts.
    expect(cubit.state.workload.overdue, 1);
  });

  test('the workbench counts are the variants’ (v2-A6)', () {
    final w = cubit.state.workload;
    // web-in-progress, web-today, web-busy-3 and a private task.
    expect(w.inProgress, 4);
    expect(w.toReview, 1); // web-to-review
    expect(w.dueSoon, 3); // web-today, web-tomorrow and a private task
    expect(w.overdue, 1); // web-overdue
  });

  test('all tasks: every list group, and Completed (v2-A6)', () {
    final groups = {
      for (final s in cubit.state.sections) s.label: slugs(s.tasks).toSet(),
    };
    // With tech's two overdue recurring tasks (F8, 0024).
    expect(groups['OVERDUE'], {'web-overdue', 'occ-standup-4', 'occ-drive-2'});
    expect(groups['TODAY'], containsAll(['web-today', 'web-review']));
    expect(groups['TOMORROW'], containsAll(['web-tomorrow', 'web-to-review']));
    expect(
      groups.values.expand((g) => g),
      containsAll(['web-busy-1', 'app-waiting', 'web-unassigned']),
    );
    expect(
      slugs(cubit.state.completed),
      containsAll(['web-today-done', 'web-done', 'web-overdue-done']),
    );
  });

  test('all tasks: every division and project task, no private ones', () async {
    await api.createTask(
      (await api.myTabs()).firstWhere((t) => t.name == 'tech'),
      name: 'Rack the new server',
      priority: Priority.medium,
    );
    final cubit = HomeCubit(api, now: () => now);
    await cubit.load();
    final all = cubit.state.tasks;
    final team = [
      for (final MapEntry(key: tab, value: list)
          in cubit.state.tasksByTab.entries)
        if (tab.kind != TabKind.private) ...list,
    ];
    expect(all.map((t) => t.id).toSet(), team.map((t) => t.id).toSet());
    expect(all.where((t) => t.personal), isEmpty);
    expect(
      all.any((t) => t.name == 'Rack the new server'),
      isTrue,
      reason: 'division tasks are only reachable here',
    );
  });

  test('a failed load shows the retry state; retrying loads', () async {
    final failing = HomeCubit(_FailOnce(), now: () => now);
    await expectLater(failing.load(), throwsException);
    expect(failing.state.failed, isTrue);
    expect(failing.state.loading, isFalse);
    await failing.load();
    expect(failing.state.failed, isFalse);
    expect(failing.state.user, isNotNull);
  });

  test('my tasks: personal, assigned to me, and my reviews (0017)', () async {
    cubit.openWorkspace();
    final me = cubit.state.user!.id;
    final mine = cubit.state.tasks;
    // Every personal task.
    expect(
      mine.where((t) => t.personal).length,
      cubit.state.tasksByTab[TaskTab.private]!.length,
    );
    for (final t in mine.where((t) => !t.personal)) {
      final tab = cubit.state.tabOf(t)!;
      expect(
        t.assigneeId == me || (t.status == TaskStatus.review && canReview(tab)),
        isTrue,
        reason: t.name,
      );
    }
    // No task twice.
    expect(mine.map((t) => (t.id, t.personal)).toSet().length, mine.length);
  });

  test('my tasks: the dots count a review', () {
    cubit.openWorkspace();
    final review = cubit.state.tasks.firstWhere(
      (t) => t.status == TaskStatus.review && t.dueDate != null,
    );
    final day = dateOnly(review.dueDate!);
    expect(cubit.state.dueOn[day], contains(review));
  });

  // web-busy-1…4 are due on Tuesday the 13th.
  final busy = DateTime(2026, 10, 13);

  test(
    'changing tab loads its tasks and keeps the day filter (0016)',
    () async {
      cubit.selectDay(busy);
      await cubit.selectTab(tab('tasko-web'));
      expect(slugs(cubit.state.tasks), contains('web-busy-1'));
      expect(cubit.state.selectedDay, busy);
      expect(slugs(cubit.state.listed), {
        'web-busy-1',
        'web-busy-2',
        'web-busy-3',
        'web-busy-4',
      });
    },
  );

  test(
    'selecting a day filters and collapses; again keeps it (0016)',
    () async {
      await cubit.selectTab(tab('tasko-web'));
      cubit.selectDay(busy);
      expect(cubit.state.listed, hasLength(4));
      expect(
        cubit.state.listed.every((t) => isSameDay(t.dueDate!, busy)),
        true,
      );
      expect(cubit.state.showsWeek, isTrue);
      expect(cubit.state.week, DateTime(2026, 10, 12));
      cubit.selectDay(busy);
      expect(cubit.state.selectedDay, busy);
      expect(cubit.state.listed, hasLength(4));
    },
  );

  test('a day tap leaves the full-screen calendar', () {
    cubit.toggleCalendar();
    cubit.selectDay(DateTime(2026, 10, 20));
    expect(cubit.state.calendarExpanded, isFalse);
    expect(cubit.state.showsWeek, isTrue);
  });

  test('Today selects today from another month', () {
    cubit.changeMonth(2);
    cubit.goToToday();
    expect(cubit.state.selectedDay, DateTime(2026, 10, 7));
    expect(cubit.state.month, DateTime(2026, 10));
    expect(cubit.state.week, DateTime(2026, 10, 5));
  });

  test('swiping the week strip moves the week, not the selection', () async {
    await cubit.selectTab(tab('tasko-web'));
    cubit.selectDay(busy);
    final listed = cubit.state.listed;
    cubit.changeWeek(1);
    expect(cubit.state.week, DateTime(2026, 10, 19));
    expect(cubit.state.selectedDay, busy);
    expect(cubit.state.listed, listed);
    cubit.changeWeek(2);
    expect(cubit.state.week, DateTime(2026, 11, 2));
    expect(cubit.state.month, DateTime(2026, 11));
    cubit.changeWeek(-2);
    expect(cubit.state.week, DateTime(2026, 10, 19));
    expect(cubit.state.month, DateTime(2026, 10));
    // Sep 28 - Oct 4: its Thursday is Oct 1, so the week is October's.
    cubit.changeWeek(-3);
    expect(cubit.state.week, DateTime(2026, 9, 28));
    expect(cubit.state.month, DateTime(2026, 10));
  });

  test('folding to a week: the selected day, else today, else the first', () {
    cubit.foldToWeek();
    expect(cubit.state.showsWeek, isTrue);
    expect(cubit.state.week, DateTime(2026, 10, 5));
    cubit.openMonth();
    cubit.changeMonth(1);
    cubit.foldToWeek();
    expect(cubit.state.week, DateTime(2026, 10, 26)); // Nov 1's Monday
    cubit.selectDay(DateTime(2026, 11, 18));
    cubit.openMonth();
    cubit.foldToWeek();
    expect(cubit.state.week, DateTime(2026, 11, 16));
    expect(cubit.state.selectedDay, DateTime(2026, 11, 18));
  });

  test('clearing the day reopens the month', () {
    cubit.selectDay(busy);
    cubit.clearDay();
    expect(cubit.state.selectedDay, isNull);
    expect(cubit.state.monthOpen, isTrue);
    cubit.selectDay(busy);
    cubit.openMonth();
    expect(cubit.state.showsWeek, isFalse);
    expect(cubit.state.selectedDay, busy);
  });

  test('changing month moves the calendar only', () {
    cubit.changeMonth(1);
    expect(cubit.state.month, DateTime(2026, 11));
    cubit.changeMonth(-2);
    expect(cubit.state.month, DateTime(2026, 9));
  });
}

/// Fails the first `me()`, as when the phone is offline.
class _FailOnce extends FixtureTasksApi {
  _FailOnce() : super.fromJson(fixtureJson(), today: DateTime(2026, 10, 7));

  var _failed = false;

  @override
  Future<User> me() async {
    if (!_failed) {
      _failed = true;
      throw Exception('offline');
    }
    return super.me();
  }
}
