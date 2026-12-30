import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_colors.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/tasks/fixture_tasks_api.dart';
import 'package:tasko/tasks/home_cubit.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/screens/create_task_sheet.dart';
import 'package:tasko/tasks/screens/home_panel.dart';
import 'package:tasko/tasks/tasks_api.dart';
import 'package:tasko/tasks/widgets/pickers.dart';

import '../fixture.dart';

/// v2-B22: the create menu and sheet against `overlay ! create-menu` and
/// `home ! create-task-sheet ! *`, every variant in dark and light, on the
/// fixture. Recurring stays hidden until F8 (owner, 2026-12-04).
void main() {
  final today = DateTime(2026, 10, 7);
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final (mode, theme, colors) in [
    ('dark', darkTheme, AppColors.dark),
    ('light', lightTheme, AppColors.light),
  ]) {
    group(mode, () {
      late FixtureTasksApi api;
      late HomeCubit home;

      Future<void> onHome(WidgetTester tester, String viewer) async {
        tester.view.physicalSize = const Size(426 * 3, 930 * 3);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        api = fixtureApi(today: today, viewer: viewer);
        home = HomeCubit(api, now: () => today);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: RepositoryProvider<TasksApi>.value(
              value: api,
              child: BlocProvider.value(
                value: home..load().ignore(),
                child: const HomePanel(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      /// The sheet's title field, not Home's search.
      Finder title() => find
          .descendant(
            of: find.byType(CreateTaskForm),
            matching: find.byType(TextField),
          )
          .first;

      Future<void> openMenu(WidgetTester tester) async {
        await tester.tap(find.byTooltip('Create'));
        await tester.pumpAndSettle();
      }

      /// The sheet opened on [place] (a chip name, or null for where Home is).
      Future<void> openSheet(
        WidgetTester tester,
        String viewer, [
        String? place,
      ]) async {
        await onHome(tester, viewer);
        if (place != null) {
          await home.selectTab(
            home.state.tabs.firstWhere((t) => t.name == place),
          );
          await tester.pumpAndSettle();
        }
        await openMenu(tester);
        await tester.tap(find.text('New Task'));
        await tester.pumpAndSettle();
      }

      testWidgets('the menu: a lead gets New Project, New Task and New '
          'Recurring Task (F8), a member New Task', (tester) async {
        await onHome(tester, 'ana');
        await openMenu(tester);
        expect(find.text('New Project'), findsOneWidget);
        expect(find.text('New Task'), findsOneWidget);
        expect(find.text('New Recurring Task'), findsOneWidget);
        await tester.tapAt(const Offset(20, 600));
        await tester.pumpAndSettle();

        await onHome(tester, 'budi');
        await openMenu(tester);
        expect(find.text('New Project'), findsNothing);
        expect(find.text('New Task'), findsOneWidget);
        expect(find.text('New Recurring Task'), findsNothing);
      });

      testWidgets('private: the calendar and the flag only', (tester) async {
        await openSheet(tester, 'mira');
        // From All Tasks, a new task starts in Private (0017).
        expect(find.text('Private'), findsOneWidget);
        expect(find.byTooltip('Due date'), findsOneWidget);
        expect(find.byTooltip('Priority'), findsOneWidget);
        for (final t in ['Assignee', 'Proof', 'Repeat']) {
          expect(find.byTooltip(t), findsNothing, reason: t);
        }
        final hint = tester.widget<TextField>(title());
        expect(hint.decoration!.hintText, 'New task');
        expect(hint.style!.fontWeight, FontWeight.w600);
      });

      for (final place in ['tech', 'tasko-web']) {
        testWidgets('$place: assignee and proof; repeat in a lead’s division', (
          tester,
        ) async {
          await openSheet(tester, 'ana', place);
          for (final t in ['Due date', 'Priority', 'Assignee', 'Proof']) {
            expect(find.byTooltip(t), findsOneWidget, reason: t);
          }
          // A division's leads make recurring tasks; a project has none (0024).
          expect(
            find.byTooltip('Repeat'),
            place == 'tech' ? findsOneWidget : findsNothing,
          );
          expect(find.text('Medium · Me'), findsOneWidget);
        });
      }

      testWidgets('priority: four levels, bars in their own tint', (
        tester,
      ) async {
        await openSheet(tester, 'ana', 'tech');
        await tester.tap(find.byTooltip('Priority'));
        await tester.pumpAndSettle();
        expect(find.text('PRIORITY'), findsOneWidget);
        for (final p in ['Low', 'Medium', 'High', 'Urgent']) {
          expect(find.text(p), findsWidgets, reason: p);
        }
        Color bar(Priority p, int i) =>
            ((tester
                            .widgetList<Container>(
                              find.descendant(
                                of: find.byWidgetPredicate(
                                  (w) => w is PriorityBars && w.priority == p,
                                ),
                                matching: find.byType(Container),
                              ),
                            )
                            .elementAt(i))
                        .decoration!
                    as BoxDecoration)
                .color!;
        expect(bar(Priority.low, 0), colors.tintBlueText);
        expect(bar(Priority.low, 1), colors.tintBlueBorder);
        expect(bar(Priority.medium, 1), colors.tintAmberText);
        expect(bar(Priority.high, 2), colors.tintRedText);
        expect(bar(Priority.urgent, 3), colors.tintRoseText);
        expect(find.widgetWithText(FilledButton, 'Cancel'), findsOneWidget);
      });

      testWidgets('assignee: Me first, each role as written', (tester) async {
        await openSheet(tester, 'mira', 'tasko-web');
        await tester.tap(find.byTooltip('Assignee'));
        await tester.pumpAndSettle();
        expect(find.text('ASSIGNEE'), findsOneWidget);
        expect(find.text('Me'), findsOneWidget);
        expect(find.text('Owner'), findsOneWidget);
        expect(find.text('Person-in-charge'), findsOneWidget);
        await tester.tap(find.text('Budi'));
        await tester.tap(find.text('Done').last);
        await tester.pumpAndSettle();
        expect(find.text('Medium · Budi'), findsOneWidget);
      });

      testWidgets('proof type: File, Image, URL link, then created with it', (
        tester,
      ) async {
        await openSheet(tester, 'mira', 'tasko-web');
        await tester.tap(find.byTooltip('Proof'));
        await tester.pumpAndSettle();
        expect(find.text('PROOF TYPE'), findsOneWidget);
        expect(find.byType(Radio<ProofKind>), findsNWidgets(3));
        await tester.tap(find.text('Image'));
        await tester.tap(find.text('Done').last);
        await tester.pumpAndSettle();
        await tester.enterText(title(), 'Upload banners');
        await tester.pump();
        await tester.tap(find.widgetWithText(FilledButton, 'Done'));
        await tester.pumpAndSettle();
        expect(find.byType(CreateTaskForm), findsNothing);
        final made = (await api.tasksFor(
          home.state.tabs.firstWhere((t) => t.name == 'tasko-web'),
        )).firstWhere((t) => t.name == 'Upload banners');
        expect(made.proofRule, ProofKind.image);
      });

      testWidgets('a long title wraps without overflow; Done turns on', (
        tester,
      ) async {
        await openSheet(tester, 'mira', 'tasko-web');
        final done = find.widgetWithText(FilledButton, 'Done');
        expect(tester.widget<FilledButton>(done).onPressed, isNull);
        await tester.enterText(
          title(),
          'Prepare the launch checklist for every market and every store',
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(tester.widget<FilledButton>(done).onPressed, isNotNull);
      });
    });
  }

  test('roles read as the frames write them', () {
    expect(['person-in-charge', 'member', 'admin'].map(memberRoleLabel), [
      'Person-in-charge',
      'Member',
      'Admin',
    ]);
  });
}
