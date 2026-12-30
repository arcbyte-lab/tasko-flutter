import 'package:flutter_bloc/flutter_bloc.dart';

import 'models.dart';
import 'task_rules.dart';
import 'tasks_api.dart';

class TaskDetailState {
  const TaskDetailState({
    required this.task,
    this.detail,
    this.me,
    this.draft,
    this.draftAssignee,
    this.members = const [],
    this.failed = false,
    this.uploading = false,
  });

  final Task task;

  /// Edit mode: the task with the changes so far; null when not editing.
  /// Nothing reaches the server until [TaskDetailCubit.save].
  final Task? draft;

  /// The user [draft]'s assignee, for the name on the row.
  final User? draftAssignee;
  bool get editing => draft != null;

  /// Null until loaded.
  final TaskDetail? detail;
  final User? me;

  /// The tab's members, to name each sub-task's assignee.
  final List<Member> members;

  /// The last load failed: the page shows Retry.
  final bool failed;

  /// A proof is on its way, which takes seconds (v2-A37).
  final bool uploading;

  bool get loading => detail == null && !failed;

  /// Sub-task detail has no sub-tasks section (decision 0028).
  bool get isSubtask => task.parentId != null;

  /// Submit proof and Mark done wait for every sub-task (0028).
  bool get gated => isGated(detail?.subtasks ?? const []);

  User? userOf(int? id) =>
      members.map((m) => m.user).where((u) => u.id == id).firstOrNull;

  bool get _write => me != null && detail != null && !detail!.readOnly;

  /// The task's creator or one of its reviewers (0040): they change the due
  /// date, the assignee and the proof rule. The server lists the reviewers.
  bool get isLead =>
      _write &&
      !task.personal &&
      (task.creatorId == me!.id ||
          detail!.reviewers.any((u) => u.id == me!.id));

  /// A personal task's owner, or a team task's assignee or leads.
  bool get _works =>
      _write && (task.personal || isLead || task.assigneeId == me!.id);

  /// Edit mode. A task a schedule made changes through the schedule (owner,
  /// 2026-12-30).
  bool get canEdit => _works && (task.recurringTaskId == null || isSubtask);

  /// The assignee can't move the due date, only ask for more time (0018).
  bool get canEditDue => task.personal ? canEdit : isLead;
  bool get canEditAssignee => isLead;

  /// Not while it waits on a review: the rule it was sent under stands.
  bool get canEditProofRule => isLead && task.status != TaskStatus.review;

  /// Add, rename and delete sub-tasks: the parent's editors (0028).
  bool get canChangeSubtasks => !isSubtask && _works;

  /// An Image or File task's proof is picked from the phone and uploaded
  /// (v2-B24); a Link task's is a pasted link.
  bool get needsUpload =>
      task.proofRule == ProofKind.image || task.proofRule == ProofKind.file;

  DetailAction get action => me == null || detail == null || detail!.readOnly
      ? DetailAction.none
      : actionFor(task, viewerId: me!.id, canReview: detail!.canReview);

  TaskDetailState copyWith({
    Task? task,
    TaskDetail? detail,
    User? me,
    Task? Function()? draft,
    User? Function()? draftAssignee,
    List<Member>? members,
    bool? failed,
    bool? uploading,
  }) => TaskDetailState(
    task: task ?? this.task,
    detail: detail ?? this.detail,
    me: me ?? this.me,
    draft: draft != null ? draft() : this.draft,
    draftAssignee: draftAssignee != null ? draftAssignee() : this.draftAssignee,
    members: members ?? this.members,
    failed: failed ?? this.failed,
    uploading: uploading ?? this.uploading,
  );
}

/// One task's detail. Title, note, priority, due date and assignee change in
/// edit mode and save together (arcbyte decision 0018).
class TaskDetailCubit extends Cubit<TaskDetailState> {
  TaskDetailCubit(this._api, Task task) : super(TaskDetailState(task: task));

  final TasksApi _api;

  /// A save started as the sheet closes may land after the cubit is closed.
  @override
  void emit(TaskDetailState state) {
    if (!isClosed) super.emit(state);
  }

  /// Also the Retry after a failed load.
  Future<void> load() async {
    try {
      final me = await _api.me();
      final detail = await _api.detail(state.task);
      final members = detail.tab.kind == TabKind.private
          ? const <Member>[]
          : await _api.membersOf(detail.tab);
      emit(
        state.copyWith(me: me, detail: detail, members: members, failed: false),
      );
    } catch (_) {
      // A reload that fails keeps what is on screen.
      if (state.detail == null) emit(state.copyWith(failed: true));
    }
  }

  Future<void> retry() {
    emit(state.copyWith(failed: false));
    return load();
  }

  void startEdit() => emit(
    state.copyWith(
      draft: () => state.task,
      draftAssignee: () => state.detail?.assignee,
    ),
  );

  void cancelEdit() =>
      emit(state.copyWith(draft: () => null, draftAssignee: () => null));

