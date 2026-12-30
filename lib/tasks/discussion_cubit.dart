import 'dart:ui' show VoidCallback;

import 'package:flutter_bloc/flutter_bloc.dart';

import 'models.dart';
import 'tasks_api.dart';

/// The list, null while loading, and the search it answers; [failed] when the
/// last load failed.
typedef DiscussionListState = ({
  DiscussionList? list,
  String query,
  bool failed,
});

/// The Discussion list (hifi H13): tasks with comments, newest first,
/// searched by task name or code.
class DiscussionListCubit extends Cubit<DiscussionListState> {
  DiscussionListCubit(this._api)
    : super((list: null, query: '', failed: false));

  final TasksApi _api;
  String _query = '';

  /// A comment may get through after the app has left Discussion.
  @override
  void emit(DiscussionListState state) {
    if (!isClosed) super.emit(state);
  }

  /// The search in force; empty for the full list.
  String get query => _query;

  /// A failed reload keeps what is on screen.
  Future<void> load([String? query]) async {
    final asked = _query = query ?? _query;
    try {
      final list = await _api.discussions(query: asked);
      emit((list: list, query: asked, failed: false));
    } catch (_) {
      if (state.list == null) emit((list: null, query: asked, failed: true));
    }
  }

  Future<void> retry() {
    emit((list: null, query: '', failed: false));
    return load();
  }
}

class ConversationState {
  const ConversationState({
    this.comments = const [],
    this.me,
    this.loading = true,
    this.readOnly = false,
    this.failed = false,
  });

  final List<Comment> comments;
  final User? me;
  final bool loading;

  /// Its project is cancelled (0029): no composer.
  final bool readOnly;

  /// The load failed: the page offers Retry.
  final bool failed;
}

/// One conversation: a task's comments. Opening it marks it read.
class ConversationCubit extends Cubit<ConversationState> {
  ConversationCubit(this._api, this.task, {this.onSentLate})
    : super(const ConversationState());

  final TasksApi _api;
  final Task task;

  /// A comment got through after the page was left: what is on screen by then
  /// does not have it.
  final VoidCallback? onSentLate;

  /// A comment with files takes seconds; the page may be closed by then.
  @override
  void emit(ConversationState state) {
    if (!isClosed) super.emit(state);
  }

  Future<void> load() async {
    if (state.failed) emit(const ConversationState());
    final User me;
    final TaskDetail detail;
    try {
      me = await _api.me();
      detail = await _api.detail(task);
    } catch (_) {
      return emit(const ConversationState(loading: false, failed: true));
    }
    emit(
      ConversationState(
        comments: detail.comments,
        me: me,
        loading: false,
        readOnly: detail.readOnly,
      ),
    );
    await _api.markDiscussionRead(task);
  }

  /// Throws when it did not go through; the composer keeps what was written.
  Future<void> send(String text, [List<FileUpload> files = const []]) async {
    final body = text.trim();
    if ((body.isEmpty && files.isEmpty) || state.readOnly) return;
    final c = await _api.addComment(task, body, files: files);
    if (isClosed) onSentLate?.call();
    emit(
      ConversationState(
        comments: [...state.comments, c],
        me: state.me,
        loading: false,
        readOnly: state.readOnly,
      ),
    );
  }
}
