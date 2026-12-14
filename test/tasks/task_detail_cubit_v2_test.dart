import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/tasks/fixture_tasks_api.dart';
import 'package:tasko/tasks/http_tasks_api.dart' show ApiException;
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/task_detail_cubit.dart';
import 'package:tasko/tasks/task_rules.dart';

import '../fixture.dart';

/// v2-B23: the task detail's flow on the fixture's F5 cases (v2-A16, A17).
void main() {
  final today = DateTime(2026, 10, 7);

  /// [viewer]'s detail of the case [slug], loaded.
  Future<(TaskDetailCubit, FixtureTasksApi)> open(
    String viewer,
    String slug,
  ) async {
    final a = fixtureApi(today: today, viewer: viewer);
    final c = TaskDetailCubit(a, a.taskOf(slug));
    await c.load();
    return (c, a);
  }

  Matcher refused(int status) =>
      throwsA(isA<ApiException>().having((e) => e.status, 'status', status));

  group('the status button for each viewer', () {
    test('start, finish, submit proof, wait, review, nothing', () async {
      expect(
        (await open('mira', 'web-waiting')).$1.state.action,
        DetailAction.startWorking,
      );
      expect(
        (await open('mira', 'web-in-progress')).$1.state.action,
        DetailAction.markDone,
      );
      expect(
        (await open('budi', 'web-needs-proof')).$1.state.action,
        DetailAction.submitProof,
      );
      expect(
        (await open('budi', 'web-resubmitted')).$1.state.action,
        DetailAction.waitingForReview,
      );
      expect(
        (await open('ana', 'web-resubmitted')).$1.state.action,
        DetailAction.review,
      );
      expect(
        (await open('mira', 'web-resubmitted')).$1.state.action,
        DetailAction.review,
      );
      expect(
        (await open('dimas', 'web-resubmitted')).$1.state.action,
        DetailAction.none,
      );
    });

    // v2-B24: an Image or File task's proof is uploaded, not a link.
    test('an Image task uploads a photo, a File task any file', () async {
      final (img, _) = await open('budi', 'web-needs-proof');
      expect(img.state.needsUpload, isTrue);
      await img.submitProofFile(
        const FileUpload(name: 'shot.png', bytes: [1, 2, 3]),
      );
      expect(img.state.task.status, TaskStatus.review);
      final p = img.state.detail!.proofs.first;
      expect(
        (p.kind, p.fileName, p.size, p.review),
        (ProofKind.image, 'shot.png', 3, ProofReview.waiting),
      );

      final (file, _) = await open('ana', 'web-self-review');
      await file.submitProofFile(
        const FileUpload(name: 'report.csv', bytes: [4, 5]),
      );
      expect(file.state.task.status, TaskStatus.review);
      expect(file.state.detail!.proofs.first.kind, ProofKind.file);
      expect(
        (await open('budi', 'web-resubmitted')).$1.state.needsUpload,
        isFalse,
      );
    });

    test('one over 10 MB is refused before sending', () async {
      final a = _Uploads(fixtureJson(), today: today, viewer: 'budi');
      final c = TaskDetailCubit(a, a.taskOf('web-needs-proof'));
      await c.load();
      final big = FileUpload(
        name: 'big.png',
        bytes: List.filled(fileMaxBytes + 1, 0),
      );
      await expectLater(c.submitProofFile(big), throwsA(isA<ProofTooLarge>()));
      expect(a.sent, 0);
      expect(c.state.task.status, TaskStatus.inProgress);
    });

    test('a failed upload keeps the task as it was', () async {
      final a = _Uploads(
        fixtureJson(),
        today: today,
        viewer: 'budi',
        fail: true,
      );
      final c = TaskDetailCubit(a, a.taskOf('web-needs-proof'));
      await c.load();
      final before = c.state.detail!.proofs.length;
      await expectLater(
        c.submitProofFile(const FileUpload(name: 'x.png', bytes: [1])),
        refused(415),
      );
      expect(a.sent, 1);
      expect(c.state.task.status, TaskStatus.inProgress);
      expect(c.state.detail!.proofs, hasLength(before));
    });
  });

  group('reviews (0040)', () {
    test('the detail names who reviews', () async {
      final (c, _) = await open('budi', 'web-resubmitted');
      expect(c.state.detail!.reviewers.map((u) => u.name), ['Ana', 'Mira']);
      final (d, _) = await open('budi', 'tech-division-review');
      expect(d.state.detail!.reviewers.map((u) => u.name), ['Ana', 'Citra']);
    });

    test(
      'the seeded submissions: under review, then declined with a note',
      () async {
        final (c, _) = await open('budi', 'web-resubmitted');
        final proofs = c.state.detail!.proofs;
        expect(proofs.map((p) => p.review), [
          ProofReview.waiting,
          ProofReview.rejected,
        ]);
        expect(proofs[1].note, contains('private'));
        expect(proofs[1].reviewer?.name, 'Ana');
      },
    );

    test(
      'declined with a note, sent again, approved by another reviewer',
      () async {
        final (ana, a) = await open('ana', 'web-resubmitted');
        await ana.reject('Add the release date');
        a.viewAs('budi');
        final budi = TaskDetailCubit(a, a.taskOf('web-resubmitted'));
        await budi.load();
        expect(budi.state.task.status, TaskStatus.inProgress);
        expect(budi.state.detail!.proofs.first.note, 'Add the release date');
        await budi.submitProof('https://example.com/changelog-v3');
        a.viewAs('mira');
        final mira = TaskDetailCubit(a, a.taskOf('web-resubmitted'));
        await mira.load();
        await mira.approve();
        await mira.load();
        expect(mira.state.task.status, TaskStatus.done);
        expect(mira.state.detail!.proofs.map((p) => p.review), [
          ProofReview.approved,
          ProofReview.rejected,
          ProofReview.rejected,
        ]);
      },
    );

    test('a non-reviewer cannot decide', () async {
      final (_, a) = await open('budi', 'web-resubmitted');
      expect(
        () => a.review(a.taskOf('web-resubmitted'), approve: true),
        refused(403),
      );
    });
  });

  group('sub-tasks (0028)', () {
    test('the parent is gated while one is open', () async {
      final (c, _) = await open('budi', 'web-parent');
      expect(c.state.detail!.subtasks, hasLength(4));
      expect(c.state.gated, isTrue);
      expect(c.markDone, refused(409));
    });

    test(
      'add with an assignee, rename, delete, tick one that needs no proof',
      () async {
        final (c, _) = await open('budi', 'web-parent');
        expect(c.state.canChangeSubtasks, isTrue);
        final rangga = c.state.members.firstWhere(
          (m) => m.user.name.startsWith('Rangga'),
        );
        await c.addSubtask('  Test on a tablet ', assignee: rangga);
        final added = c.state.detail!.subtasks.firstWhere(
          (s) => s.name == 'Test on a tablet',
        );
        expect(added.assigneeId, rangga.user.id);

        await c.editSubtask(added, 'Test on a small tablet');
        expect(
          c.state.detail!.subtasks.map((s) => s.name),
          contains('Test on a small tablet'),
        );
        await c.deleteSubtask(
          c.state.detail!.subtasks.firstWhere(
            (s) => s.name == 'Test on a small tablet',
          ),
        );
        expect(c.state.detail!.subtasks, hasLength(4));

        final waiting = c.state.detail!.subtasks.firstWhere(
          (s) => s.name == 'List the settings',
        );
        await c.tickSubtask(waiting);
        expect(
          c.state.detail!.subtasks.firstWhere((s) => s.id == waiting.id).status,
          isNot(TaskStatus.waiting),
        );
      },
    );

    test('a viewer changes nothing', () async {
      final (c, a) = await open('dimas', 'web-parent');
      expect(c.state.canChangeSubtasks, isFalse);
      expect(() => a.createSubtask(a.taskOf('web-parent'), 'x'), refused(403));
    });
  });

  group('edit mode (0018)', () {
    test(
      'a reviewer changes the due date and the proof rule in one save',
      () async {
        final (c, a) = await open('mira', 'web-in-progress');
        expect(
          c.state.canEditDue &&
              c.state.canEditProofRule &&
              c.state.canEditAssignee,
          isTrue,
        );
        final due = today.add(const Duration(days: 9));
        c
          ..startEdit()
          ..setDueDate(due)
          ..setProofRule(ProofKind.file);
        await c.save();
        expect(a.taskOf('web-in-progress').dueDate, due);
        expect(a.taskOf('web-in-progress').proofRule, ProofKind.file);
      },
    );

    test(
      'the assignee edits the title, not the due date or the rule',
      () async {
        final (c, a) = await open('budi', 'web-extension');
        expect(c.state.canEdit, isTrue);
        expect(
          c.state.canEditDue ||
              c.state.canEditProofRule ||
              c.state.canEditAssignee,
          isFalse,
        );
        c
          ..startEdit()
          ..editName('Translate the pricing page (ID)');
        await c.save();
        expect(
          a.taskOf('web-extension').name,
          'Translate the pricing page (ID)',
        );
        final t = a.taskOf('web-extension');
        expect(() => a.updateTask(t.copyWith(dueDate: today)), refused(403));
        expect(
          () => a.updateTask(t.copyWith(proofRule: () => ProofKind.link)),
          refused(403),
        );
      },
    );

    test('the rule stays while the task is in review', () async {
      final (c, a) = await open('mira', 'web-resubmitted');
      expect(c.state.canEditProofRule, isFalse);
      final t = a.taskOf('web-resubmitted');
      expect(
        () => a.updateTask(t.copyWith(proofRule: () => null)),
        refused(409),
      );
    });
  });

  group('comments, extension, archive', () {
    test("the task's thread, oldest first, and a new comment", () async {
      final (c, _) = await open('budi', 'web-resubmitted');
      expect(c.state.detail!.comments.map((m) => m.author.name), [
        'Ana',
        'Budi',
        'Mira',
      ]);
      await c.addComment('  Thanks all ');
      expect(c.state.detail!.comments.last.body, 'Thanks all');
    });

    test(
      'a pending request shows; a second is refused; a new one lands',
      () async {
        final (c, a) = await open('budi', 'web-extension');
        expect(c.state.detail!.pendingExtension, isNotNull);
        expect(
          () => c.requestExtension(today.add(const Duration(days: 9)), 'More'),
          refused(409),
        );
        final (n, _) = await open('budi', 'web-needs-proof');
        expect(n.state.detail!.canRequestExtension, isTrue);
        await n.requestExtension(
          today.add(const Duration(days: 9)),
          'Waiting on design',
        );
        expect(
          n.state.detail!.pendingExtension,
          today.add(const Duration(days: 9)),
        );
        expect(
          () => a.requestExtension(
            a.taskOf('web-in-progress'),
            today.add(const Duration(days: 9)),
            'x',
          ),
          refused(403),
        );
      },
    );

    test(
      'the creator archives it, with its sub-tasks; nobody else can',
      () async {
        final (budi, a) = await open('budi', 'web-resubmitted');
        expect(budi.state.detail!.canArchive, isFalse);
        expect(budi.archive, refused(403));
        a.viewAs('mira');
        final mira = TaskDetailCubit(a, a.taskOf('web-parent'));
        await mira.load();
        expect(mira.state.detail!.canArchive, isTrue);
        await mira.archive();
        expect(() => a.task(a.idOf('tasks', 'web-parent')), refused(404));
        expect(() => a.task(a.idOf('tasks', 'web-sub-done')), refused(404));
      },
    );
  });

  test('a cancelled project is read-only (0029)', () async {
    final (c, a) = await open('mira', 'cms-frozen');
    expect(c.state.detail!.readOnly, isTrue);
    expect(c.state.action, DetailAction.none);
    expect(c.state.canEdit || c.state.canChangeSubtasks, isFalse);
    expect(() => c.addComment('hello'), refused(409));
    expect(
      () => a.setStatus(a.taskOf('cms-frozen'), TaskStatus.done),
      refused(409),
    );
  });
}

/// Counts uploads; with [fail], the server refuses them.
class _Uploads extends FixtureTasksApi {
  _Uploads(super.json, {required super.today, super.viewer, this.fail = false})
    : super.fromJson();

  final bool fail;
  int sent = 0;

  @override
  Future<Task> uploadProof(Task task, FileUpload file) async {
    sent++;
    if (fail) {
      throw const ApiException(415, "This task's proof must be a JPG or PNG");
    }
    return super.uploadProof(task, file);
  }
}