  void _draft(Task Function(Task) change) {
    final d = state.draft;
    if (d != null) emit(state.copyWith(draft: () => change(d)));
  }

  void editName(String v) => _draft((d) => d.copyWith(name: v));
  void editNote(String v) => _draft((d) => d.copyWith(description: () => v));
  void setPriority(Priority p) => _draft((d) => d.copyWith(priority: p));
  void setDueDate(DateTime v) => _draft((d) => d.copyWith(dueDate: v));
  void setProofRule(ProofKind? k) =>
      _draft((d) => d.copyWith(proofRule: () => k));

  void setAssignee(Member m) {
    _draft((d) => d.copyWith(assigneeId: () => m.user.id));
    emit(state.copyWith(draftAssignee: () => m.user));
  }

  /// Sends the draft in one update, trimmed. A blank title keeps the old one;
  /// a blank note is saved as none. Leaves edit mode.
  Future<void> save() async {
    final d = state.draft;
    if (d == null) return;
    final before = state.task;
    final name = d.name.trim();
    final note = (d.description ?? '').trim();
    final t = d.copyWith(
      name: name.isEmpty ? state.task.name : name,
      description: () => note.isEmpty ? null : note,
    );
    emit(state.copyWith(draft: () => null, draftAssignee: () => null, task: t));
    try {
      emit(state.copyWith(task: await _api.updateTask(t)));
    } catch (_) {
      emit(state.copyWith(task: before)); // as the server still has it
      rethrow;
    }
    await load(); // the assignee shown may have changed
  }

  Future<void> startWorking() => _status(TaskStatus.inProgress);

  Future<void> markDone() => _status(TaskStatus.done);

  Future<void> _status(TaskStatus s, {String? proofUrl}) async {
    emit(
      state.copyWith(
        task: await _api.setStatus(state.task, s, proofUrl: proofUrl),
      ),
    );
  }

  /// Sends the task to review with a proof link (arcbyte decision 0007).
  Future<void> submitProof(String url) async {
    await _status(TaskStatus.review, proofUrl: url);
    await load(); // shows the proof
  }

  /// Uploads a picked photo or file and sends the task to review (v2-B24).
  /// Throws [ProofTooLarge] before sending one over the limit. When the
  /// upload fails, the task stays as it was and the error is rethrown.
  Future<void> submitProofFile(FileUpload file) async {
    if (file.bytes.length > fileMaxBytes) throw const ProofTooLarge();
    if (state.uploading) return;
    emit(state.copyWith(uploading: true));
    try {
      emit(state.copyWith(task: await _api.uploadProof(state.task, file)));
      await load(); // shows the proof
    } finally {
      emit(state.copyWith(uploading: false));
    }
  }

  /// Reloads after: the submission shows its decision (v2-A17).
  Future<void> approve() async {
    emit(state.copyWith(task: await _api.review(state.task, approve: true)));
    await load();
  }

  Future<void> reject(String reason) async {
    emit(
      state.copyWith(
        task: await _api.review(state.task, approve: false, reason: reason),
      ),
    );
    await load();
  }

  Future<void> requestExtension(DateTime newDue, String reason) async {
    await _api.requestExtension(state.task, newDue, reason);
    await load();
  }

  /// Reloads also when it fails: another reviewer may have decided first.
  Future<void> decideExtension({required bool approve, String? reason}) async {
    try {
      emit(
        state.copyWith(
          task: await _api.decideExtension(
            state.task,
            state.detail!.extension!,
            approve: approve,
            reason: reason,
          ),
        ),
      );
    } finally {
      await load();
    }
  }

  Future<void> archive() => _api.archiveTask(state.task);

  /// Throws [ProofRequired] like the list's checkbox.
  Future<void> tickSubtask(Task sub, {String? proofUrl}) async {
    final next = statusAfterTick(sub, proofUrl: proofUrl);
    if (next == null) return;
    await _api.setStatus(sub, next, proofUrl: proofUrl);
    await load();
  }

  /// [assignee] null: the parent's assignee.
  Future<void> addSubtask(String name, {Member? assignee}) async {
    final v = name.trim();
    if (v.isEmpty) return;
    await _api.createSubtask(state.task, v, assigneeId: assignee?.user.id);
    await load();
  }

  /// Rename and reassign in one go; a blank name keeps the old one.
  Future<void> editSubtask(Task sub, String name, {Member? assignee}) async {
    final v = name.trim().isEmpty ? sub.name : name.trim();
    final to = assignee?.user.id;
    if (v == sub.name && (to == null || to == sub.assigneeId)) return;
    await _api.updateSubtask(state.task, sub, v, assigneeId: to);
    await load();
  }

  Future<void> deleteSubtask(Task sub) async {
    await _api.deleteSubtask(state.task, sub);
    await load();
  }

  Future<void> addComment(
    String body, [
    List<FileUpload> files = const [],
  ]) async {
    final v = body.trim();
    if (v.isEmpty && files.isEmpty) return;
    await _api.addComment(state.task, v, files: files);
    await load();
  }
}
