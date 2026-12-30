import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/screens/create_task_sheet.dart';
import 'package:tasko/tasks/tasks_api.dart';

import '../open_from_button.dart';

/// The v2 create sheet (B43): the icon row opens each picker; a line above
/// it says what is picked so far.
void main() {
  final now = DateTime(2026, 10, 7, 10);

  // What the sheet returned on Done; null on cancel.
  Task? created;

  // "my tasks" starts in private and lets the user pick the tab (0017).
  Future<void> openSheet(WidgetTester tester, String tab) async {
    created = null;
    final api = FakeTasksApi(today: now);
    final tabs = await api.myTabs();
    final mine = tab == 'my tasks';
    final target = tabs.firstWhere((t) => t.name == (mine ? 'private' : tab));
    await openFromButton(
      tester,
      (context) async => created = await showCreateTaskSheet(
        context,
        api: api,
        tab: target,
        tabs: mine ? tabs : null,
        today: now,
      ),
    );
  }

  Finder title() => find.descendant(
    of: find.byType(CreateTaskForm),
    matching: find.byType(TextField),
  );

  /// The sheet's own Done, or a picker's on top of it.
  Finder done() => find.widgetWithText(FilledButton, 'Done').last;

  Future<void> pick(WidgetTester tester, String icon) async {
    await tester.tap(find.byTooltip(icon));
    await tester.pumpAndSettle();
  }

  testWidgets('a team task: pick priority, date and assignee, then Done', (
    tester,
  ) async {
    await openSheet(tester, 'tasko-web');
    expect(find.text('tasko-web'), findsOneWidget);
    expect(find.byIcon(Icons.expand_more), findsNothing);
    for (final icon in ['Due date', 'Priority', 'Assignee', 'Proof']) {
      expect(find.byTooltip(icon), findsOneWidget);
    }
    expect(find.byTooltip('Repeat'), findsNothing, reason: 'a project');
    expect(find.text('Medium · Me'), findsOneWidget);
    expect(tester.widget<FilledButton>(done()).onPressed, isNull);

    await tester.enterText(title().first, 'Prepare demo');

    await pick(tester, 'Priority');
    expect(find.text('PRIORITY'), findsOneWidget);
    await tester.tap(find.text('High'));
    await tester.tap(done());
    await tester.pumpAndSettle();
    expect(find.text('High · Me'), findsOneWidget);

    await pick(tester, 'Due date');
    await tester.tap(find.bySemanticsLabel('Due 9'));
    await tester.tap(done());
    await tester.pumpAndSettle();
    expect(find.text('Oct 9, 09:00 · High · Me'), findsOneWidget);

    await pick(tester, 'Assignee');
    await tester.enterText(find.byType(TextField).last, 'an');
    await tester.pumpAndSettle();
    expect(find.text('Budi'), findsNothing);
    await tester.tap(find.text('Ana'));
    await tester.tap(done());
    await tester.pumpAndSettle();
    expect(find.text('Oct 9, 09:00 · High · Ana'), findsOneWidget);

    await tester.tap(done());
    await tester.pumpAndSettle();
    expect(find.byType(CreateTaskForm), findsNothing);
    expect(created?.name, 'Prepare demo');
    expect(created?.priority, Priority.high);
  });

  testWidgets('Cancel in a picker keeps the old value', (tester) async {
    await openSheet(tester, 'tasko-web');
    await pick(tester, 'Priority');
    await tester.tap(find.text('Urgent'));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Medium · Me'), findsOneWidget);
  });

  testWidgets('proof: PROOF TYPE offers File, Image and URL link (0030)', (
    tester,
  ) async {
    await openSheet(tester, 'tasko-web');
    await tester.tap(find.byTooltip('Proof'));
    await tester.pumpAndSettle();
    expect(find.text('PROOF TYPE'), findsOneWidget);
    for (final t in ['File', 'Image', 'URL link']) {
      expect(find.text(t), findsOneWidget);
    }
    ProofKind? chosen() => tester
        .widget<RadioGroup<ProofKind>>(find.byType(RadioGroup<ProofKind>))
        .groupValue;
    await tester.tap(find.text('Image'));
    await tester.pump();
    expect(chosen(), ProofKind.image);
    // Tapping it again clears it: no proof.
    await tester.tap(find.text('Image'));
    await tester.pump();
    expect(chosen(), isNull);
  });

  testWidgets('from my tasks: pick where, then create there (0017)', (
    tester,
  ) async {
    await openSheet(tester, 'my tasks');
    expect(find.text('Private'), findsOneWidget);
    expect(find.byTooltip('Assignee'), findsNothing);

    await tester.tap(find.byIcon(Icons.expand_more));
    await tester.pumpAndSettle();
    expect(find.text('CREATE IN'), findsOneWidget);
    await tester.tap(find.text('tasko-web').last);
    await tester.tap(done());
    await tester.pumpAndSettle();
    expect(find.text('tasko-web'), findsOneWidget);
    expect(find.byTooltip('Assignee'), findsOneWidget);
    expect(find.byTooltip('Proof'), findsOneWidget);

    await tester.enterText(title().first, 'Prepare demo');
    await tester.pump();
    await tester.tap(done());
    await tester.pumpAndSettle();
    expect(find.byType(CreateTaskForm), findsNothing);
    expect(created?.name, 'Prepare demo');
  });

  testWidgets('back to private drops the assignee and proof', (tester) async {
    await openSheet(tester, 'my tasks');
    await tester.tap(find.byIcon(Icons.expand_more));
    await tester.pumpAndSettle();
    await tester.tap(find.text('tech').last);
    await tester.tap(done());
    await tester.pumpAndSettle();
    expect(find.byTooltip('Assignee'), findsOneWidget);
    expect(find.byTooltip('Repeat'), findsOneWidget, reason: 'Mira leads tech');

    await tester.tap(find.byIcon(Icons.expand_more));
    await tester.pumpAndSettle();
    await tester.tap(find.text('private').last);
    await tester.tap(done());
    await tester.pumpAndSettle();
    expect(find.byTooltip('Assignee'), findsNothing);
    expect(find.byTooltip('Proof'), findsNothing);
    expect(find.byTooltip('Repeat'), findsNothing);
  });

  testWidgets('Private has only the calendar and the flag', (tester) async {
    await openSheet(tester, 'private');
    expect(find.text('Private'), findsOneWidget);
    expect(find.byTooltip('Due date'), findsOneWidget);
    expect(find.byTooltip('Priority'), findsOneWidget);
    expect(find.byTooltip('Repeat'), findsNothing);
    expect(find.byTooltip('Assignee'), findsNothing);
    expect(find.byTooltip('Proof'), findsNothing);
    expect(find.text('Medium'), findsOneWidget);
  });
}
