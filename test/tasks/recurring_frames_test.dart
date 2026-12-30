import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/tasks/fixture_tasks_api.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/screens/create_task_sheet.dart';
import 'package:tasko/tasks/screens/recurring_screen.dart';
import 'package:tasko/tasks/widgets/create_menu.dart';
import 'package:tasko/tasks/widgets/task_badges.dart';
import 'package:tasko/widgets/loading.dart';

import '../fixture.dart';

/// Fails the first list load: the error state, then Retry.
class _Flaky extends FixtureTasksApi {
  _Flaky(super.json, {required super.today}) : super.fromJson();

  var failures = 1;

  @override
  Future<RecurringList> recurringFor(TaskTab division) async {
    if (failures-- > 0) throw Exception('offline');
    return super.recurringFor(division);
  }
}

/// v2-B33: the Recurring list and the create and rule sheets against their
/// frames, on the fixture's F8 cases (v2-A23), in dark and light. Today is
/// Wed, Oct 7, 10:00; Ana leads tech, Mira is a member, Indra leads the
/// empty design division.
void main() {
  final today = DateTime(2026, 10, 7, 10);

  Future<FixtureTasksApi> open(
    WidgetTester tester,
    ThemeData theme, {
    FixtureTasksApi? api,
    String viewer = 'mira',
    bool settle = true,
  }) async {
    tester.view.physicalSize = const Size(426 * 3, 930 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final a = api ?? fixtureApi(today: today, viewer: viewer);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: inShell(a, today, RecurringTab(onHome: () {}, now: today)),
        ),
      ),
    );
    if (settle) await tester.pumpAndSettle();
    return a;
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  for (final (mode, theme) in [('dark', darkTheme), ('light', lightTheme)]) {
    group(mode, () {
      testWidgets('recurring ! setup-list ! schedule-rows: a member reads '
          'every state, and can make only a task', (tester) async {
        await open(tester, theme);
        expect(find.text('Recurring'), findsOneWidget);
        expect(find.text('@tech'), findsOneWidget);
        expect(find.text('5 RUNNING · 1 PAUSED · 1 ENDED'), findsOneWidget);
        await tap(tester, find.byType(CreateRing));
        expect(find.text('New Task'), findsOneWidget);
        expect(find.text('New Recurring Task'), findsNothing);
        await tester.tapAt(const Offset(10, 600));
        await tester.pumpAndSettle();
        for (final line in [
          'Budi · Every weekday · next Thu, Oct 8',
          'Budi · Every week on Mon · next Mon, Oct 12 · 3 left',
          'Rangga Aditya Pratama Wijayakusuma · Every month · next Fri, '
              'Oct 9 · until Feb 4, 2027',
          'Every 3 months · starts Fri, Oct 16',
          'Rangga Aditya Pratama Wijayakusuma · Every week on Fri · paused '
              'since Oct 2',
          'Budi · Every week on Wed · ended Sep 7',
        ]) {
          expect(find.text(line), findsOneWidget, reason: line);
        }
        expect(find.text('5 tasks'), findsOneWidget);
        expect(find.text('Not started'), findsOneWidget);
        final badges = tester.widgetList<RecurringBadge>(
          find.byType(RecurringBadge),
        );
        expect(badges.map((b) => b.status), [
          RecurringStatus.active,
          RecurringStatus.active,
          RecurringStatus.active,
          RecurringStatus.active,
          RecurringStatus.notStarted,
          RecurringStatus.paused,
          RecurringStatus.ended,
        ]);
        final ended = tester.widget<Opacity>(
          find
              .ancestor(
                of: find.text('Old deploy checklist'),
                matching: find.byType(Opacity),
              )
              .first,
        );
        expect(ended.opacity, 0.5);
      });

      testWidgets('an empty division, for its lead', (tester) async {
        await open(tester, theme, viewer: 'indra');
        expect(find.text('@design'), findsOneWidget);
        expect(find.text('No recurring tasks yet'), findsOneWidget);
        expect(find.text('Make one with the + button'), findsOneWidget);
      });

      testWidgets('loading, then a failed load and Retry', (tester) async {
        await open(
          tester,
          theme,
          api: _Flaky(fixtureJson(), today: today),
          settle: false,
        );
        await tester.pump();
        expect(find.byType(SkeletonBox), findsWidgets);
        await tester.pumpAndSettle();
        expect(find.text("Couldn't load recurring tasks"), findsOneWidget);
        await tap(tester, find.text('Retry'));
        expect(find.text('Standup notes'), findsOneWidget);
      });

      testWidgets('recurring ! create-recurring-sheet and the rule sheet: a '
          'lead makes one from the ring', (tester) async {
        await open(tester, theme, viewer: 'ana');
        await tap(tester, find.byType(CreateRing));
        await tap(tester, find.text('New Recurring Task'));
        expect(find.text('New recurring task'), findsOneWidget);
        expect(find.byTooltip('Due date'), findsNothing);
        expect(find.byTooltip('Repeat'), findsOneWidget);
        expect(
          find.text('Every week on Wed · 09:00 · never ends'),
          findsOneWidget,
        );
        await tester.enterText(
          find.byType(TextField).first,
          'Server room check',
        );

        await tap(tester, find.text('Every week on Wed · 09:00 · never ends'));
        expect(find.text('Recurring'), findsWidgets);
        expect(
          find.text('Creates a new task every week on Wed at 09:00.'),
          findsOneWidget,
        );
        await tap(tester, find.byKey(const ValueKey('weekday-1')));
        await tap(tester, find.byKey(const ValueKey('weekday-3')));
        await tap(tester, find.text('After'));
        expect(
          find.text('Creates a new task every week on Mon at 09:00.'),
          findsOneWidget,
        );
        await tap(tester, find.text('Done').last);
        expect(
          find.text('Every week on Mon · 09:00 · after 10 tasks'),
          findsOneWidget,
        );

        await tap(tester, find.text('Done'));
        expect(find.text('Server room check'), findsOneWidget);
        expect(find.text('6 RUNNING · 1 PAUSED · 1 ENDED'), findsOneWidget);
      });

      testWidgets('home ! create-task-sheet ! recurring-clicked: weekly, then '
          'monthly with its day', (tester) async {
        tester.view.physicalSize = const Size(426 * 3, 930 * 3);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final api = fixtureApi(today: today, viewer: 'ana');
        final tech = (await api.myTabs()).firstWhere((t) => t.name == 'tech');
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showCreateTaskSheet(
                    context,
                    api: api,
                    tab: tech,
                    today: today,
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        );
        await tap(tester, find.text('open'));
        expect(find.text('New task'), findsOneWidget);
        await tap(tester, find.byTooltip('Repeat'));
        expect(find.text('On day'), findsNothing, reason: 'weekly');
        expect(find.byKey(const ValueKey('weekday-3')), findsOneWidget);
        await tap(tester, find.text('Week'));
        await tap(tester, find.text('Month').last);
        expect(find.text('On day'), findsOneWidget);
        expect(find.byKey(const ValueKey('weekday-3')), findsNothing);
        await tap(tester, find.text('Done').last);
        expect(find.text('Every month · 09:00 · never ends'), findsOneWidget);
      });
    });
  }
}
