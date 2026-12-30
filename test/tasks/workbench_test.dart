import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/tasks/home_cubit.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/screens/home_panel.dart';
import 'package:tasko/tasks/screens/home_view.dart';
import 'package:tasko/tasks/tasks_api.dart';
import 'package:tasko/tasks/widgets/home_calendar.dart';

import '../fixture.dart';

/// My Workbench (B42, frame `home ! my-workbench`), on the variants (v2-B8).
void main() {
  final now = DateTime(2026, 10, 7, 10);
  late HomeCubit cubit;

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(393 * 3, 1400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final api = fixtureApi(today: now);
    cubit = HomeCubit(api, now: () => now);
    await tester.pumpWidget(
      MaterialApp(
        theme: darkTheme,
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
    await tester.tap(find.byType(WorkbenchCard));
    await tester.pumpAndSettle();
  }

  List<String?> chips(WidgetTester tester) => [
    for (final t in tester.widgetList<Text>(
      find.descendant(of: find.byType(TabChips), matching: find.byType(Text)),
    ))
      t.data,
  ];

  testWidgets('the home card opens it: the bell, counts, My Tasks / Private / '
      'division / project chips, the list, and no calendar', (tester) async {
    await open(tester);
    expect(find.byType(WorkbenchView), findsOneWidget);
    expect(find.text('My Workbench'), findsOneWidget);
    expect(find.text('HOME'), findsOneWidget); // the back pill
    expect(find.byTooltip('Notifications, unread'), findsOneWidget);
    expect(find.byTooltip('Create'), findsOneWidget);
    expect(find.text('In progress'), findsOneWidget);
    expect(chips(tester), [
      'My Tasks',
      'Private',
      'tech',
      'tasko-web',
      'tasko-app',
      'old-site',
    ]);
    expect(cubit.state.activeTab, TaskTab.myTasks);
    expect(find.byType(HomeCalendar), findsNothing);
    expect(find.text('OVERDUE'), findsOneWidget);
    expect(find.textContaining('Workspace'), findsNothing);
  });

  testWidgets('Private lists the personal tasks', (tester) async {
    await open(tester);
    await tester.tap(
      find.descendant(
        of: find.byType(TabChips),
        matching: find.text('Private'),
      ),
    );
    await tester.pumpAndSettle();
    expect(cubit.state.activeTab, TaskTab.private);
    expect(
      cubit.state.tasks,
      everyElement(isA<Task>().having((t) => t.personal, 'personal', isTrue)),
    );
  });

  testWidgets('a project chip opens its menu when held, as on Home', (
    tester,
  ) async {
    await open(tester);
    final chip = find.descendant(
      of: find.byType(TabChips),
      matching: find.text('tasko-web'),
    );
    await tester.ensureVisible(chip);
    await tester.longPress(chip);
    await tester.pumpAndSettle();
    expect(find.text('Open info'), findsOneWidget);
  });

  testWidgets('the back pill returns home on All Tasks', (tester) async {
    await open(tester);
    await tester.tap(find.text('HOME'));
    await tester.pumpAndSettle();
    expect(find.byType(WorkbenchView), findsNothing);
    expect(find.byType(HomeCalendar), findsOneWidget);
    expect(cubit.state.activeTab, TaskTab.allTasks);
  });

  testWidgets('the back gesture returns home too', (tester) async {
    await open(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(WorkbenchView), findsNothing);
    expect(find.text('Home'), findsOneWidget); // home's title now
  });
}
