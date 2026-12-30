import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/tasks/fixture_tasks_api.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/screens/task_detail_page.dart';
import 'package:tasko/tasks/screens/task_sheets.dart';

import '../fixture.dart';

/// v2-B25: the detail on the fixture's F5 cases, in dark and light: the
/// reviewer chip, the task's own discussion, and a link standing in for an
/// Image proof.
void main() {
  final today = DateTime(2026, 10, 7, 10);

  late FixtureTasksApi api;

  Future<void> open(
    WidgetTester tester,
    ThemeData theme,
    String viewer,
    String slug, {
    bool down = false,
  }) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    api = down
        ? _Down(fixtureJson(), today: today, viewer: viewer)
        : fixtureApi(today: today, viewer: viewer);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => openTaskDetail(
              context,
              api: api,
              task: api.taskOf(slug),
              today: today,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  for (final (mode, theme) in [('dark', darkTheme), ('light', lightTheme)]) {
    group(mode, () {
      testWidgets('the reviewer chip names the project task’s reviewers', (
        tester,
      ) async {
        await open(tester, theme, 'budi', 'web-resubmitted');
        expect(find.text('Reviews: Ana, Mira'), findsOneWidget);
      });

      testWidgets('the task’s discussion: its thread, then a new comment', (
        tester,
      ) async {
        await open(tester, theme, 'budi', 'web-resubmitted');
        await tester.tap(find.byTooltip('Discussion'));
        await tester.pumpAndSettle();
        expect(find.text('DISCUSSION · 3'), findsOneWidget);
        expect(find.text('Added them under Breaking changes.'), findsOneWidget);
        await tester.enterText(
          find.widgetWithText(TextField, 'Write a comment…'),
          'Sent the new link',
        );
        await tester.tap(find.byTooltip('Send'));
        await tester.pumpAndSettle();
        expect(find.text('DISCUSSION · 4'), findsOneWidget);
        expect(find.text('Sent the new link'), findsOneWidget);
      });

      // An Image or File task picks from the phone instead (v2-B24); the
      // picker is native, so the cubit tests cover it.
      testWidgets('a Link task asks for a link', (tester) async {
        await open(tester, theme, 'budi', 'web-sub-link');
        await tester.tap(find.text('Submit proof'));
        await tester.pumpAndSettle();
        expect(find.text('Link (required)'), findsOneWidget);
        bool sendable() =>
            tester
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Send for review'),
                )
                .onPressed !=
            null;
        expect(sendable(), isFalse);
        await tester.enterText(find.byType(TextField).last, 'not a link');
        await tester.pump();
        expect(sendable(), isFalse);
        await tester.enterText(
          find.byType(TextField).last,
          'https://x.dev/a.png',
        );
        await tester.pump();
        await tester.tap(find.text('Send for review'));
        await tester.pumpAndSettle();
        expect(api.taskOf('web-sub-link').status, TaskStatus.review);
      });

      testWidgets('edit as a reviewer: priority and proof rule, then save', (
        tester,
      ) async {
        await open(tester, theme, 'mira', 'web-in-progress');
        await tester.tap(find.byTooltip('Edit'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('edit-title')), findsOneWidget);
        expect(find.text('Save changes'), findsOneWidget);
        expect(find.byKey(const Key('status-card')), findsNothing);
        expect(find.text('REVIEWER'), findsNothing); // 0040: nobody to pick

        await tester.enterText(
          find.byKey(const Key('edit-title')),
          'Fix the navbar on mobile',
        );
        await tester.tap(find.byKey(const Key('edit-priority')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('High').last);
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('edit-proof')));
        await tester.pumpAndSettle();
        expect(find.text('PROOF TYPE'), findsOneWidget);
        await tester.tap(find.text('Image'));
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        expect(find.text('Proof: Image'), findsOneWidget);

        await tester.tap(find.text('Save changes'));
        await tester.pumpAndSettle();
        final t = api.taskOf('web-in-progress');
        expect(t.name, 'Fix the navbar on mobile');
        expect(t.priority, Priority.high);
        expect(t.proofRule, ProofKind.image);
        expect(find.byKey(const Key('status-card')), findsOneWidget);
        expect(find.text('Changes saved'), findsOneWidget);
        await tester.pump(const Duration(seconds: 3)); // the toast leaves
      });

      testWidgets('edit as the assignee: no due date, assignee or rule', (
        tester,
      ) async {
        await open(tester, theme, 'budi', 'web-extension');
        await tester.tap(find.byTooltip('Edit'));
        await tester.pumpAndSettle();
        expect(
          find.text('Need more time? Ask for an extension.'),
          findsOneWidget,
        );
        for (final key in ['edit-due', 'edit-assignee', 'edit-proof']) {
          await tester.tap(find.byKey(Key(key)));
          await tester.pumpAndSettle();
        }
        expect(find.text('DUE DATE'), findsNothing);
        expect(find.text('ASSIGNEE'), findsNothing);
        expect(find.text('PROOF TYPE'), findsNothing);
      });

      testWidgets('Cancel drops the changes', (tester) async {
        await open(tester, theme, 'mira', 'web-in-progress');
        await tester.tap(find.byTooltip('Edit'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('edit-title')),
          'Something else',
        );
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.text('Fix navbar on mobile'), findsOneWidget);
        expect(api.taskOf('web-in-progress').name, 'Fix navbar on mobile');
      });

      testWidgets('in review the proof rule stays', (tester) async {
        await open(tester, theme, 'mira', 'web-resubmitted');
        await tester.tap(find.byTooltip('Edit'));
        await tester.pumpAndSettle();
        // In review: the rule can't change, so the proof chip doesn't open.
        await tester.tap(find.byKey(const Key('edit-proof')));
        await tester.pumpAndSettle();
        expect(find.text('PROOF TYPE'), findsNothing);
      });

      testWidgets(
        'More › Archive asks first, then archives with its sub-tasks',
        (tester) async {
          await open(tester, theme, 'mira', 'web-parent');
          await tester.tap(find.byTooltip('More'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Archive'));
          await tester.pumpAndSettle();
          expect(find.text('ARCHIVE TASK'), findsOneWidget);
          expect(
            find.text('Archive “Ship the settings page”?'),
            findsOneWidget,
          );
          expect(find.textContaining('with its 4 sub-tasks'), findsOneWidget);
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
          expect(find.text('Ship the settings page'), findsOneWidget);

          await tester.tap(find.byTooltip('More'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Archive'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Archive').last);
          await tester.pumpAndSettle();
          expect(find.text('open'), findsOneWidget); // back where it came from
          expect(
            () => api.task(api.idOf('tasks', 'web-parent')),
            throwsA(anything),
          );
        },
      );

      testWidgets('no More for someone who didn’t create the task', (
        tester,
      ) async {
        await open(tester, theme, 'budi', 'web-resubmitted');
        expect(find.byTooltip('More'), findsNothing);
      });

      testWidgets('SUBMISSIONS: under review, then declined with the note', (
        tester,
      ) async {
        await open(tester, theme, 'budi', 'web-resubmitted');
        await tester.tap(find.byTooltip('Submitted proofs'));
        await tester.pumpAndSettle();
        expect(find.text('SUBMISSIONS · 2'), findsOneWidget);
        expect(find.text('Under Review'), findsOneWidget);
        expect(find.text('Declined'), findsOneWidget);
        expect(
          find.textContaining('Ana: The link is private.'),
          findsOneWidget,
        );
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
        expect(find.text('SUBMISSIONS · 2'), findsNothing);
      });

      testWidgets('a reviewer declines with a note; it shows in SUBMISSIONS', (
        tester,
      ) async {
        await open(tester, theme, 'ana', 'web-resubmitted');
        await tester.tap(find.text('Reject'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, 'Add the date');
        await tester.pump();
        await tester.tap(find.widgetWithText(FilledButton, 'Reject').last);
        await tester.pumpAndSettle();
        expect(api.taskOf('web-resubmitted').status, TaskStatus.inProgress);
        await tester.tap(find.byTooltip('Submitted proofs'));
        await tester.pumpAndSettle();
        expect(find.text('Me: Add the date'), findsOneWidget);
      });

      testWidgets('REQUEST EXTENSION: a new date and a reason, then pending', (
        tester,
      ) async {
        await open(tester, theme, 'budi', 'web-needs-proof');
        await tester.tap(find.byTooltip('Request extension'));
        await tester.pumpAndSettle();
        expect(find.text('REQUEST EXTENSION'), findsOneWidget);
        bool sendable() =>
            tester
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Send request'),
                )
                .onPressed !=
            null;
        expect(sendable(), isFalse);
        await tester.tap(find.byKey(const Key('extension-new-due')));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Due 14'));
        await tester.tap(find.widgetWithText(FilledButton, 'Done').last);
        await tester.pumpAndSettle();
        expect(sendable(), isFalse); // the reason is required
        await tester.enterText(
          find.byKey(const Key('extension-reason')),
          'Waiting on the final screenshots from design, which need one more '
                  'review round with marketing before they can be shared. ' *
              3,
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Send request'));
        await tester.pumpAndSettle();
        expect(find.text('Extension requested'), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
        expect(find.byTooltip('Extension pending'), findsOneWidget);
      });

      testWidgets('a reviewer approves an extension: the due date moves', (
        tester,
      ) async {
        await open(tester, theme, 'ana', 'web-extension');
        expect(find.text('Extension requested'), findsOneWidget);
        expect(find.textContaining('Budi · new due'), findsOneWidget);
        expect(
          find.text('“Waiting on the final prices from sales.”'),
          findsOneWidget,
        );
        final asked = (await api.detail(
          api.taskOf('web-extension'),
        )).extension!.newDue;
        await tester.tap(find.text('Approve'));
        await tester.pumpAndSettle();
        expect(api.taskOf('web-extension').dueDate, asked);
        expect(find.byKey(const Key('extension-card')), findsNothing);
        expect(find.text('Extension approved'), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
      });

      testWidgets('a rejected extension says why, and can be asked again', (
        tester,
      ) async {
        await open(tester, theme, 'ana', 'web-extension');
        await tester.tap(find.text('Reject'));
        await tester.pumpAndSettle();
        expect(find.text('REJECT EXTENSION'), findsOneWidget);
        final send = find.widgetWithText(FilledButton, 'Reject').last;
        expect(tester.widget<FilledButton>(send).onPressed, isNull);
        await tester.enterText(find.byType(TextField), 'The date is fixed');
        await tester.pump();
        await tester.tap(send);
        await tester.pumpAndSettle();
        expect(find.text('Extension rejected'), findsOneWidget);
        expect(find.text('Me: The date is fixed'), findsOneWidget);
        expect(find.text('Approve'), findsNothing);
      });

      testWidgets('the one who asked can’t decide it', (tester) async {
        await open(tester, theme, 'budi', 'web-extension');
        expect(find.byKey(const Key('extension-card')), findsNothing);
        expect(find.byTooltip('Extension pending'), findsOneWidget);
      });

      testWidgets('deleting a sub-task asks first (v2-B49)', (tester) async {
        await open(tester, theme, 'mira', 'web-parent');
        final sub = (await api.detail(api.taskOf('web-parent'))).subtasks.last;
        final row = find.byKey(ValueKey('subtask-${sub.id}'));
        Future<void> delete(String answer) async {
          await tester.ensureVisible(row);
          await tester.fling(row, const Offset(-200, 0), 800);
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Delete sub-task'));
          await tester.pumpAndSettle();
          expect(find.text('Delete “${sub.name}”?'), findsOneWidget);
          await tester.tap(find.text(answer));
          await tester.pumpAndSettle();
        }

        await delete('Cancel');
        expect(row, findsOneWidget);
        await delete('Delete');
        expect(row, findsNothing);
      });

      testWidgets('an action that fails says so, and nothing changes', (
        tester,
      ) async {
        await open(tester, theme, 'ana', 'web-extension', down: true);
        await tester.tap(find.text('Approve'));
        await tester.pumpAndSettle();
        expect(find.text("Couldn't approve the extension"), findsOneWidget);
        expect(find.byKey(const Key('extension-card')), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
      });

      testWidgets('a task a schedule made has no Edit (owner, 2026-12-30)', (
        tester,
      ) async {
        await open(tester, theme, 'ana', 'occ-standup-5');
        expect(find.byTooltip('Edit'), findsNothing);
        expect(find.text('+ Add sub-task'), findsOneWidget);
      });

      testWidgets('an empty history', (tester) async {
        tester.view.physicalSize = const Size(393 * 3, 852 * 3);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => showSubmissions(
                  context,
                  proofs: const [],
                  meId: 1,
                  today: today,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.text('SUBMISSIONS · 0'), findsOneWidget);
        expect(find.text('Nothing sent yet.'), findsOneWidget);
      });

      testWidgets('a parent with its sub-tasks, "1 of 4"', (tester) async {
        await open(tester, theme, 'budi', 'web-parent');
        expect(find.text('1 of 4'), findsOneWidget);
        expect(find.text('Wire the save button'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });
  }
}

/// The server can't be reached when an extension is decided.
class _Down extends FixtureTasksApi {
  _Down(super.json, {required super.today, super.viewer}) : super.fromJson();

  @override
  Future<Task> decideExtension(
    Task task,
    ExtensionRequest request, {
    required bool approve,
    String? reason,
  }) async => throw Exception('offline');
}
