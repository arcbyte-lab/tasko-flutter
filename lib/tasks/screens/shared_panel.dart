import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/theme/app_colors.dart';
import '../../widgets/pill_button.dart';
import '../home_cubit.dart';
import '../http_tasks_api.dart' show ApiException;
import '../models.dart';
import '../task_detail_cubit.dart';
import '../tasks_api.dart';
import 'home_view.dart';
import 'task_detail_page.dart';
import 'task_edit_parts.dart';

/// What a read-only link shows (v2-B52), frames `project ! guest`, `division
/// ! guest` and `project ! guest-link-off`, in Home's place. [onHome] goes
/// back to the viewer's own Home.
class SharedPanel extends StatelessWidget {
  const SharedPanel({
    super.key,
    required this.code,
    required this.onHome,
    this.keyboardOpen = false,
  });

  final String code;
  final VoidCallback onHome;
  final bool keyboardOpen;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) onHome();
    },
    child: BlocProvider<SharedCubit>(
      create: (context) => SharedCubit(context.read<TasksApi>(), code)..load(),
      child: BlocBuilder<SharedCubit, HomeState>(
        builder: (context, state) {
          final cubit = context.read<SharedCubit>();
          if (cubit.off) return LinkOff(onHome: onHome);
          return HomeView(
            state: state,
            guest: (sharedBy: cubit.sharedBy, onBack: onHome),
            keyboardOpen: keyboardOpen,
            onSelectTab: (_) {},
            onDayTap: cubit.selectDay,
            onClearDay: cubit.clearDay,
            onMonthChange: cubit.changeMonth,
            onWeekChange: cubit.changeWeek,
            onToday: cubit.goToToday,
            onOpenMonth: cubit.openMonth,
            onFoldToWeek: cubit.foldToWeek,
            onToggleCompleted: cubit.toggleCompleted,
            onSearch: (q) => q.isEmpty ? cubit.stopSearch() : cubit.search(q),
            onRetry: cubit.load,
            onOpenWorkbench: () {},
            createActions: const [],
            onNotifications: () {},
            onOpen: (task) async {
              final off = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) => SharedTaskPage(
                    api: context.read<TasksApi>(),
                    code: code,
                    task: task,
                    today: state.today,
                    from: state.activeTab!.name.toUpperCase(),
                  ),
                ),
              );
              // Turned off while they were looking.
              if (off ?? false) await cubit.load();
            },
          );
        },
      ),
    ),
  );
}

/// `project ! guest-link-off`.
class LinkOff extends StatelessWidget {
  const LinkOff({super.key, required this.onHome});

  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return ColoredBox(
      color: c.surfaceBase,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(15),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: c.surfaceBase,
              border: Border.all(color: c.borderDefault),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'SHARED LINK',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.5,
                    color: c.textMuted,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'This link is off',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w500,
                    color: c.textStrong,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Ask the person who shared it for a new one.',
                  style: TextStyle(fontSize: 15, color: c.textMuted),
                ),
                const SizedBox(height: 16),
                PillButton('Back to Home', onPressed: onHome),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// `project ! guest-task`: task detail with nothing to do in it. Pops with
/// true when the link turns out to be off.
class SharedTaskPage extends StatefulWidget {
  const SharedTaskPage({
    super.key,
    required this.api,
    required this.code,
    required this.task,
    required this.today,
    required this.from,
  });

  final TasksApi api;
  final String code;
  final Task task;
  final DateTime today;
  final String from;

  @override
  State<SharedTaskPage> createState() => _SharedTaskPageState();
}

class _SharedTaskPageState extends State<SharedTaskPage> {
  late TaskDetailState _state = TaskDetailState(task: widget.task);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final shared = await widget.api.sharedTask(widget.code, widget.task.id);
      if (!mounted) return;
      setState(
        () => _state = TaskDetailState(
          task: shared.task,
          detail: shared.detail,
          members: [for (final u in shared.people) Member(u, '')],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      if (e case ApiException(status: 404)) return Navigator.pop(context, true);
      setState(() => _state = _state.copyWith(failed: true));
    }
  }

  @override
  Widget build(BuildContext context) => TaskDetailPage(
    state: _state,
    today: widget.today,
    from: widget.from,
    onBack: () => Navigator.pop(context),
    onRetry: () {
      setState(() => _state = _state.copyWith(failed: false));
      _load();
    },
    // A guest can only look: the page draws none of these.
    onProofs: _nothing,
    onExtension: _nothing,
    onApproveExtension: _nothing,
    onRejectExtension: _nothing,
    onDiscussion: _nothing,
    onEdit: _nothing,
    onArchive: _nothing,
    onTickSubtask: (_) {},
    onAddSubtask: (_, _) {},
    onEditSubtask: (_, _, _) {},
    onDeleteSubtask: (_) {},
    onStartWorking: _nothing,
    onMarkDone: _nothing,
    onSubmitProof: _nothing,
    onApprove: _nothing,
    onReject: _nothing,
    edit: EditCallbacks(
      onName: (_) {},
      onNote: (_) {},
      onPriority: (_) {},
      onDueDate: (_) {},
      onAssignee: (_) {},
      onProofRule: (_) {},
      onCancel: _nothing,
      onSave: _nothing,
    ),
  );
}

void _nothing() {}
