import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/late_answers.dart';
import 'http_tasks_api.dart' show refusalOf;
import 'models.dart';
import 'recurring_rules.dart';
import 'tasks_api.dart';

/// The Recurring tab's list (F8, v2-A24): [list] once loaded; [failed] when
/// the load failed and can be retried.
class RecurringListState {
  const RecurringListState({this.list, this.failed = false});

  final RecurringList? list;
  final bool failed;

  bool get loading => list == null && !failed;

  /// "4 RUNNING · 1 PAUSED · 1 ENDED".
  String get counts => scheduleCounts(list?.schedules ?? const []);
}

/// [division]'s recurring tasks. Every member reads them; only a lead gets
/// `canManage` and the create button (0012; owner, 2026-12-07).
class RecurringListCubit extends Cubit<RecurringListState>
    with LateAnswers<RecurringListState> {
  RecurringListCubit(this._api, this.division)
    : super(const RecurringListState());

  final TasksApi _api;
  final TaskTab division;

  Future<void> load() async {
    try {
      emit(RecurringListState(list: await _api.recurringFor(division)));
    } catch (_) {
      emit(const RecurringListState(failed: true));
    }
  }

  Future<void> retry() {
    emit(const RecurringListState());
    return load();
  }
}

/// One recurring task: [detail] once loaded; [busy] while an action runs;
/// [problem] when one was refused or offline (the screen toasts it);
/// [deleted] once it is gone (the screen closes).
class RecurringDetailState {
  const RecurringDetailState({
    this.detail,
    this.failed = false,
    this.busy = false,
    this.problem,
    this.deleted = false,
  });

  final RecurringDetail? detail;
  final bool failed;
  final bool busy;
  final String? problem;
  final bool deleted;

  RecurringTask? get schedule => detail?.schedule;

  /// The "…" menu: a lead's, on one that hasn't ended.
  bool get canManage => detail?.canManage ?? false;
  bool get canPause =>
      canManage &&
      (schedule?.status == RecurringStatus.active ||
          schedule?.status == RecurringStatus.notStarted);
  bool get canStart => canManage && schedule?.status == RecurringStatus.paused;
  bool get canStop =>
      canManage &&
      schedule != null &&
      schedule!.status != RecurringStatus.ended;
  bool get canEdit => canStop;

  /// The delete confirm's counts (0024).
  String get deleteMessage => deleteConfirm(detail?.occurrences ?? const []);
}

class RecurringDetailCubit extends Cubit<RecurringDetailState>
    with LateAnswers<RecurringDetailState> {
  RecurringDetailCubit(this._api, this.id)
    : super(const RecurringDetailState());

  final TasksApi _api;
  final int id;

  Future<void> load() async {
    try {
      emit(RecurringDetailState(detail: await _api.recurringTask(id)));
    } catch (_) {
      emit(const RecurringDetailState(failed: true));
    }
  }

  Future<void> retry() {
    emit(const RecurringDetailState());
    return load();
  }

  Future<void> pause() => _act(() => _api.pauseRecurring(id));
  Future<void> start() => _act(() => _api.startRecurring(id));
  Future<void> stop() => _act(() => _api.stopRecurring(id));

  Future<void> delete() async {
    emit(_with(busy: true));
    try {
      await _api.deleteRecurring(id);
      emit(_with(deleted: true));
    } catch (e) {
      emit(_with(problem: refusalOf(e) ?? "Couldn't change it"));
    }
  }

  /// Runs [call], then reloads: a start adds a task to the list.
  Future<void> _act(Future<void> Function() call) async {
    emit(_with(busy: true));
    try {
      await call();
      emit(RecurringDetailState(detail: await _api.recurringTask(id)));
    } catch (e) {
      emit(_with(problem: refusalOf(e) ?? "Couldn't change it"));
    }
  }

  RecurringDetailState _with({
    bool busy = false,
    String? problem,
    bool deleted = false,
  }) => RecurringDetailState(
    detail: state.detail,
    busy: busy,
    problem: problem,
    deleted: deleted,
  );
}

/// The create and edit sheets' fields (F8): what the task is, who does it,
/// and its rule, time, start and end.
class RecurringFormState {
  const RecurringFormState({
    required this.name,
    required this.rule,
    required this.dueTime,
    this.note = '',
    this.priority = Priority.medium,
    this.proofRule,
    this.assigneeId,
    this.members = const [],
    this.startsOn,
    this.saving = false,
    this.failed = false,
    this.refusal,
  });

  final String name;
  final String note;
  final Priority priority;
  final ProofKind? proofRule;
  final int? assigneeId;

  /// Who it can be assigned to: the division's members.
  final List<Member> members;
  final Repeat rule;

  /// "HH:MM".
  final String dueTime;

