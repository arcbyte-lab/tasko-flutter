import 'package:flutter_bloc/flutter_bloc.dart';

import '../tasks/models.dart';
import '../tasks/tasks_api.dart';

/// The notification list; null until loaded.
class NotificationsCubit extends Cubit<List<AppNotification>?> {
  NotificationsCubit(this._api) : super(null);

  final TasksApi _api;

  /// The sheet may be closed before an answer comes.
  @override
  void emit(List<AppNotification>? state) {
    if (!isClosed) super.emit(state);
  }

  Future<void> load() async => emit(await _api.notifications());

  Future<void> markRead(AppNotification n) async {
    if (!n.unread) return;
    await _api.markRead(n.id);
    await load();
  }

  /// What [n] is about (0038): marks it read, then gives its task, fetched
  /// fresh, or its project's id. Both null for a type with no target.
  /// Throws [ApiException] when the viewer can no longer open the task.
  Future<({Task? task, int? projectId})> open(AppNotification n) async {
    await markRead(n);
    final id = n.taskId;
    return (
      task: id == null ? null : await _api.task(id),
      projectId: n.projectId,
    );
  }

  Future<void> markAllRead() async {
    await _api.markAllRead();
    await load();
  }
}
