import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/late_answers.dart';
import 'models.dart';
import 'tasks_api.dart';

DateTime? _day(DateTime? d) =>
    d == null ? null : DateTime(d.year, d.month, d.day);

/// The fields of the edit and duplicate sheets.
class ProjectFormState {
  const ProjectFormState({
    required this.name,
    this.description = '',
    this.dueDate,
    this.copy = CopyMode.tasks,
    this.saving = false,
    this.failed = false,
  });

  final String name;
  final String description;

  /// A day, no time (owner, 2026-12-03).
  final DateTime? dueDate;

  /// Duplicate only.
  final CopyMode copy;
  final bool saving;

  /// Refused or offline: the sheet stays and toasts.
  final bool failed;

  ProjectFormState copyWith({
    String? name,
    String? description,
    DateTime? Function()? dueDate,
    CopyMode? copy,
    bool? saving,
    bool? failed,
  }) => ProjectFormState(
    name: name ?? this.name,
    description: description ?? this.description,
    dueDate: dueDate == null ? this.dueDate : dueDate(),
    copy: copy ?? this.copy,
    saving: saving ?? this.saving,
    failed: failed ?? this.failed,
  );
}

/// The shared field edits; a change clears a failure.
mixin _ProjectForm on Cubit<ProjectFormState> {
  void nameChanged(String name) =>
      emit(state.copyWith(name: name, failed: false));

  void descriptionChanged(String description) =>
      emit(state.copyWith(description: description, failed: false));

  void dueDateChanged(DateTime? day) =>
      emit(state.copyWith(dueDate: () => _day(day), failed: false));

  /// Runs [call]; on any failure the sheet stays, marked [ProjectFormState.failed].
  Future<void> _saving(Future<void> Function() call) async {
    emit(state.copyWith(saving: true, failed: false));
    try {
      await call();
      emit(state.copyWith(saving: false));
    } catch (_) {
      emit(state.copyWith(saving: false, failed: true));
    }
  }
}

/// Edit project (v2-B17, A13): the owner or a PIC changes the name, the
/// description and the due date of [project], loaded from [info]. Save is on
/// for a valid change; [onSaved] gets the new Info.
class EditProjectCubit extends Cubit<ProjectFormState>
    with LateAnswers<ProjectFormState>, _ProjectForm {
  EditProjectCubit(this._api, this.project, this.info, {required this.onSaved})
    : super(
        ProjectFormState(
          name: info.name,
          description: info.description ?? '',
          dueDate: _day(info.dueDate),
        ),
      );

  final TasksApi _api;
  final TaskTab project;
  final ProjectInfo info;
  final void Function(ProjectInfo info) onSaved;

  bool get _nameChanged => state.name.trim() != info.name;
  bool get _descriptionChanged =>
      state.description.trim() != (info.description ?? '');
  bool get _dueChanged => state.dueDate != _day(info.dueDate);

  bool get canSave =>
      state.name.trim().isNotEmpty &&
      !state.saving &&
      (_nameChanged || _descriptionChanged || _dueChanged);

  Future<void> save() async {
    if (!canSave) return;
    final s = state;
    await _saving(() async {
      final saved = await _api.updateProject(
        project,
        name: _nameChanged ? s.name.trim() : null,
        description: _descriptionChanged ? s.description.trim() : null,
        dueDate: _dueChanged ? s.dueDate : null,
        clearDueDate: _dueChanged && s.dueDate == null,
      );
      onSaved(saved);
    });
  }
}

/// Duplicate project (v2-B17, A14, 0029): a division lead names the copy
/// (its name and " (copy)" to start), may describe it and date it, and picks what
/// comes along. [onCreated] gets the copy's tab.
class DuplicateProjectCubit extends Cubit<ProjectFormState>
    with LateAnswers<ProjectFormState>, _ProjectForm {
  DuplicateProjectCubit(this._api, this.project, {required this.onCreated})
    : super(ProjectFormState(name: '${project.name} (copy)'));

  final TasksApi _api;
  final TaskTab project;
  final void Function(TaskTab copy) onCreated;

  void copyChanged(CopyMode copy) => emit(state.copyWith(copy: copy));

  bool get canSave => state.name.trim().isNotEmpty && !state.saving;

  Future<void> save() async {
    if (!canSave) return;
    final s = state;
    await _saving(() async {
      final copy = await _api.duplicateProject(
        project,
        name: s.name.trim(),
        description: s.description.trim().isEmpty ? null : s.description.trim(),
        dueDate: s.dueDate,
        copy: s.copy,
      );
      onCreated(copy);
    });
  }
}
