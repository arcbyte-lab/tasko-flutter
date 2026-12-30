import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/screens/task_detail_page.dart';
import 'package:tasko/tasks/screens/task_edit_parts.dart';
import 'package:tasko/tasks/task_detail_cubit.dart';
import 'package:tasko/tasks/task_rules.dart';

/// B44: each state of Task Detail v2 renders from fixture data.
void main() {
  final today = DateTime(2026, 10, 7, 10);
  const me = User(id: 1, name: 'Mira');
  const ana = User(id: 2, name: 'Ana');
  const web = TaskTab(TabKind.project, 2, 'tasko-web');

  Task task(
    TaskStatus s, {
    ProofKind? proof,
    int? parentId,
    int assignee = 1,
  }) => Task(
    id: 42,
    name: 'Fix login redirect',
    code: 'TW-0042',
    status: s,
    priority: Priority.urgent,
    dueDate: DateTime(2026, 10, 3, 17),
    assigneeId: assignee,
    proofRule: proof,
    parentId: parentId,
  );

  Task sub(int id, String name, TaskStatus s, {ProofKind? proof}) => Task(
    id: id,
    name: name,
    status: s,
    assigneeId: id.isEven ? 2 : 1,
    parentId: 42,
    proofRule: proof,
  );

  final subtasks = [
    sub(51, 'Reproduce on Safari', TaskStatus.done),
    sub(52, 'Store return URL', TaskStatus.waiting),
    sub(53, 'Add redirect test', TaskStatus.waiting, proof: ProofKind.image),
  ];

  TaskDetailState loaded(
    Task t, {
    List<Task> subs = const [],
    bool canReview = false,
    bool readOnly = false,
    List<User> reviewers = const [],
  }) => TaskDetailState(
    task: t,
    me: me,
    members: const [Member(me, 'member'), Member(ana, 'owner')],
    detail: TaskDetail(
      tab: web,
      subtasks: subs,
      assignee: me,
      canReview: canReview,
      readOnly: readOnly,
      reviewers: reviewers,
    ),
  );

  final ticked = <Task>[];
  final added = <(String, Member?)>[];
  final edited = <(Task, String, Member?)>[];
  final deleted = <Task>[];
  var retried = 0;
  late ThemeData theme;

  Future<void> show(WidgetTester tester, TaskDetailState state) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    ticked.clear();
    added.clear();
    edited.clear();
    deleted.clear();
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: TaskDetailPage(
          state: state,
          today: today,
          from: 'MY WORKBENCH',
          onBack: () {},
          onRetry: () => retried++,
          onProofs: () {},
          onExtension: () {},
          onApproveExtension: () {},
          onRejectExtension: () {},
          onDiscussion: () {},
          onEdit: () {},
          onArchive: () {},
          onTickSubtask: ticked.add,
          onAddSubtask: (name, who) => added.add((name, who)),
          onEditSubtask: (sub, name, who) => edited.add((sub, name, who)),
          onDeleteSubtask: deleted.add,
          onOpenSubtask: (_) {},
          onStartWorking: () {},
          onMarkDone: () {},
          onSubmitProof: () {},
          onApprove: () {},
          onReject: () {},
          edit: EditCallbacks(
            onName: (_) {},
            onNote: (_) {},
            onPriority: (_) {},
            onDueDate: (_) {},
            onAssignee: (_) {},
            onProofRule: (_) {},
            onCancel: () {},
            onSave: () {},
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Finder button(String label) => find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
  );

  bool enabled(WidgetTester tester, String label) =>
      tester.widget<ButtonStyleButton>(button(label)).onPressed != null;

  for (final (mode, t) in [('dark', darkTheme), ('light', lightTheme)]) {
    group(mode, () {
      setUp(() => theme = t);

      testWidgets('loading shows the skeleton and no status card', (
        tester,
      ) async {
        await show(tester, TaskDetailState(task: task(TaskStatus.waiting)));
        expect(find.byKey(const Key('task-detail-skeleton')), findsOneWidget);
        expect(find.byKey(const Key('status-card')), findsNothing);
      });

      testWidgets('a failed load offers Retry', (tester) async {
        retried = 0;
        await show(
          tester,
          TaskDetailState(task: task(TaskStatus.waiting), failed: true),
        );
        await tester.tap(find.text('Retry'));
        expect(retried, 1);
      });

      testWidgets('the header: back pill, title, code, place, late due date', (
        tester,
      ) async {
        await show(tester, loaded(task(TaskStatus.waiting)));
        expect(find.text('MY WORKBENCH'), findsOneWidget);
        expect(find.text('Fix login redirect'), findsOneWidget);
        expect(find.text('TW-0042'), findsOneWidget);
        expect(find.text('tasko-web'), findsOneWidget);
        expect(find.text('Urgent'), findsOneWidget);
        expect(find.text('Due Oct 3, 17:00 · 4d late'), findsOneWidget);
        expect(find.text('Me'), findsOneWidget);
      });

      testWidgets('each status puts the stepper there with its button', (
        tester,
      ) async {
        for (final (status, proof, label) in [
          (TaskStatus.waiting, null, 'Start Working'),
          (TaskStatus.inProgress, null, 'Mark done'),
          (TaskStatus.inProgress, ProofKind.image, 'Submit proof'),
          (TaskStatus.review, ProofKind.image, 'Waiting for review'),
        ]) {
          await show(tester, loaded(task(status, proof: proof)));
          expect(
            find.byKey(ValueKey('stepper-${status.name}')),
            findsOneWidget,
          );
          expect(button(label), findsOneWidget, reason: label);
        }
        await show(tester, loaded(task(TaskStatus.done)));
        expect(find.byKey(const ValueKey('stepper-done')), findsOneWidget);
        expect(find.text('Start Working'), findsNothing);
        expect(find.text('Mark done'), findsNothing);
      });

      testWidgets('a reviewer gets Approve and Reject', (tester) async {
        await show(
          tester,
          loaded(
            task(TaskStatus.review, proof: ProofKind.image),
            canReview: true,
          ),
        );
        expect(button('Approve'), findsOneWidget);
        expect(button('Reject'), findsOneWidget);
      });

      testWidgets('someone else’s task shows the stepper and no button', (
        tester,
      ) async {
        await show(tester, loaded(task(TaskStatus.waiting, assignee: 2)));
        expect(find.byKey(const Key('status-card')), findsOneWidget);
        expect(find.text('Start Working'), findsNothing);
      });

      testWidgets('sub-tasks: "1 of 3", names, boxes only without proof', (
        tester,
      ) async {
        await show(tester, loaded(task(TaskStatus.waiting), subs: subtasks));
        expect(find.text('SUB TASKS'), findsOneWidget);
        expect(find.text('1 of 3'), findsOneWidget);
        expect(find.text('Ana'), findsOneWidget);

        Checkbox box(int id) => tester.widget<Checkbox>(
          find.descendant(
            of: find.byKey(ValueKey('subtask-$id')),
            matching: find.byType(Checkbox),
          ),
        );
        expect(box(51).value, isTrue);
        expect(box(52).onChanged, isNotNull);
        expect(box(53).onChanged, isNull); // needs a proof: its own detail

        await tester.tap(
          find.descendant(
            of: find.byKey(const ValueKey('subtask-52')),
            matching: find.byType(Checkbox),
          ),
        );
        expect(ticked.single.id, 52);
      });

      testWidgets('an open sub-task holds Mark done and Submit proof', (
        tester,
      ) async {
        await show(tester, loaded(task(TaskStatus.inProgress), subs: subtasks));
        expect(enabled(tester, 'Mark done'), isFalse);
        expect(find.text('1 of 3 sub-tasks done'), findsOneWidget);

        await show(
          tester,
          loaded(
            task(TaskStatus.inProgress, proof: ProofKind.image),
            subs: subtasks,
          ),
        );
        expect(enabled(tester, 'Submit proof'), isFalse);

        final allDone = [
          for (final s in subtasks) s.copyWith(status: TaskStatus.done),
        ];
        await show(tester, loaded(task(TaskStatus.inProgress), subs: allDone));
        expect(enabled(tester, 'Mark done'), isTrue);
        expect(find.text('3 of 3 sub-tasks done'), findsNothing);
      });

      testWidgets('a sub-task’s own detail has no sub-tasks section', (
        tester,
      ) async {
        await show(tester, loaded(task(TaskStatus.waiting, parentId: 7)));
        expect(find.text('SUB TASKS'), findsNothing);
        expect(find.text('+ Add sub-task'), findsNothing);
        expect(button('Start Working'), findsOneWidget);
      });

      testWidgets('a cancelled project’s task is read-only', (tester) async {
        await show(
          tester,
          loaded(task(TaskStatus.waiting), subs: subtasks, readOnly: true),
        );
        expect(find.text('Start Working'), findsNothing);
        expect(find.text('+ Add sub-task'), findsNothing);
        expect(find.byTooltip('Edit'), findsNothing);
        expect(find.byTooltip('More'), findsNothing);
        expect(find.byTooltip('Discussion'), findsOneWidget);
        for (final c in tester.widgetList<Checkbox>(find.byType(Checkbox))) {
          expect(c.onChanged, isNull);
        }
      });

      testWidgets('the reviewer chip lists who reviews; a tap shows them all', (
        tester,
      ) async {
        const citra = User(id: 4, name: 'Citra');
        await show(
          tester,
          loaded(
            task(TaskStatus.inProgress, proof: ProofKind.link),
            reviewers: [ana, me],
          ),
        );
        expect(find.text('Reviews: Ana, Me'), findsOneWidget);
        await show(
          tester,
          loaded(
            task(TaskStatus.inProgress, proof: ProofKind.link),
            reviewers: [ana, citra, me],
          ),
        );
        expect(find.text('Reviews: Ana +2'), findsOneWidget);
        await tester.tap(find.byKey(const Key('reviewers-chip')));
        await tester.pumpAndSettle();
        expect(find.text('REVIEWERS · 3'), findsOneWidget);
        expect(find.text('Citra'), findsOneWidget);
        expect(find.text('Owner'), findsOneWidget); // Ana's role in the project

        // No proof, no review (0004): no chip.
        await show(
          tester,
          loaded(task(TaskStatus.inProgress), reviewers: [ana]),
        );
        expect(find.byKey(const Key('reviewers-chip')), findsNothing);
      });

      testWidgets('a long title and note wrap without overflow', (
        tester,
      ) async {
        final long = task(TaskStatus.waiting).copyWith(
          name:
              'Reconcile the onboarding analytics events with the marketing '
              "team's naming scheme before the quarterly review",
          description: () => 'This note is long on purpose. ' * 12,
        );
        await show(tester, loaded(long, subs: subtasks));
        expect(tester.takeException(), isNull);
      });

      testWidgets('add a sub-task: its name, the parent’s assignee, confirm', (
        tester,
      ) async {
        await show(tester, loaded(task(TaskStatus.waiting), subs: subtasks));
        await tester.tap(find.text('+ Add sub-task'));
        await tester.pump();
        final input = find.byKey(const Key('subtask-input'));
        expect(input, findsOneWidget);
        expect(
          find.descendant(of: input, matching: find.text('Me')),
          findsOneWidget,
        );
        await tester.enterText(
          find.descendant(of: input, matching: find.byType(TextField)),
          'Test on Firefox',
        );
        await tester.tap(find.byTooltip('Save sub-task'));
        await tester.pump();
        expect(added.single.$1, 'Test on Firefox');
        expect(added.single.$2?.user, me);
      });

      testWidgets('swipe a sub-task left: edit in place, or delete', (
        tester,
      ) async {
        await show(tester, loaded(task(TaskStatus.waiting), subs: subtasks));
        await tester.fling(
          find.byKey(const ValueKey('subtask-52')),
          const Offset(-200, 0),
          800,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Delete sub-task'));
        expect(deleted.single.id, 52);

        await tester.fling(
          find.byKey(const ValueKey('subtask-53')),
          const Offset(-200, 0),
          800,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Edit sub-task'));
        await tester.pump();
        final input = find.byKey(const ValueKey('subtask-edit-53'));
        expect(
          find.descendant(of: input, matching: find.text('Add redirect test')),
          findsOneWidget,
        );
        await tester.enterText(
          find.descendant(of: input, matching: find.byType(TextField)),
          'Add a redirect test',
        );
        await tester.tap(find.byTooltip('Save sub-task'));
        await tester.pump();
        expect(edited.single.$1.id, 53);
        expect(edited.single.$2, 'Add a redirect test');
      });

      testWidgets('someone who can’t edit gets no edit, add or swipe', (
        tester,
      ) async {
        await show(
          tester,
          loaded(task(TaskStatus.waiting, assignee: 2), subs: subtasks),
        );
        expect(find.byTooltip('Edit'), findsNothing);
        expect(find.text('+ Add sub-task'), findsNothing);
        await tester.fling(
          find.byKey(const ValueKey('subtask-52')),
          const Offset(-200, 0),
          800,
        );
        await tester.pumpAndSettle();
        expect(find.byTooltip('Delete sub-task'), findsNothing);
      });
    });
  }

  test('reviewersLabel', () {
    const citra = User(id: 4, name: 'Citra');
    expect(reviewersLabel(const [ana], null), 'Ana');
    expect(reviewersLabel(const [ana, me], me.id), 'Ana, Me');
    expect(reviewersLabel(const [ana, citra, me], null), 'Ana +2');
  });

  test('stepsFor: personal tasks skip review', () {
    expect(
      stepsFor(
        const Task(id: 1, name: 'x', status: TaskStatus.todo, personal: true),
      ),
      [TaskStatus.todo, TaskStatus.inProgress, TaskStatus.done],
    );
    expect(stepsFor(task(TaskStatus.waiting)).length, 4);
  });

  test('dueNote, isGated, canTickSubtask', () {
    expect(dueNote(task(TaskStatus.waiting), today), '4d late');
    expect(dueNote(task(TaskStatus.done), today), isNull);
    final tomorrow = task(
      TaskStatus.waiting,
    ).copyWith(dueDate: DateTime(2026, 10, 8, 9));
    expect(dueNote(tomorrow, today), 'tomorrow');
    expect(isGated(subtasks), isTrue);
    expect(isGated(const []), isFalse);
    expect(canTickSubtask(subtasks[1]), isTrue);
    expect(canTickSubtask(subtasks[2]), isFalse);
  });
}
