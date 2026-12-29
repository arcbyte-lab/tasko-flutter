import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_colors.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/widgets/pickers.dart' show PriorityBars;
import 'package:tasko/tasks/widgets/task_row.dart';
import 'package:tasko/widgets/user_avatar.dart';

void main() {
  final now = DateTime(2026, 10, 7, 10);
  const mira = User(id: 1, name: 'Mira');
  const ana = User(id: 2, name: 'Ana');

  Task task({
    TaskStatus status = TaskStatus.inProgress,
    Priority priority = Priority.urgent,
    DateTime? due,
    String? code = 'TW-0042',
  }) => Task(
    id: 1,
    name: 'Fix login redirect',
    status: status,
    priority: priority,
    dueDate: due,
    code: code,
  );

  Future<void> pump(
    WidgetTester tester,
    TaskRow row, {
    ThemeData? theme,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? lightTheme,
        home: Scaffold(
          body: Align(alignment: Alignment.topCenter, child: row),
        ),
      ),
    );
    // A theme change animates; read the colours once it lands.
    await tester.pumpAndSettle();
  }

  Color? fillOf(WidgetTester tester, Finder f) =>
      (tester.widget<Container>(f).decoration as BoxDecoration).color;

  StatusMarkPainter mark(WidgetTester tester) =>
      tester
              .widget<CustomPaint>(
                find.descendant(
                  of: find.byType(StatusMark),
                  matching: find.byType(CustomPaint),
                ),
              )
              .painter!
          as StatusMarkPainter;

  Text text(WidgetTester tester, String s) => tester.widget(find.text(s));

  testWidgets('state first, then title, bars and place, date, avatar', (
    tester,
  ) async {
    await pump(
      tester,
      TaskRow(
        task: task(due: DateTime(2026, 10, 9)),
        now: now,
        onTap: () {},
        assignee: mira,
        mine: true,
        tabName: 'Tasko Web',
      ),
    );
    expect(tester.getSize(find.byType(TaskRow)).height, 56);
    final order = [
      find.byType(StatusMark),
      find.text('Fix login redirect'),
      find.text('Oct 9'),
      find.byType(UserAvatar),
    ].map(tester.getRect).toList();
    for (var i = 1; i < order.length; i++) {
      expect(order[i].left, greaterThan(order[i - 1].left));
    }
    expect(order.first.size, const Size.square(16));
    expect(order.last.size, const Size.square(20));
    expect(order.last.right, tester.getRect(find.byType(TaskRow)).right - 15);
    expect(
      tester.getTopLeft(find.byType(PriorityBars)).dx,
      order[1].left,
      reason: 'the bars start under the title',
    );
    expect(find.text('Tasko Web · TW-0042'), findsOneWidget);
    expect(
      text(tester, 'Fix login redirect').style?.fontWeight,
      FontWeight.w500,
    );
    // The state and the priority are not written out, and nothing to tick.
    expect(find.text('In Progress'), findsNothing);
    expect(find.text('Urgent'), findsNothing);
    expect(find.byType(Checkbox), findsNothing);
  });

  testWidgets('the icon of each status, in dark and light', (tester) async {
    for (final (theme, c) in [
      (lightTheme, AppColors.light),
      (darkTheme, AppColors.dark),
    ]) {
      for (final (status, color) in [
        (TaskStatus.todo, c.tintSlateText),
        (TaskStatus.waiting, c.tintSlateText),
        (TaskStatus.inProgress, c.tintBlueText),
        (TaskStatus.review, c.tintOrangeText),
        (TaskStatus.done, c.tintEmeraldText),
      ]) {
        await pump(
          tester,
          TaskRow(
            task: task(status: status),
            now: now,
            onTap: () {},
          ),
          theme: theme,
        );
        expect((mark(tester).status, mark(tester).color), (status, color));
      }
    }
  });

  testWidgets('a tap anywhere opens the task, the icon too', (tester) async {
    var opened = 0;
    await pump(tester, TaskRow(task: task(), now: now, onTap: () => opened++));
    await tester.tap(find.byType(StatusMark));
    await tester.tap(find.byType(UserAvatar));
    await tester.tap(find.text('Fix login redirect'));
    expect(opened, 3);
  });

  testWidgets('overdue is a red date, without the word', (tester) async {
    await pump(
      tester,
      TaskRow(
        task: task(due: DateTime(2026, 10, 3)),
        now: now,
        onTap: () {},
      ),
    );
    expect(text(tester, 'Oct 3').style?.color, AppColors.light.tintRedText);
    expect(find.textContaining('Overdue'), findsNothing);
    // In review it waits on the reviewer: not overdue.
    await pump(
      tester,
      TaskRow(
        task: task(status: TaskStatus.review, due: DateTime(2026, 10, 3)),
        now: now,
        onTap: () {},
      ),
    );
    expect(text(tester, 'Oct 3').style?.color, AppColors.light.textMuted);
  });

  testWidgets('a screen reader hears the status, priority and overdue', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    Future<String> heard(Task t) async {
      await pump(tester, TaskRow(task: t, now: now, onTap: () {}));
      return tester.getSemantics(find.byType(TaskRow)).label;
    }

    expect(
      await heard(task(due: DateTime(2026, 10, 3))),
      allOf(
        contains('In Progress'),
        contains('Fix login redirect'),
        contains('Urgent priority'),
        contains('Overdue Oct 3'),
      ),
    );
    expect(
      await heard(
        task(status: TaskStatus.todo, due: DateTime(2026, 10, 9), code: null),
      ),
      allOf(contains('To Do'), contains('Due Oct 9')),
    );
    handle.dispose();
  });

  testWidgets(
    'the avatar: blue for the viewer, slate for others, a disc for nobody',
    (tester) async {
      Finder avatar() => find.descendant(
        of: find.byType(UserAvatar),
        matching: find.byType(Container),
      );
      await pump(
        tester,
        TaskRow(
          task: task(),
          now: now,
          onTap: () {},
          assignee: mira,
          mine: true,
        ),
      );
      expect(fillOf(tester, avatar()), AppColors.light.actionPrimary);
      expect(text(tester, 'M').style?.fontSize, 10);
      await pump(
        tester,
        TaskRow(task: task(), now: now, onTap: () {}, assignee: ana),
      );
      expect(find.text('A'), findsOneWidget);
      expect(fillOf(tester, avatar()), AppColors.light.iconDefault);
      await pump(tester, TaskRow(task: task(), now: now, onTap: () {}));
      expect(find.byIcon(Icons.person_outline), findsOneWidget);
    },
  );

  testWidgets('a personal task has no code; no date or place, no problem', (
    tester,
  ) async {
    await pump(
      tester,
      TaskRow(
        task: task(code: null),
        now: now,
        onTap: () {},
        tabName: 'private',
      ),
    );
    expect(find.text('private'), findsOneWidget);
    expect(find.textContaining('Oct'), findsNothing);
    await pump(tester, TaskRow(task: task(code: null), now: now, onTap: () {}));
    expect(find.textContaining('·'), findsNothing);
    expect(tester.getSize(find.byType(TaskRow)).height, 56);
  });

  testWidgets('a long title and place give way to the date and the avatar', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pump(
      tester,
      TaskRow(
        task: Task(
          id: 1,
          name: 'Fix login redirect ' * 6,
          status: TaskStatus.inProgress,
          priority: Priority.low,
          dueDate: DateTime(2027, 12, 30),
          code: 'TW-0042',
        ),
        now: now,
        onTap: () {},
        assignee: mira,
        tabName: 'A project with a very long name indeed, really',
      ),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(TaskRow)).height, 56);
    expect(tester.getRect(find.byType(UserAvatar)).right, 345);
    expect(
      tester.getRect(find.byType(Text).first).right,
      lessThan(tester.getRect(find.text('Dec 30, 2027')).left),
    );
  });

  testWidgets('a done row has a grey title', (tester) async {
    await pump(
      tester,
      TaskRow(
        task: task(status: TaskStatus.done),
        now: now,
        onTap: () {},
      ),
    );
    final title = text(tester, 'Fix login redirect');
    expect(title.style?.color, AppColors.light.textMuted);
    expect(title.style?.decoration, isNull);
  });
}