  /// Create only: a later day makes it not started until then.
  final DateTime? startsOn;
  final bool saving;
  final bool failed;

  /// Why the server refused it, when it says (v2-B39).
  final String? refusal;

  bool get canSave => name.trim().isNotEmpty && !saving;

  /// "Creates a new task every weekday at 09:00."
  String get sentence => ruleSentence(rule, dueTime);

  Member? get assignee =>
      members.where((m) => m.user.id == assigneeId).firstOrNull;

  RecurringFormState copyWith({
    String? name,
    String? note,
    Priority? priority,
    ProofKind? Function()? proofRule,
    int? Function()? assigneeId,
    List<Member>? members,
    Repeat? rule,
    String? dueTime,
    DateTime? Function()? startsOn,
    bool? saving,
    bool? failed,
    String? Function()? refusal,
  }) => RecurringFormState(
    name: name ?? this.name,
    note: note ?? this.note,
    priority: priority ?? this.priority,
    proofRule: proofRule != null ? proofRule() : this.proofRule,
    assigneeId: assigneeId != null ? assigneeId() : this.assigneeId,
    members: members ?? this.members,
    rule: rule ?? this.rule,
    dueTime: dueTime ?? this.dueTime,
    startsOn: startsOn != null ? startsOn() : this.startsOn,
    saving: saving ?? this.saving,
    failed: failed ?? this.failed,
    refusal: refusal != null ? refusal() : this.refusal,
  );
}

/// Creates a recurring task in [division], or edits [editing]. A change
/// applies from the next task (0024). Leads only; the server refuses others.
class RecurringFormCubit extends Cubit<RecurringFormState>
    with LateAnswers<RecurringFormState> {
  RecurringFormCubit(this._api, this.division, {this.editing, DateTime? today})
    : super(
        editing == null
            ? RecurringFormState(
                name: '',
                // The frame's default: every week on today's weekday, 09:00.
                rule: Repeat(weekdays: [(today ?? DateTime.now()).weekday]),
                dueTime: '09:00',
              )
            : RecurringFormState(
                name: editing.name,
                note: editing.description ?? '',
                priority: editing.priority,
                proofRule: editing.proofRule,
                assigneeId: editing.assigneeId,
                rule: editing.rule,
                dueTime: editing.dueTime,
              ),
      );

  final TasksApi _api;
  final TaskTab division;
  final RecurringTask? editing;

  /// The division's members, for the assignee sheet.
  Future<void> load() async {
    try {
      emit(state.copyWith(members: await _api.membersOf(division)));
    } catch (_) {
      // The assignee sheet stays empty; the rest still works.
    }
  }

  void setName(String v) => emit(state.copyWith(name: v, failed: false));
  void setNote(String v) => emit(state.copyWith(note: v, failed: false));
  void setPriority(Priority v) => emit(state.copyWith(priority: v));
  void setProofRule(ProofKind? v) => emit(state.copyWith(proofRule: () => v));
  void setAssignee(int? userId) =>
      emit(state.copyWith(assigneeId: () => userId));
  void setRule(Repeat v) => emit(state.copyWith(rule: v));
  void setDueTime(String hhmm) => emit(state.copyWith(dueTime: hhmm));
  void setStartsOn(DateTime? day) => emit(state.copyWith(startsOn: () => day));

  /// The saved schedule, or null when refused or offline: then [failed] is
  /// set and the sheet stays.
  Future<RecurringTask?> save() async {
    if (!state.canSave) return null;
    emit(state.copyWith(saving: true, failed: false));
    final note = state.note.trim();
    final s = state;
    try {
      final saved = editing == null
          ? await _api.createRecurring(
              division,
              name: s.name.trim(),
              note: note.isEmpty ? null : note,
              priority: s.priority,
              proofRule: s.proofRule,
              assigneeId: s.assigneeId,
              rule: s.rule,
              dueTime: s.dueTime,
              startsOn: s.startsOn,
            )
          : await _api.updateRecurring(
              RecurringTask(
                id: editing!.id,
                divisionId: editing!.divisionId,
                creatorId: editing!.creatorId,
                name: s.name.trim(),
                description: note.isEmpty ? null : note,
                priority: s.priority,
                proofRule: s.proofRule,
                assigneeId: s.assigneeId,
                rule: s.rule,
                dueTime: s.dueTime,
                runCount: editing!.runCount,
                nextRunAt: editing!.nextRunAt,
                status: editing!.status,
                pausedAt: editing!.pausedAt,
              ),
            );
      emit(state.copyWith(saving: false));
      return saved;
    } catch (e) {
      emit(
        state.copyWith(
          saving: false,
          failed: true,
          refusal: () => refusalOf(e),
        ),
      );
      return null;
    }
  }
}
