import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/late_answers.dart';
import 'models.dart';
import 'tasks_api.dart';

class CreateProjectState {
  const CreateProjectState({
    this.name = '',
    this.description = '',
    this.dueDate,
    this.members = const [],
    this.saving = false,
    this.failed = false,
  });

  final String name;
  final String description;

  /// A date, no time: a project's due date is a day (owner, 2026-12-03).
  final DateTime? dueDate;

  /// Picked in the members sheet, each with a role; never the owner, who is
  /// the creator (0023).
  final List<Member> members;
  final bool saving;

  /// The create was refused or didn't reach the server; the sheet stays and
  /// toasts.
  final bool failed;

  bool get canSave => name.trim().isNotEmpty && !saving;

  CreateProjectState copyWith({
    String? name,
    String? description,
    DateTime? Function()? dueDate,
    List<Member>? members,
    bool? saving,
    bool? failed,
  }) => CreateProjectState(
    name: name ?? this.name,
    description: description ?? this.description,
    dueDate: dueDate == null ? this.dueDate : dueDate(),
    members: members ?? this.members,
    saving: saving ?? this.saving,
    failed: failed ?? this.failed,
  );
}

/// The create-project sheet (v2-B16, 0010): a division lead names the
/// project, may describe it, give it a due date and pick members, each
/// starting as Member. The creator is the owner, shown locked (0023), and is
/// never in [CreateProjectState.members]. Done creates it in one call;
/// [onCreated] gets the new project's tab.
class CreateProjectCubit extends Cubit<CreateProjectState>
    with LateAnswers<CreateProjectState> {
  CreateProjectCubit(
    this._api, {
    required this.divisionId,
    required this.me,
    required this.onCreated,
  }) : super(const CreateProjectState());

  final TasksApi _api;
  final int divisionId;

  /// The creator: the locked Owner row.
  final User me;
  final void Function(TaskTab project) onCreated;

  void nameChanged(String name) =>
      emit(state.copyWith(name: name, failed: false));

  void descriptionChanged(String description) =>
      emit(state.copyWith(description: description, failed: false));

  void dueDateChanged(DateTime? day) => emit(
    state.copyWith(
      dueDate: () =>
          day == null ? null : DateTime(day.year, day.month, day.day),
    ),
  );

  /// Adds [user] as Member; the creator and anyone already picked are skipped.
  void addMember(User user) {
    if (user.id == me.id || state.members.any((m) => m.user.id == user.id)) {
      return;
    }
    emit(state.copyWith(members: [...state.members, Member(user, 'member')]));
  }

  /// The members sheet's Done: its picks replace these, never the owner.
  void membersChanged(List<Member> members) => emit(
    state.copyWith(
      members: [
        for (final m in members)
          if (m.user.id != me.id && m.role != 'owner') m,
      ],
    ),
  );

  void removeMember(int userId) => emit(
    state.copyWith(
      members: [
        for (final m in state.members)
          if (m.user.id != userId) m,
      ],
    ),
  );

  /// PIC, Member or Viewer. Owner isn't offered: the creator owns it, and
  /// hands it over later from the team sheet (0023).
  void setRole(int userId, String role) {
    if (role == 'owner') return;
    emit(
      state.copyWith(
        members: [
          for (final m in state.members)
            m.user.id == userId ? Member(m.user, role) : m,
        ],
      ),
    );
  }

  Future<void> save() async {
    if (!state.canSave) return;
    final s = state;
    emit(s.copyWith(saving: true, failed: false));
    try {
      final tab = await _api.createProject(
        divisionId,
        s.name.trim(),
        description: s.description.trim().isEmpty ? null : s.description.trim(),
        dueDate: s.dueDate,
        members: [for (final m in s.members) (userId: m.user.id, role: m.role)],
      );
      emit(state.copyWith(saving: false));
      onCreated(tab);
    } catch (_) {
      emit(state.copyWith(saving: false, failed: true));
    }
  }
}
