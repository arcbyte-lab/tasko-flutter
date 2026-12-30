import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_colors.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/tasks/fixture_tasks_api.dart';
import 'package:tasko/tasks/home_cubit.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/screens/home_panel.dart';
import 'package:tasko/tasks/screens/home_view.dart';
import 'package:tasko/tasks/screens/project_sheets.dart';
import 'package:tasko/tasks/tasks_api.dart';

import '../fixture.dart';

/// v2-B20: the project menu by role, Info, Duplicate and Cancel, as drawn,
/// every variant in dark and light, on the fixture's brand-refresh (Ana
/// owner and tech admin, Citra PIC and supervisor, Budi member, Dimas viewer).
void main() {
  final today = DateTime(2026, 10, 7);
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  const items = [
    'Open info',
    'Open team',
    'Share',
    'Duplicate project',
    'Edit project',
    'Cancel project',
  ];

  /// Long-presses brand-refresh's chip, scrolled into view first.
  Future<void> holdBrand(WidgetTester tester) async {
    final chip = find.descendant(
      of: find.byType(TabChips),
      matching: find.text('brand-refresh'),
    );
    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    await tester.longPress(chip);
    await tester.pumpAndSettle();
  }

  for (final (mode, theme, colors) in [
    ('dark', darkTheme, AppColors.dark),
    ('light', lightTheme, AppColors.light),
  ]) {
    group(mode, () {
      late FixtureTasksApi api;
      late HomeCubit cubit;

      Future<void> home(WidgetTester tester, String viewer) async {
        tester.view.physicalSize = const Size(426 * 3, 930 * 3);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        api = fixtureApi(today: today, viewer: viewer);
        cubit = HomeCubit(api, now: () => today);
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
        await holdBrand(tester);
      }

      List<String> menu() => [
        for (final i in items)
          if (find.text(i).evaluate().isNotEmpty) i,
      ];

      for (final (viewer, shown) in [
        ('ana', items),
        ('citra', items.take(5).toList()),
        ('dimas', items.take(2).toList()),
      ]) {
        testWidgets('the menu as $viewer', (tester) async {
          await home(tester, viewer);
          expect(menu(), shown);
          if (shown.contains('Cancel project')) {
            final cancel = tester.widget<Text>(find.text('Cancel project'));
            expect(cancel.style?.color, colors.actionDanger);
          }
        });
      }

      testWidgets('Info: status, progress, counts, due, division, people', (
        tester,
      ) async {
        await home(tester, 'ana');
        await tester.tap(find.text('Open info'));
        await tester.pumpAndSettle();
        for (final t in [
          'PROJECT INFO',
          'brand-refresh',
          'In Progress',
          'New logo, colours and landing page for the 2027 launch.',
          'Progress',
          '1 of 6 tasks · 17%',
          'Waiting 3',
          'In Progress 1',
          'Under Review 1',
          'Done 1',
          'Oct 30 · 23 days left',
          'tech',
          'Owner · Me',
          'PIC · Citra',
          '4 members',
        ]) {
          expect(
            find.descendant(
              of: find.byType(ProjectInfoSheet),
              matching: find.text(t),
            ),
            findsOneWidget,
            reason: t,
          );
        }
        final bar = tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        );
        expect(bar.value, closeTo(1 / 6, 0.001));
        // "4 members" opens the team.
        await tester.tap(find.text('4 members'));
        await tester.pumpAndSettle();
        expect(find.byType(TeamSheet), findsOneWidget);
      });

      testWidgets('Duplicate: "(copy)", three modes, the copy selected', (
        tester,
      ) async {
        await home(tester, 'citra');
        await tester.tap(find.text('Duplicate project'));
        await tester.pumpAndSettle();
        expect(find.text('DUPLICATE PROJECT'), findsOneWidget);
        expect(find.text('brand-refresh (copy)'), findsOneWidget);
        expect(find.text('COPY'), findsOneWidget);
        for (final m in [
          'Tasks only',
          'Tasks and team',
          'Tasks, team and assignees',
        ]) {
          expect(find.text(m), findsOneWidget);
        }
        await tester.tap(find.text('Tasks and team'));
        await tester.pump();
        await tester.tap(find.widgetWithText(FilledButton, 'Duplicate'));
        await tester.pumpAndSettle();
        expect(cubit.state.activeTab?.name, 'brand-refresh (copy)');
        final team = {
          for (final m in await api.membersOf(cubit.state.activeTab!))
            m.user.name: m.role,
        };
        expect(team, {
          'Citra': 'owner',
          'Ana': 'member',
          'Budi': 'member',
          'Dimas': 'viewer',
        });
      });

      testWidgets(
        'Cancel: the open tasks; Keep keeps it, Cancel removes the chip',
        (tester) async {
          await home(tester, 'ana');
          await tester.tap(find.text('Cancel project'));
          await tester.pumpAndSettle();
          expect(find.text('CANCEL PROJECT'), findsOneWidget);
          expect(find.text('Cancel “brand-refresh”?'), findsOneWidget);
          expect(
            find.text(
              'It moves to Cancelled with 5 tasks still open. '
              'The team keeps read access.',
            ),
            findsOneWidget,
          );
          await tester.tap(find.text('Keep project'));
          await tester.pumpAndSettle();
          expect(
            cubit.state.tabs.map((t) => t.name),
            contains('brand-refresh'),
          );

          await holdBrand(tester);
          await tester.tap(find.text('Cancel project'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Cancel project').last);
          await tester.pumpAndSettle();
          expect(
            cubit.state.tabs.map((t) => t.name),
            isNot(contains('brand-refresh')),
          );
          expect(
            find.descendant(
              of: find.byType(TabChips),
              matching: find.text('brand-refresh'),
            ),
            findsNothing,
          );
        },
      );
    });
  }

  test('a due date reads as the frames write it', () {
    expect(dueSummary(DateTime(2026, 10, 30), today), 'Oct 30 · 23 days left');
    expect(dueSummary(today, today), 'Oct 7 · due today');
    expect(dueSummary(DateTime(2026, 10, 3), today), 'Oct 3 · 4 days overdue');
  });

  test('a project status reads as a badge', () {
    expect(projectStatusBadge(ProjectStatus.planning), isA<Widget>());
  });
}
