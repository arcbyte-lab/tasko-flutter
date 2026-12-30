import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_colors.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/tasks/screens/recurring_screen.dart';
import 'package:tasko/widgets/pill_button.dart';

import '../fixture.dart';

/// v2-B34: the recurring detail, its menu and delete confirm, edit, and an
/// occurrence's task detail, against their frames, on the fixture's F8 cases
/// (v2-A23), in dark and light. Today is Wed, Oct 7, 10:00; Ana leads tech,
/// Mira is a member.
void main() {
  final today = DateTime(2026, 10, 7, 10);

  Future<void> open(
    WidgetTester tester,
    ThemeData theme, {
    String viewer = 'ana',
    String schedule = 'Standup notes',
  }) async {
    tester.view.physicalSize = const Size(426 * 3, 930 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: inShell(
            fixtureApi(today: today, viewer: viewer),
            today,
            RecurringTab(onHome: () {}, now: today),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text(schedule));
  }

  for (final (mode, theme) in [('dark', darkTheme), ('light', lightTheme)]) {
    group(mode, () {
      testWidgets('recurring ! detail: the header, chips and OCCURRENCES, '
          'with a lead’s actions', (tester) async {
        await open(tester, theme);
        expect(find.text('RECURRING'), findsOneWidget);
        expect(find.text('Every weekday · 09:00'), findsOneWidget);
        expect(find.text('@tech'), findsOneWidget);
        expect(find.text('Medium'), findsOneWidget);
        expect(
          find.text('Next Thu, Oct 8, 09:00 · never ends'),
          findsOneWidget,
        );
        expect(find.text('Budi'), findsOneWidget);
        expect(find.text('OCCURRENCES'), findsOneWidget);
        expect(find.text('5 tasks'), findsOneWidget);
        expect(find.text('Wed, Oct 7 · 09:00'), findsOneWidget);
        // Done a day late: its finish time is red.
        final late = tester.widget<Text>(find.text('Oct 4, 00:00'));
        expect(
          late.style!.color,
          AppColors.of(tester.element(find.text('Oct 4, 00:00'))).tintRedText,
        );
        for (final t in ['Edit', 'More']) {
          expect(find.byTooltip(t), findsOneWidget, reason: t);
        }
        expect(find.textContaining('. tech'), findsNothing, reason: 'the code');
      });

      testWidgets('a member reads it, with no actions', (tester) async {
        await open(tester, theme, viewer: 'mira');
        expect(find.text('Every weekday · 09:00'), findsOneWidget);
        for (final t in ['Edit', 'More']) {
          expect(find.byTooltip(t), findsNothing, reason: t);
        }
      });

      testWidgets('recurring ! detail ! paused: pause, then start makes the '
          'next task', (tester) async {
        await open(tester, theme);
        await tap(tester, find.byTooltip('More'));
        expect(find.text('Start'), findsNothing);
        await tap(tester, find.text('Pause'));
        expect(
          find.text('Paused · no new tasks until started'),
          findsOneWidget,
        );
        await tap(tester, find.byTooltip('More'));
        expect(find.text('Pause'), findsNothing);
        await tap(tester, find.text('Start'));
        expect(find.text('6 tasks'), findsOneWidget);
      });

      testWidgets('a paused one opens paused', (tester) async {
        await open(tester, theme, schedule: 'Clean the shared drive');
        expect(
          find.text('Paused · no new tasks until started'),
          findsOneWidget,
        );
      });

      testWidgets('recurring ! detail ! more-menu: Stop recurring asks first '
          '(v2-B55)', (tester) async {
        await open(tester, theme);
        await tap(tester, find.byTooltip('More'));
        expect(find.text('Stop recurring'), findsOneWidget);
        expect(find.text('Delete'), findsOneWidget);
        await tap(tester, find.text('Stop recurring'));
        expect(find.text('Stop “Standup notes”?'), findsOneWidget);
        await tap(tester, find.text('Cancel'));
        expect(find.text('Ended'), findsNothing);
        await tap(tester, find.byTooltip('More'));
        await tap(tester, find.text('Stop recurring'));
        await tap(tester, find.widgetWithText(PillButton, 'Stop recurring'));
        expect(find.text('Ended'), findsOneWidget);
        expect(find.byTooltip('Edit'), findsNothing);
        await tap(tester, find.byTooltip('More'));
        expect(find.text('Delete'), findsOneWidget);
        expect(find.text('Pause'), findsNothing);
      });

      testWidgets('stopped while it is being edited: the edit closes', (
        tester,
      ) async {
        await open(tester, theme);
        await tap(tester, find.byTooltip('Edit'));
        await tap(tester, find.byTooltip('More'));
        await tap(tester, find.text('Stop recurring'));
        await tap(tester, find.widgetWithText(PillButton, 'Stop recurring'));
        expect(find.text('Save changes'), findsNothing);
        expect(find.text('Ended'), findsOneWidget);
      });

      testWidgets('recurring ! detail ! delete-confirm: its counts, then the '
          'list without it', (tester) async {
        await open(tester, theme);
        await tap(tester, find.byTooltip('More'));
        await tap(tester, find.text('Delete'));
        expect(find.text('DELETE RECURRING TASK'), findsOneWidget);
        expect(find.text('Delete “Standup notes”?'), findsOneWidget);
        expect(
          find.text(
            "Its 1 waiting task is deleted too. The 4 other tasks are kept. "
            "This can't be undone.",
          ),
          findsOneWidget,
        );
        await tap(tester, find.text('Delete').last);
        expect(find.text('Recurring'), findsOneWidget);
        expect(find.text('Standup notes'), findsNothing);
      });

      testWidgets('recurring ! detail ! edit: the hint, then a new name from '
          'the next task on', (tester) async {
        await open(tester, theme);
        await tap(tester, find.byTooltip('Edit'));
        expect(
          find.text(
            'Changes apply from the next task. Tasks already created keep '
            'their dates and details.',
          ),
          findsOneWidget,
        );
        expect(find.text('Save changes'), findsOneWidget);
        await tester.enterText(
          find.byType(TextFormField).first,
          'Daily standup',
        );
        await tap(tester, find.text('Save changes'));
        expect(find.text('Daily standup'), findsOneWidget);
        expect(find.text('Wed, Oct 7 · 09:00'), findsOneWidget);
        expect(find.byTooltip('Edit'), findsOneWidget);
        expect(find.text('Changes saved'), findsOneWidget);
        await tester.pump(const Duration(seconds: 3)); // the toast goes
      });

      testWidgets('edit: closing the rule sheet leaves no field focused, so '
          'no keyboard (F8 demo)', (tester) async {
        await open(tester, theme);
        await tap(tester, find.byTooltip('Edit'));
        await tap(tester, find.byType(TextFormField).first);
        Iterable<EditableText> focused() => tester
            .widgetList<EditableText>(find.byType(EditableText))
            .where((e) => e.focusNode.hasFocus);
        expect(focused(), hasLength(1), reason: 'the name, as in the demo');
        await tap(tester, find.text('Every weekday · 09:00'));
        await tap(tester, find.text('Cancel').last);
        expect(focused(), isEmpty);
      });

      testWidgets('recurring ! occurrence ! task-detail: the schedule chip, '
          'and back to it', (tester) async {
        await open(tester, theme);
        await tap(tester, find.text('Wed, Oct 7 · 09:00'));
        expect(find.text('STANDUP NOTES'), findsOneWidget);
        final chip = find.byKey(const Key('recurring-chip'));
        expect(
          find.descendant(of: chip, matching: find.text('Standup notes')),
          findsOneWidget,
        );
        await tap(tester, chip);
        expect(find.text('Every weekday · 09:00'), findsOneWidget);
        expect(find.text('RECURRING'), findsNothing);
      });
    });
  }
}

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.tap(f);
  await tester.pumpAndSettle();
}
