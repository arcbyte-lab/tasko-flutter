import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/late_answers.dart';
import '../tasks/models.dart';
import '../tasks/tasks_api.dart';

/// The notification list. [items] is null until loaded; [failed] while the
/// first load didn't work and there is nothing to show.
typedef NotificationsState = ({List<AppNotification>? items, bool failed});

class NotificationsCubit extends Cubit<NotificationsState>
    with LateAnswers<NotificationsState> {
  NotificationsCubit(this._api) : super((items: null, failed: false));

  final TasksApi _api;

  /// Also Retry. A list that is already there stays when it fails.
  Future<void> load() async {
    if (state.failed) emit((items: null, failed: false));
    try {
      emit((items: await _api.notifications(), failed: false));
    } catch (_) {
      if (state.items == null) emit((items: null, failed: true));
    }
  }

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
