import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/tasks/create_task_cubit.dart';
import 'package:tasko/tasks/fixture_tasks_api.dart';
import 'package:tasko/tasks/http_tasks_api.dart' show ApiException;
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/recurring_cubits.dart';
import 'package:tasko/tasks/recurring_rules.dart';

import '../fixture.dart';

// v2-B32: recurring tasks on the fixture (F8, 0024). Today is Wed, Oct 7,
// 10:00. Ana leads tech; Mira is a plain member of tech, not in ops.

final now = DateTime(2026, 10, 7, 10);
const weekdays = Repeat(weekdays: [1, 2, 3, 4, 5]);

Future<TaskTab> tech(dynamic api) async =>
    (await api.myTabs() as List<TaskTab>).firstWhere((t) => t.name == 'tech');

/// A server that turns every schedule down with [error].
class _Refusing extends FixtureTasksApi {
  _Refusing(this.error)
    : super.fromJson(fixtureJson(), today: now, viewer: 'ana');

  final Object error;

  @override
  Future<RecurringTask> createRecurring(
    TaskTab division, {
    required String name,
    String? note,
    required Priority priority,
    ProofKind? proofRule,
    int? assigneeId,
    required Repeat rule,
    required String dueTime,
    DateTime? startsOn,
  }) async => throw error;

  @override
  Future<RecurringTask> updateRecurring(RecurringTask schedule) async =>
      throw error;
}

