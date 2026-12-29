import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/late_answers.dart';
import 'http_tasks_api.dart' show refusalOf;
import 'models.dart';
import 'recurring_rules.dart' show timeOf;
import 'tasks_api.dart';

class CreateTaskState {
  const CreateTaskState({
    required this.tab,
    this.name = '',
    this.note = '',
    this.priority = Priority.medium,
    this.dueDate,
    this.members = const [],
    this.assignee,
    this.repeat,
    this.proofRule,
    this.submitting = false,
    this.failed = false,
    this.refusal,
  });

  /// Where the task is created. Changeable from "my tasks" (decision 0017).
  final TaskTab tab;
  final String name;
  final String note;
  final Priority priority;
  final DateTime? dueDate;

  /// Empty in `private`: personal tasks have no assignee.
  final List<Member> members;

  /// Defaults to the current user, the first member.
  final Member? assignee;

  /// Division leads only (arcbyte decision 0012).
  final Repeat? repeat;

  /// What the assignee sends to finish it (0030); none on a private task.
  /// A task with one is reviewed by its creator or its place's managers
  /// (0040): there is no reviewer to pick.
  final ProofKind? proofRule;
  final bool submitting;

  /// The create was refused or didn't reach the server; the sheet stays.
  final bool failed;

  /// Why the server refused the recurring task, when it says (v2-B39).
  final String? refusal;

  bool get canSubmit => name.trim().isNotEmpty && !submitting;

  CreateTaskState copyWith({
    TaskTab? tab,
    String? name,
    String? note,
    Priority? priority,
    DateTime? dueDate,
    List<Member>? members,
    Member? Function()? assignee,
    Repeat? Function()? repeat,
    ProofKind? Function()? proofRule,
    bool? submitting,
    bool? failed,
    String? Function()? refusal,
  }) => CreateTaskState(
    tab: tab ?? this.tab,
    name: name ?? this.name,
    note: note ?? this.note,
    priority: priority ?? this.priority,
    dueDate: dueDate ?? this.dueDate,
    members: members ?? this.members,
    assignee: assignee != null ? assignee() : this.assignee,
    repeat: repeat != null ? repeat() : this.repeat,
    proofRule: proofRule != null ? proofRule() : this.proofRule,
    submitting: submitting ?? this.submitting,
    failed: failed ?? this.failed,
    refusal: refusal != null ? refusal() : this.refusal,
  );
}

/// The draft behind the create sheet. Submits once.
class CreateTaskCubit extends Cubit<CreateTaskState>
    with LateAnswers<CreateTaskState> {
  /// A [repeat] makes Done create a recurring task (F8, 0024).
  CreateTaskCubit(this._api, TaskTab tab, {Repeat? repeat})
    : super(CreateTaskState(tab: tab, repeat: repeat));

  final TasksApi _api;

  TaskTab get tab => state.tab;
  bool get isTeam => tab.kind != TabKind.private;

  Future<void> load() async {
    if (!isTeam) return;
    final tab = this.tab;
    final members = await _api.membersOf(tab);
    // Another tab may have been picked while these loaded.
    if (isClosed || this.tab != tab) return;
    // Someone picked in the last tab stays if they're in this one too.
    final kept = members
        .where((m) => m.user.id == _carried?.user.id)
        .firstOrNull;
    _carried = null;
    emit(
      state.copyWith(
        members: members,
        assignee: () => kept ?? members.firstOrNull,
      ),
    );
  }

  /// The assignee across a tab change, kept if they're in the new tab.
  Member? _carried;

  /// Moves the draft to [tab] (from "my tasks"). The assignee stays only if
  /// they're in the new tab; repeat belongs to the old one, and a private
  /// task takes no proof.
  Future<void> setTab(TaskTab tab) async {
    if (tab == this.tab) return;
    _carried = state.assignee;
    emit(
      state.copyWith(
        tab: tab,
        members: const [],
        assignee: () => null,
        repeat: () => null,
        proofRule: tab.kind == TabKind.private ? () => null : null,
      ),
    );
    await load();
  }

  void setName(String v) => emit(state.copyWith(name: v));
  void setNote(String v) => emit(state.copyWith(note: v));
  void setPriority(Priority v) => emit(state.copyWith(priority: v));
  void setDueDate(DateTime v) => emit(state.copyWith(dueDate: v));
  void setAssignee(Member v) => emit(state.copyWith(assignee: () => v));

  /// Null needs no proof.
  void setProofRule(ProofKind? v) => emit(state.copyWith(proofRule: () => v));

  /// A rule makes Done create a recurring task; null a one-off task.
  void setRepeat(Repeat? v) => emit(state.copyWith(repeat: () => v));

  /// Null when the title is blank, or the create failed: then
  /// [CreateTaskState.failed] is set and the sheet stays. A blank note is
  /// stored as null.
  Future<Task?> submit() async {
    if (!state.canSubmit) return null;
    emit(state.copyWith(submitting: true, failed: false));
    final note = state.note.trim();
    try {
      return await _api.createTask(
        tab,
        name: state.name.trim(),
        description: note.isEmpty ? null : note,
        priority: state.priority,
        dueDate: state.dueDate,
        assigneeId: isTeam ? state.assignee?.user.id : null,
        proofRule: isTeam ? state.proofRule : null,
      );
    } catch (_) {
      emit(state.copyWith(submitting: false, failed: true));
      return null;
    }
  }

  /// With a rule set: creates the recurring task instead (0024). It starts on
  /// the due date's day, at its time; with none, today at 09:00. Its first
  /// task is on Home at once unless that day is later. Null as [submit].
  Future<RecurringTask?> submitRecurring() async {
    final rule = state.repeat;
    if (rule == null || !state.canSubmit) return null;
    emit(state.copyWith(submitting: true, failed: false));
    final note = state.note.trim();
    final due = state.dueDate;
    try {
      return await _api.createRecurring(
        tab,
        name: state.name.trim(),
        note: note.isEmpty ? null : note,
        priority: state.priority,
        proofRule: state.proofRule,
        assigneeId: state.assignee?.user.id,
        rule: rule,
        dueTime: timeOf(due),
        startsOn: due,
      );
    } catch (e) {
      emit(
        state.copyWith(
          submitting: false,
          failed: true,
          refusal: () => refusalOf(e),
        ),
      );
      return null;
    }
  }
}
