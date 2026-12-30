import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/tasks/screens/project_sheets.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/tasks/home_cubit.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/screens/home_panel.dart';
import 'package:tasko/tasks/screens/home_view.dart';
import 'package:tasko/tasks/task_rules.dart';
import 'package:tasko/tasks/tasks_api.dart';

/// Mira with no roles anywhere: a plain member of everything.
class _PlainMember extends FakeTasksApi {
  _PlainMember({required super.today});

  @override
  Future<List<TaskTab>> myTabs() async => [
    for (final t in await super.myTabs())
      TaskTab(t.kind, t.id, t.name, divisionId: t.divisionId),
  ];
}

/// A held project chip's menu (B40, frame `home ! project-on-hold !
/// actions-menu`). In the fake, Mira leads tech, owns tasko-web and is a
/// plain member of tasko-app; both projects sit in tech.
void main() {
  final now = DateTime(2026, 10, 7, 10);
  late HomeCubit cubit;
  const items = [
    'Open info',
    'Open team',
    'Share',
    'Duplicate project',
    'Edit project',
    'Cancel project',
  ];

  Future<void> pump(WidgetTester tester, [FakeTasksApi? api]) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final fake = api ?? FakeTasksApi(today: now);
    cubit = HomeCubit(fake, now: () => now);
    await tester.pumpWidget(
      MaterialApp(
        theme: darkTheme,
        home: RepositoryProvider<TasksApi>.value(
          value: fake,
          child: BlocProvider.value(
            value: cubit..load().ignore(),
            child: const HomePanel(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder chip(String name) =>
      find.descendant(of: find.byType(TabChips), matching: find.text(name));

  Future<void> hold(WidgetTester tester, String name) async {
    await tester.ensureVisible(chip(name));
    await tester.pumpAndSettle();
    await tester.longPress(chip(name));
    await tester.pumpAndSettle();
  }

  List<String> shown() => [
    for (final i in items)
      if (find.text(i).evaluate().isNotEmpty) i,
  ];

  testWidgets('the owner of a project in a division they lead gets every '
      'item; no Gantt (0031)', (tester) async {
    await pump(tester);
    await hold(tester, 'tasko-web');
    expect(shown(), items);
    expect(find.textContaining('Gantt'), findsNothing);
  });

  testWidgets('a plain member of the project: no Edit, no Cancel; Duplicate '
      'as a lead of its division', (tester) async {
    await pump(tester);
    await hold(tester, 'tasko-app');
    expect(shown(), ['Open info', 'Open team', 'Duplicate project']);
  });

  testWidgets('no roles anywhere: Open info and Open team only', (
    tester,
  ) async {
    await pump(tester, _PlainMember(today: now));
    await hold(tester, 'tasko-web');
    expect(shown(), ['Open info', 'Open team']);
  });

  testWidgets('a tap outside closes it; a short tap still selects the chip', (
    tester,
  ) async {
    await pump(tester);
    await hold(tester, 'tasko-web');
    await tester.tapAt(const Offset(20, 800));
    await tester.pumpAndSettle();
    expect(find.text('Open info'), findsNothing);
    expect(cubit.state.activeTab, TaskTab.allTasks);

    await tester.tap(chip('tasko-web'));
    await tester.pumpAndSettle();
    expect(cubit.state.activeTab, FakeTasksApi.taskoWeb);
    expect(find.text('Open info'), findsNothing);
  });

  testWidgets('Open team opens the team sheet (v2-B19)', (tester) async {
    await pump(tester);
    await hold(tester, 'tasko-web');
    await tester.tap(find.text('Open team'));
    await tester.pumpAndSettle();
    expect(find.byType(TeamSheet), findsOneWidget);
    expect(find.text('Add member'), findsOneWidget);
  });

  testWidgets('Open info opens the info sheet (v2-B20)', (tester) async {
    await pump(tester);
    await hold(tester, 'tasko-web');
    await tester.tap(find.text('Open info'));
    await tester.pumpAndSettle();
    expect(find.byType(ProjectInfoSheet), findsOneWidget);
  });

  test('duplicate needs a lead of the project\'s own division', () {
    const tech = TaskTab(TabKind.division, 1, 'tech', role: 'supervisor');
    const ops = TaskTab(TabKind.division, 2, 'ops', role: 'member');
    TaskTab project(int? division) =>
        TaskTab(TabKind.project, 9, 'p', divisionId: division);
    expect(canDuplicateProject(project(1), [tech, ops]), isTrue);
    expect(canDuplicateProject(project(2), [tech, ops]), isFalse);
    expect(
      canDuplicateProject(project(null), [tech, ops]),
      isFalse,
      reason: 'a server that does not send divisionId yet',
    );
  });
}
