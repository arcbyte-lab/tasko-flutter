import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/tasks/fixture_tasks_api.dart';
import 'package:tasko/tasks/home_cubit.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/screens/home_panel.dart';
import 'package:tasko/tasks/screens/home_view.dart';
import 'package:tasko/tasks/task_rules.dart';
import 'package:tasko/tasks/tasks_api.dart';
import 'package:tasko/tasks/widgets/home_calendar.dart';

import '../fixture.dart';

/// Home and My Workbench against the frames (v2-B10): `home ! default`,
/// `home ! scrolled-down`, `home ! empty` and `home ! my-workbench`, each
/// variant in dark and light, on the fixture. Listeners: `home_listeners_test`.
void main() {
  final now = DateTime(2026, 10, 7, 10); // a Wednesday
  late HomeCubit cubit;

  Future<void> pump(
    WidgetTester tester,
    ThemeData theme, {
    String viewer = 'mira',
  }) async {
    tester.view.physicalSize = const Size(393 * 3, 1400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final api = fixtureApi(today: now, viewer: viewer);
    cubit = HomeCubit(api, now: () => now);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: RepositoryProvider<TasksApi>.value(
          value: api,
          child: BlocProvider.value(
            value: cubit..load().ignore(),
            child: const HomePanel(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder list() => find.descendant(
    of: find.byType(TaskList),
    matching: find.byType(Scrollable),
  );

  Finder day(int d) => find.bySemanticsLabel(RegExp('^Day $d(,|\$)'));

  // The arcs of [d]'s ring.
  Set<DayMark> ringOf(WidgetTester tester, int d) => {
    for (final p in tester.widgetList<CustomPaint>(
      find.descendant(of: day(d), matching: find.byType(CustomPaint)),
    ))
      if (p.foregroundPainter case final DayRingPainter ring) ...ring.marks,
  };

  List<String?> texts(WidgetTester tester, Finder of) => [
    for (final t in tester.widgetList<Text>(
      find.descendant(of: of, matching: find.byType(Text)),
    ))
      t.data,
  ];

  const counts = [
    '4',
    'In progress',
    '1',
    'To review',
    '3',
    'Due soon',
    '1',
    'Overdue',
  ];

  for (final (mode, theme) in [('dark', darkTheme), ('light', lightTheme)]) {
    group(mode, () {
      testWidgets('home ! default: title, name and role, chips, calendar, '
          'groups and the workbench card', (tester) async {
        await pump(tester, theme);
        expect(find.text('Home'), findsOneWidget);
        expect(find.text('Mira'), findsOneWidget);
        expect(find.text('Member @tech'), findsOneWidget);
        expect(
          texts(tester, find.byType(TabChips)),
          ['All Tasks', 'tech', 'tasko-web', 'tasko-app', 'old-site'],
          reason: 'no Private, no cancelled project (0033, 0029)',
        );
        expect(find.text('October 2026'), findsOneWidget);
        for (final g in ['OVERDUE', 'TOMORROW']) {
          expect(find.text(g), findsOneWidget, reason: g);
        }
        expect(find.text('TODAY'), findsNWidgets(2)); // the button and group
        expect(texts(tester, find.byType(WorkbenchCard)), [
          'MY WORKBENCH',
          ...counts,
        ]);
        // tech's recurring tasks (F8) fill the list: LATER is a scroll away.
        await tester.scrollUntilVisible(
          find.text('LATER'),
          100,
          scrollable: list(),
        );
        expect(find.text('LATER'), findsOneWidget);
      });

      testWidgets('only a chip with a menu has a ring (v2-B47)', (
        tester,
      ) async {
        await pump(tester, theme);
        for (final (name, ring) in [
          ('All Tasks', false),
          ('tech', false),
          ('tasko-web', true),
        ]) {
          expect(
            find.byKey(ValueKey('ring $name')),
            ring ? findsOneWidget : findsNothing,
            reason: name,
          );
        }
      });

      testWidgets('a division chip lists only that division\'s own tasks '
          '(v2-A66)', (tester) async {
        await pump(tester, theme);
        await tester.tap(
          find.descendant(
            of: find.byType(TabChips),
            matching: find.text('tech'),
          ),
        );
        await tester.pumpAndSettle();
        expect(cubit.state.activeTab?.kind, TabKind.division);
        final projects = {
          for (final MapEntry(key: tab, value: tasks)
              in cubit.state.tasksByTab.entries)
            if (tab.kind == TabKind.project) ...tasks.map((t) => t.id),
        };
        expect(cubit.state.tasks, isNotEmpty);
        expect(
          cubit.state.tasks.map((t) => t.id).toSet(),
          isNot(anyElement(isIn(projects))),
        );
      });

      testWidgets('days show rings: one arc per kind of task due (0021)', (
        tester,
      ) async {
        await pump(tester, theme);
        expect(ringOf(tester, 4), {
          DayMark.overdue,
          DayMark.review,
          DayMark.done,
        });
        expect(ringOf(tester, 5), {DayMark.done});
        expect(ringOf(tester, 6), {DayMark.review});
        expect(ringOf(tester, 7), {DayMark.open, DayMark.review, DayMark.done});
        expect(ringOf(tester, 13), {DayMark.open}); // four tasks, one kind
        expect(ringOf(tester, 21), isEmpty);
      });

      testWidgets('the list ends in NO DATE and a folded Completed (n)', (
        tester,
      ) async {
        await pump(tester, theme);
        await tester.scrollUntilVisible(
          find.text('Completed (14)'),
          100,
          scrollable: list(),
        );
        expect(find.text('NO DATE'), findsOneWidget);
        expect(find.text('Clean up old branches'), findsOneWidget);
        expect(find.text('Book the team room'), findsNothing, reason: 'folded');
      });

      testWidgets('home ! scrolled-down: the month folds to this week', (
        tester,
      ) async {
        await pump(tester, theme);
        await tester.drag(list(), const Offset(0, -200));
        await tester.pumpAndSettle();
        for (var d = 5; d <= 11; d++) {
          expect(day(d), findsOneWidget, reason: 'Oct $d');
        }
        expect(day(4), findsNothing);
        expect(day(12), findsNothing);
      });

      testWidgets('home ! empty: no projects, no rings, the message', (
        tester,
      ) async {
        await pump(tester, theme, viewer: 'indra');
        expect(texts(tester, find.byType(TabChips)), ['All Tasks', 'design']);
        for (final d in [4, 7, 13]) {
          expect(ringOf(tester, d), isEmpty, reason: 'Oct $d');
        }
        expect(find.text('No tasks here'), findsOneWidget);
        expect(find.text('Tap + to add one'), findsOneWidget);
        expect(find.byType(WorkbenchCard), findsNothing, reason: 'no work');
      });

      testWidgets('home ! my-workbench: the counts, the chips, no calendar', (
        tester,
      ) async {
        await pump(tester, theme);
        await tester.tap(find.byType(WorkbenchCard));
        await tester.pumpAndSettle();
        expect(find.text('My Workbench'), findsOneWidget);
        expect(texts(tester, find.byType(WorkloadRow)), counts);
        expect(texts(tester, find.byType(TabChips)), [
          'My Tasks',
          'Private',
          'tech',
          'tasko-web',
          'tasko-app',
          'old-site',
        ]);
        expect(find.byType(HomeCalendar), findsNothing);
      });

      testWidgets('loading shows skeleton rows; a failure offers Retry', (
        tester,
      ) async {
        final api = _FailOnce(fixtureJson(), today: now);
        tester.view.physicalSize = const Size(393 * 3, 1400 * 3);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        cubit = HomeCubit(api, now: () => now);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: RepositoryProvider<TasksApi>.value(
              value: api,
              child: BlocProvider.value(value: cubit, child: const HomePanel()),
            ),
          ),
        );
        expect(find.byKey(const Key('home-skeleton')), findsOneWidget);
        await cubit.load().catchError((_) {});
        await tester.pumpAndSettle();
        expect(find.text("Couldn't load your tasks"), findsOneWidget);
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('MY WORKBENCH'), findsOneWidget);
      });
    });
  }
}

/// Fails the first `me()`, as when the phone is offline.
class _FailOnce extends FixtureTasksApi {
  _FailOnce(super.json, {required super.today}) : super.fromJson();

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
