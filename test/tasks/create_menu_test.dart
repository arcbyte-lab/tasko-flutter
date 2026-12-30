import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_colors.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/tasks/home_cubit.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/screens/create_task_sheet.dart';
import 'package:tasko/tasks/screens/home_panel.dart';
import 'package:tasko/tasks/screens/project_sheets.dart';
import 'package:tasko/tasks/tasks_api.dart';
import 'package:tasko/tasks/widgets/create_menu.dart';

/// Mira with no roles anywhere: a plain member of everything.
class _PlainMember extends FakeTasksApi {
  _PlainMember({required super.today});

  @override
  Future<List<TaskTab>> myTabs() async => [
    for (final t in await super.myTabs()) TaskTab(t.kind, t.id, t.name),
  ];
}

/// The create menu (B39, frame `overlay ! create-menu`). In the fake, Mira
/// leads tech.
void main() {
  final now = DateTime(2026, 10, 7, 10);
  late HomeCubit cubit;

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

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Create'));
    await tester.pumpAndSettle();
  }

  Color? ringFill(WidgetTester tester) => tester
      .widget<Material>(
        find.descendant(
          of: find.byType(CreateRing),
          matching: find.byType(Material),
        ),
      )
      .color;

  testWidgets('a lead gets New Project, New Task and New Recurring Task '
      '(F8); the ring stays pressed while open; a tap outside closes it', (
    tester,
  ) async {
    await pump(tester);
    expect(ringFill(tester), AppColors.dark.actionPrimary);
    await openMenu(tester);
    expect(find.text('New Project'), findsOneWidget);
    expect(find.text('New Task'), findsOneWidget);
    expect(find.text('New Recurring Task'), findsOneWidget);
    expect(ringFill(tester), AppColors.dark.actionPrimaryPressed);

    await tester.tapAt(const Offset(20, 600));
    await tester.pumpAndSettle();
    expect(find.text('New Task'), findsNothing);
    expect(ringFill(tester), AppColors.dark.actionPrimary);
  });

  testWidgets('a plain member gets New Task only (0010, 0012)', (tester) async {
    await pump(tester, _PlainMember(today: now));
    await openMenu(tester);
    expect(find.text('New Task'), findsOneWidget);
    expect(find.text('New Project'), findsNothing);
    expect(find.text('New Recurring Task'), findsNothing);
  });

  testWidgets('New Task opens the create sheet', (tester) async {
    await pump(tester);
    await openMenu(tester);
    await tester.tap(find.text('New Task'));
    await tester.pumpAndSettle();
    expect(find.byType(CreateTaskForm), findsOneWidget);
  });

  testWidgets('New Project makes a project and adds its chip', (tester) async {
    await pump(tester);
    await openMenu(tester);
    await tester.tap(find.text('New Project'));
    await tester.pumpAndSettle();
    expect(find.byType(CreateProjectForm), findsOneWidget);
    await tester.enterText(find.byKey(const Key('project-name')), 'Launch');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Done'));
    await tester.pumpAndSettle();
    expect(find.byType(CreateProjectForm), findsNothing);
    expect(cubit.state.activeTab?.name, 'Launch');
    expect(find.text('Launch'), findsOneWidget); // its chip
  });
}