void main() {
  group('dates, as the server steps them', () {
    test('firstSlot: today at the time, or the next listed day', () {
      expect(
        firstSlot(
          const Repeat(unit: RepeatUnit.day),
          '09:00',
          DateTime(2026, 10, 7, 8),
        ),
        DateTime(2026, 10, 7, 9),
      );
      expect(
        firstSlot(const Repeat(weekdays: [1, 4]), '09:00', now),
        DateTime(2026, 10, 8, 9),
      );
    });

    test(
      'nextSlot: weekdays, every 2 weeks kept in step, month ends, new time',
      () {
        expect(
          nextSlot(weekdays, '09:00', DateTime(2026, 10, 9, 9), now),
          DateTime(2026, 10, 12, 9),
        );
        const fortnight = Repeat(every: 2, weekdays: [5]);
        expect(
          nextSlot(fortnight, '17:00', DateTime(2026, 9, 18, 17), now),
          DateTime(2026, 10, 16, 17),
          reason: 'Oct 2 has passed: Oct 16, not Oct 9',
        );
        expect(
          nextSlot(
            const Repeat(unit: RepeatUnit.month),
            '09:00',
            DateTime(2027, 1, 31, 9),
            DateTime(2027, 1, 31, 9),
          ),
          DateTime(2027, 2, 28, 9),
        );
        expect(
          nextSlot(
            const Repeat(unit: RepeatUnit.day),
            '14:30',
            DateTime(2026, 10, 7, 9),
            now,
          ),
          DateTime(2026, 10, 8, 14, 30),
        );
      },
    );

    test('pastEnd: after N tasks, or after the end day', () {
      expect(pastEnd(const Repeat(count: 3), now, 3), isTrue);
      expect(pastEnd(const Repeat(count: 3), now, 2), isFalse);
      expect(
        pastEnd(
          Repeat(until: DateTime(2026, 10, 7)),
          DateTime(2026, 10, 7, 23),
          0,
        ),
        isFalse,
      );
      expect(
        pastEnd(Repeat(until: DateTime(2026, 10, 7)), DateTime(2026, 10, 8), 0),
        isTrue,
      );
    });
  });

  group('words, as the frames write them', () {
    RecurringTask s(
      Repeat rule, {
      RecurringStatus status = RecurringStatus.active,
      DateTime? next,
      int runs = 5,
    }) => RecurringTask(
      id: 1,
      divisionId: 1,
      creatorId: 1,
      name: 'Standup notes',
      rule: rule,
      assigneeName: 'Dimas',
      status: status,
      nextRunAt: next,
      runCount: runs,
    );

    test('the rule and the row', () {
      expect(everyLabel(weekdays), 'Every weekday');
      expect(
        everyLabel(const Repeat(every: 2, weekdays: [5])),
        'Every 2 weeks on Fri',
      );
      expect(
        everyLabel(const Repeat(weekdays: [1, 4])),
        'Every week on Mon and Thu',
      );
      expect(
        everyLabel(const Repeat(unit: RepeatUnit.month, every: 3)),
        'Every 3 months',
      );
      expect(
        ruleSentence(weekdays, '09:00'),
        'Creates a new task every weekday at 09:00.',
      );
      expect(
        scheduleLine(s(weekdays, next: DateTime(2026, 10, 8, 9)), now),
        'Dimas · Every weekday · next Thu, Oct 8',
      );
      final line = [
        for (final x in [
          s(
            const Repeat(weekdays: [1], count: 6),
            next: DateTime(2026, 10, 12, 9),
            runs: 3,
          ),
          s(
            Repeat(unit: RepeatUnit.month, until: DateTime(2027, 3, 1)),
            next: DateTime(2026, 10, 31, 9),
          ),
          s(
            weekdays,
            status: RecurringStatus.notStarted,
            next: DateTime(2027, 1, 5, 9),
            runs: 0,
          ),
          s(
            const Repeat(every: 2, weekdays: [5]),
            status: RecurringStatus.paused,
          ),
          s(
            Repeat(weekdays: const [3], until: DateTime(2026, 9, 30)),
            status: RecurringStatus.ended,
          ),
        ])
          scheduleLine(x, now),
      ];
      expect(line, [
        'Dimas · Every week on Mon · next Mon, Oct 12 · 3 left',
        'Dimas · Every month · next Sat, Oct 31 · until Mar 1, 2027',
        'Dimas · Every weekday · starts Tue, Jan 5, 2027',
        'Dimas · Every 2 weeks on Fri · paused',
        'Dimas · Every week on Wed · ended Sep 30',
      ]);
      expect(endsLabel(const Repeat(), now), 'never ends');
      expect(
        ruleSummary(const Repeat(weekdays: [1]), '09:00', now),
        'Every week on Mon · 09:00 · never ends',
      );
      expect(scheduleCount(s(weekdays)), '5 tasks');
      expect(
        scheduleCount(s(weekdays, status: RecurringStatus.notStarted, runs: 0)),
        'Not started',
      );
    });
  });

  group('the fixture answers v2-A24', () {
    test(
      'every member reads tech’s schedules, active by next run, then paused, then ended',
      () async {
        final api = fixtureApi(today: now);
        final list = await api.recurringFor(await tech(api));
        expect(list.canManage, isFalse, reason: 'Mira is a member');
        expect(list.schedules.map((s) => s.name), [
          'Standup notes',
          'Server backup check',
          'Monthly invoice export',
          'Sprint report',
          'Quarterly access review',
          'Clean the shared drive',
          'Old deploy checklist',
        ]);
        expect(
          list.schedules.map((s) => s.status).toSet(),
          RecurringStatus.values.toSet(),
        );
        expect(
          scheduleCounts(list.schedules),
          '5 RUNNING · 1 PAUSED · 1 ENDED',
        );
        final backup = list.schedules[1];
        expect((backup.left, backup.nextRunAt), (3, DateTime(2026, 10, 7, 9)));
        expect(
          (await fixtureApi(
            today: now,
            viewer: 'ana',
          ).recurringFor(await tech(api))).canManage,
          isTrue,
        );
        await expectLater(
          api.recurringFor(const TaskTab(TabKind.division, 2, 'ops')),
          throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)),
        );
      },
    );

    test(
      'a schedule’s tasks, newest first; an occurrence’s detail names it',
      () async {
        final api = fixtureApi(today: now);
        final standup = api.idOf('recurring', 'rec-standup');
        final d = await api.recurringTask(standup);
        expect(d.occurrences.map((t) => t.dueDate!.day), [7, 4, 3, 2, 1]);
        expect(d.occurrences.first.dueDate, DateTime(2026, 10, 7, 9));
        final detail = await api.detail(d.occurrences.first);
        expect(detail.recurring?.name, 'Standup notes');
        expect(detail.reviewers.map((u) => u.name), contains('Ana'));
        expect((await api.detail(api.taskOf('web-today'))).recurring, isNull);
      },
    );

    test(
      'a lead creates one: its first task is in tech at once; a member is refused',
      () async {
        final api = fixtureApi(today: now, viewer: 'ana');
        final division = await tech(api);
        final s = await api.createRecurring(
          division,
          name: 'Rack check',
          priority: Priority.high,
          assigneeId: api.idOf('users', 'budi'),
          rule: const Repeat(unit: RepeatUnit.day),
          dueTime: '09:00',
        );
        expect(
          (s.status, s.runCount, s.nextRunAt),
          (RecurringStatus.active, 1, DateTime(2026, 10, 8, 9)),
        );
        final first = (await api.tasksFor(
          division,
        )).singleWhere((t) => t.recurringTaskId == s.id);
        expect(
          (first.name, first.dueDate),
          ('Rack check', DateTime(2026, 10, 8, 9)),
        );

        final later = await api.createRecurring(
          division,
          name: 'Audit',
          priority: Priority.medium,
          rule: const Repeat(unit: RepeatUnit.month),
          dueTime: '10:00',
          startsOn: DateTime(2026, 10, 20),
        );
        expect(
          (later.status, later.nextRunAt),
          (RecurringStatus.notStarted, DateTime(2026, 10, 20, 10)),
        );
        expect((await api.recurringTask(later.id)).occurrences, isEmpty);

        final mira = fixtureApi(today: now);
        await expectLater(
          mira.createRecurring(
            division,
            name: 'x',
            priority: Priority.low,
            rule: weekdays,
            dueTime: '09:00',
          ),
          throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)),
        );
      },
    );

    test('change from the next task; pause, start, stop and delete', () async {
      final api = fixtureApi(today: now, viewer: 'ana');
      final id = api.idOf('recurring', 'rec-standup');
      final before = (await api.recurringTask(id)).schedule;
      await api.updateRecurring(
        RecurringTask(
          id: id,
          divisionId: before.divisionId,
          creatorId: before.creatorId,
          name: 'Daily standup',
          rule: weekdays,
          dueTime: '10:00',
        ),
      );
      final changed = await api.recurringTask(id);
      expect(
        (
          changed.schedule.name,
          changed.schedule.dueTime,
          changed.schedule.runCount,
        ),
        ('Daily standup', '10:00', 5),
      );
      expect(
        changed.occurrences.first.name,
        'Standup notes',
        reason: 'tasks made keep their details',
      );

      expect((await api.pauseRecurring(id)).status, RecurringStatus.paused);
      final started = await api.startRecurring(id);
      expect(
        (started.status, started.runCount, started.nextRunAt),
        (RecurringStatus.active, 6, DateTime(2026, 10, 7, 10)),
        reason: 'the next 10:00 at or after now',
      );
      expect((await api.stopRecurring(id)).status, RecurringStatus.ended);
      await expectLater(api.stopRecurring(id), throwsA(isA<ApiException>()));

      final tasks = (await api.recurringTask(id)).occurrences;
      final waiting = tasks
          .where((t) => t.status == TaskStatus.waiting)
          .map((t) => t.id)
          .toList();
      await api.deleteRecurring(id);
      await expectLater(api.recurringTask(id), throwsA(isA<ApiException>()));
      final left = await api.tasksFor(await tech(api));
      expect(left.where((t) => waiting.contains(t.id)), isEmpty);
      expect(
        left.where(
          (t) => t.name == 'Standup notes' && t.status == TaskStatus.done,
        ),
        hasLength(3),
      );
      expect(
        left.where((t) => t.recurringTaskId == id),
        isEmpty,
        reason: 'kept and unlinked',
      );
    });

    test(
      'start keeps a task already ahead, with no second for its slot',
      () async {
        final api = fixtureApi(today: now, viewer: 'ana');
        final id = api.idOf('recurring', 'rec-sprint-report');
        await api.pauseRecurring(id);
        final started = await api.startRecurring(id);
        expect(
          (started.status, started.runCount, started.nextRunAt),
          (RecurringStatus.active, 2, DateTime(2026, 10, 10, 17)),
        );
        expect((await api.recurringTask(id)).occurrences, hasLength(2));
      },
    );

    test('the cron step: due schedules make their next task, once', () {
      final api = fixtureApi(today: now);
      expect(
        api.runDue(now),
        3,
        reason:
            'standup, backup check and the generator came due at 08:00 and 09:00',
      );
      expect(api.runDue(now), 0);
      expect(api.runDue(DateTime(2026, 10, 16)), greaterThan(0));
    });
  });

  group('cubits', () {
    test('the list: loads, counts, and retries a failure', () async {
      final api = fixtureApi(today: now);
      final cubit = RecurringListCubit(api, await tech(api));
      expect(cubit.state.loading, isTrue);
      await cubit.load();
      expect(cubit.state.counts, '5 RUNNING · 1 PAUSED · 1 ENDED');
      final outside = RecurringListCubit(
        api,
        const TaskTab(TabKind.division, 2, 'ops'),
      );
      await outside.load();
      expect(outside.state.failed, isTrue);
    });

    test(
      'the detail: a lead’s menu, the delete counts, and each action',
      () async {
        final api = fixtureApi(today: now, viewer: 'ana');
        final cubit = RecurringDetailCubit(
          api,
          api.idOf('recurring', 'rec-standup'),
        );
        await cubit.load();
        expect(
          (cubit.state.canPause, cubit.state.canStart, cubit.state.canStop),
          (true, false, true),
        );
        expect(
          cubit.state.deleteMessage,
          "Its 1 waiting task is deleted too. The 4 other tasks are kept. This can't be undone.",
        );
        await cubit.pause();
        expect(
          (cubit.state.schedule!.status, cubit.state.canStart),
          (RecurringStatus.paused, true),
        );
        await cubit.start();
        expect(cubit.state.detail!.occurrences, hasLength(6));
        await cubit.stop();
        expect(cubit.state.canStop, isFalse);
        await cubit.stop();
        expect(cubit.state.actionFailed, isTrue);
        await cubit.delete();
        expect(cubit.state.deleted, isTrue);

        final mira = fixtureApi(today: now);
        final read = RecurringDetailCubit(
          mira,
          mira.idOf('recurring', 'rec-standup'),
        );
        await read.load();
        expect(
          (read.state.canManage, read.state.canPause, read.state.canEdit),
          (false, false, false),
        );
      },
    );

    test('the form: creates, then edits from the next task', () async {
      final api = fixtureApi(today: now, viewer: 'ana');
      final division = await tech(api);
      final create = RecurringFormCubit(api, division, today: now);
      await create.load();
      expect(
        create.state.sentence,
        'Creates a new task every week on Wed at 09:00.',
      );
      expect(create.state.canSave, isFalse);
      create
        ..setName('Server backup check')
        ..setRule(const Repeat(weekdays: [1], count: 4))
        ..setAssignee(api.idOf('users', 'budi'));
      final made = (await create.save())!;
      expect((made.runCount, made.left, made.assigneeName), (1, 3, 'Budi'));

      final edit = RecurringFormCubit(api, division, editing: made)
        ..setDueTime('10:30');
      final saved = (await edit.save())!;
      expect(
        (saved.dueTime, saved.rule.count, saved.runCount),
        ('10:30', 4, 1),
      );

      final refused = RecurringFormCubit(fixtureApi(today: now), division)
        ..setName('x');
      expect(await refused.save(), isNull);
      expect(refused.state.failed, isTrue);
    });

    test("a refusal keeps the server's reason; no network has none", () async {
      const why = "tasko-app can't keep this rule: every 3 weeks";
      for (final (error, reason) in <(Object, String?)>[
        (const ApiException(422, why), why),
        (const ApiException(400, 'name is required'), 'name is required'),
        (const ApiException(500, 'Server Error'), null),
        (Exception('no network'), null),
      ]) {
        final api = _Refusing(error);
        final division = await tech(api);

        final create = CreateTaskCubit(api, division, repeat: weekdays);
        await create.load();
        create.setName('Standup notes');
        expect(await create.submitRecurring(), isNull);
        expect(
          (create.state.failed, create.state.refusal, create.state.name),
          (true, reason, 'Standup notes'),
          reason: '$error',
        );

        final list = (await api.recurringFor(division)).schedules;
        final edit = RecurringFormCubit(api, division, editing: list.first);
        expect(await edit.save(), isNull);
        expect((edit.state.failed, edit.state.refusal), (true, reason));
      }
    });

    test('the create sheet with a rule makes a schedule, not a task', () async {
      final api = fixtureApi(today: now, viewer: 'ana');
      final division = await tech(api);
      final cubit = CreateTaskCubit(api, division, repeat: weekdays);
      await cubit.load();
      cubit
        ..setName('Standup notes')
        ..setDueDate(DateTime(2026, 10, 8, 8, 30));
      final s = (await cubit.submitRecurring())!;
      expect(
        (s.dueTime, s.nextRunAt, s.runCount),
        ('08:30', DateTime(2026, 10, 8, 8, 30), 0),
      );
      expect(
        s.status,
        RecurringStatus.notStarted,
        reason: 'it starts tomorrow',
      );
    });
  });
}
