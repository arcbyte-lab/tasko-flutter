import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../widgets/back_pill.dart';
import '../../widgets/chips.dart';
import '../../core/theme/app_colors.dart';
import '../../core/toast.dart';
import '../models.dart';
import '../task_detail_cubit.dart';
import '../task_rules.dart';
import '../tasks_api.dart';
import '../upload_rules.dart';
import '../widgets/pickers.dart' show formatTime;
import '../widgets/reason_sheets.dart';
import '../widgets/task_badges.dart';
import '../../widgets/loading.dart';
import '../../widgets/round_button.dart';
import '../../widgets/task_checkbox.dart';
import '../../widgets/user_avatar.dart';
import 'image_viewer.dart';
import 'task_detail_parts.dart';
import 'recurring_detail_page.dart';
import 'task_sheets.dart';
import 'task_edit_parts.dart';
import '../http_tasks_api.dart' show ApiException;

/// Pushes Task Detail v2 (B44), frame `home ! task-detail`, over the nav
/// bar. [from] names the screen it came from, for the back pill. Completes
/// once the page is closed, so the caller can reload.
Future<void> openTaskDetail(
  BuildContext context, {
  required TasksApi api,
  required Task task,
  required DateTime today,
  String from = 'HOME',
}) async {
  final cubit = TaskDetailCubit(api, task)..load();
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: _TaskDetailRoute(api: api, today: today, from: from),
      ),
    ),
  );
  await cubit.close();
}

/// Wires [TaskDetailPage] to the cubit and the follow-up sheets.
class _TaskDetailRoute extends StatelessWidget {
  const _TaskDetailRoute({
    required this.api,
    required this.today,
    required this.from,
  });

  final TasksApi api;
  final DateTime today;
  final String from;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<TaskDetailCubit>();
    return BlocBuilder<TaskDetailCubit, TaskDetailState>(
      builder: (context, state) {
        final task = state.task;
        // An image proof, or one in the task's thread, opens in the viewer
        // (0026), as Media's do.
        void openImage(List<MediaFile> images, int i) => openImageViewer(
          context,
          api: api,
          images: images,
          index: i,
          task: (
            id: task.id,
            code: task.code,
            name: task.name,
            place: state.detail!.tab.name,
          ),
        );
        return TaskDetailPage(
          state: state,
          today: today,
          from: from,
          onBack: () => Navigator.pop(context),
          onRetry: cubit.retry,
          onProofs: () => showSubmissions(
            context,
            proofs: state.detail!.proofs,
            meId: state.me?.id,
            today: today,
            onOpenImage: openImage,
          ),
          onExtension: () async {
            final v = await showExtensionRequest(
              context,
              currentDue: task.dueDate,
              today: today,
            );
            if (v == null) return;
            await cubit.requestExtension(v.$1, v.$2);
            if (context.mounted) showToast(context, 'extension requested');
          },
          onDiscussion: () =>
              showTaskDiscussion(context, cubit, today, onOpenImage: openImage),
          onEdit: cubit.startEdit,
          onArchive: () async {
            final yes = await showArchiveConfirm(
              context,
              name: task.name,
              subtasks: state.detail!.subtasks.length,
            );
            if (!yes || !context.mounted) return;
            try {
              await cubit.archive();
              if (context.mounted) Navigator.pop(context);
            } on ApiException catch (e) {
              if (context.mounted) showToast(context, e.message);
            }
          },
          edit: EditCallbacks(
            onName: cubit.editName,
            onNote: cubit.editNote,
            onPriority: cubit.setPriority,
            onDueDate: cubit.setDueDate,
            onAssignee: cubit.setAssignee,
            onProofRule: cubit.setProofRule,
            onCancel: cubit.cancelEdit,
            onSave: () async {
              try {
                await cubit.save();
                if (context.mounted) showToast(context, 'changes saved');
              } on ApiException catch (e) {
                await cubit.load(); // back to what the server has
                if (context.mounted) showToast(context, e.message);
              }
            },
          ),
          onTickSubtask: (sub) => cubit.tickSubtask(sub),
          onAddSubtask: (name, who) => cubit.addSubtask(name, assignee: who),
          onEditSubtask: (sub, name, who) =>
              cubit.editSubtask(sub, name, assignee: who),
          onDeleteSubtask: cubit.deleteSubtask,
          onOpenRecurring: (r) => openRecurringDetail(
            context,
            api: api,
            id: r.id,
            place: state.detail!.tab.name,
            today: today,
            from: (task.code ?? task.name).toUpperCase(),
          ).then((_) => cubit.load()),
          onOpenSubtask: (sub) => openTaskDetail(
            context,
            api: api,
            task: sub,
            today: today,
            from: task.name.toUpperCase(),
          ).then((_) => cubit.load()),
          onStartWorking: cubit.startWorking,
          onMarkDone: cubit.markDone,
          onSubmitProof: () async {
            if (!state.needsUpload) {
              final link = await showProofSheet(context);
              if (link != null) await cubit.submitProof(link);
              return;
            }
            // An Image or File task: a photo or a document from the phone.
            final image = task.proofRule == ProofKind.image;
            final picked = await FilePicker.pickFile(
              type: image ? FileType.image : FileType.custom,
              allowedExtensions: image ? null : proofExtensions,
            );
            if (picked == null || !context.mounted) return;
            final refused = image ? null : proofFileError(picked.name);
            if (refused != null) return showToast(context, refused);
            try {
              // Read only a file that can be sent; the cubit checks again.
              if ((await picked.length() ?? 0) > fileMaxBytes) {
                throw const ProofTooLarge();
              }
              await cubit.submitProofFile(
                FileUpload(
                  name: picked.name,
                  bytes: await picked.readAsBytes(),
                ),
              );
            } on ProofTooLarge catch (e) {
              if (context.mounted) showToast(context, e.message);
            } on ApiException catch (e) {
              if (context.mounted) showToast(context, e.message);
            } catch (_) {
              if (context.mounted) {
                showToast(
                  context,
                  "Couldn't send the proof. Check your connection and try "
                  'again',
                );
              }
            }
          },
          onApprove: cubit.approve,
          onReject: () async {
            final reason = await showRejectSheet(context);
            if (reason != null) await cubit.reject(reason);
          },
        );
      },
    );
  }
}

/// Task detail v2 drawn from plain [state]: loading, each status, sub-tasks
/// with the gate, sub-task detail, read-only and error (B44).
class TaskDetailPage extends StatelessWidget {
  const TaskDetailPage({
    super.key,
    required this.state,
    required this.today,
    required this.onBack,
    required this.onRetry,
    required this.onProofs,
    required this.onExtension,
    required this.onDiscussion,
    required this.onEdit,
    required this.onArchive,
    required this.onTickSubtask,
    required this.onAddSubtask,
    required this.onEditSubtask,
    required this.onDeleteSubtask,
    required this.onOpenSubtask,
    this.onOpenRecurring,
    required this.onStartWorking,
    required this.onMarkDone,
    required this.onSubmitProof,
    required this.onApprove,
    required this.onReject,
    required this.edit,
    this.from = 'HOME',
  });

  final TaskDetailState state;
  final DateTime today;
  final String from;
  final VoidCallback onBack;
  final VoidCallback onRetry;
  final VoidCallback onProofs;
  final VoidCallback onExtension;
  final VoidCallback onDiscussion;
  final VoidCallback onEdit;
  final VoidCallback onArchive;
  final ValueChanged<Task> onTickSubtask;
  final void Function(String name, Member? assignee) onAddSubtask;
  final void Function(Task sub, String name, Member? assignee) onEditSubtask;
  final ValueChanged<Task> onDeleteSubtask;
  final ValueChanged<Task> onOpenSubtask;

  /// Opens the schedule an occurrence came from (F8).
  final ValueChanged<RecurringTask>? onOpenRecurring;
  final VoidCallback onStartWorking;
  final VoidCallback onMarkDone;
  final VoidCallback onSubmitProof;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final EditCallbacks edit;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final detail = state.detail;
    final editing = state.editing && detail != null;
    final body = state.failed
        ? Align(
            alignment: Alignment.topCenter,
            child: RetryBanner(
              message: "Couldn't load this task",
              onRetry: onRetry,
            ),
          )
        : detail == null
        ? const _Skeleton()
        : editing
        ? TaskEditBody(state: state, today: today, edit: edit)
        : _Body(
            state: state,
            today: today,
            onTickSubtask: onTickSubtask,
            onAddSubtask: onAddSubtask,
            onEditSubtask: onEditSubtask,
            onDeleteSubtask: onDeleteSubtask,
            onOpenSubtask: onOpenSubtask,
            onOpenRecurring: onOpenRecurring,
          );
    return Scaffold(
      backgroundColor: c.surfacePure,
      body: SafeArea(
        child: Column(
          children: [
            _TopBar(
              from: from,
              detail: detail,
              team: !state.task.personal,
              canEdit: state.canEdit,
              editing: editing,
              onBack: onBack,
              onProofs: onProofs,
              onExtension: onExtension,
              onDiscussion: onDiscussion,
              onEdit: editing ? edit.onCancel : onEdit,
              onArchive: onArchive,
            ),
            Expanded(child: body),
            if (editing)
              TaskEditBar(onCancel: edit.onCancel, onSave: edit.onSave)
            else if (detail != null)
              _StatusCard(
                task: state.task,
                action: state.action,
                gated: state.gated,
                uploading: state.uploading,
                subtasks: detail.subtasks,
                onStartWorking: onStartWorking,
                onMarkDone: onMarkDone,
                onSubmitProof: onSubmitProof,
                onApprove: onApprove,
                onReject: onReject,
              ),
          ],
        ),
      ),
    );
  }
}

/// `top bar ! actions-strip ! task-detail`: the back pill, then proofs,
/// extension, discussion, edit and more. A read-only task keeps only what
/// reads.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.from,
    required this.detail,
    required this.team,
    required this.canEdit,
    required this.editing,
    required this.onBack,
    required this.onProofs,
    required this.onExtension,
    required this.onDiscussion,
    required this.onEdit,
    required this.onArchive,
  });

  final String from;
  final TaskDetail? detail;
  final bool team;
  final bool canEdit;
  final bool editing;
  final VoidCallback onBack;
  final VoidCallback onProofs;
  final VoidCallback onExtension;
  final VoidCallback onDiscussion;
  final VoidCallback onEdit;
  final VoidCallback onArchive;

  @override
  Widget build(BuildContext context) {
    final d = detail;
    final write = d != null && !d.readOnly;
    return Padding(
      padding: const EdgeInsets.fromLTRB(15, 12, 15, 12),
      child: Row(
        spacing: 6,
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: BackPill(onBack, label: from),
            ),
          ),
          if (d != null && d.proofs.isNotEmpty)
            RoundButton(
              icon: Icons.upload_file_outlined,
              tooltip: 'Submitted proofs',
              onTap: onProofs,
            ),
          if (write && d.canRequestExtension)
            RoundButton(
              icon: Icons.event_repeat_outlined,
              tooltip: d.pendingExtension == null
                  ? 'Request extension'
                  : 'Extension pending',
              onTap: d.pendingExtension == null ? onExtension : null,
            ),
          if (d != null && team)
            RoundButton(
              icon: Icons.chat_bubble_outline,
              tooltip: 'Discussion',
              onTap: onDiscussion,
            ),
          if (canEdit)
            RoundButton(
              icon: Icons.edit_outlined,
              tooltip: editing ? 'Stop editing' : 'Edit',
              active: editing,
              onTap: onEdit,
            ),
          // `more ! menu`: Archive, for the task's creator (0030).
          if (write && d.canArchive)
            MenuAnchor(
              style: MenuStyle(
                backgroundColor: WidgetStatePropertyAll(
                  AppColors.of(context).surfaceRaised,
                ),
              ),
              menuChildren: [
                MenuItemButton(
                  leadingIcon: Icon(
                    Icons.delete_outline,
                    color: AppColors.of(context).tintRedText,
                  ),
                  onPressed: onArchive,
                  child: Text(
                    'Archive',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.of(context).tintRedText,
                    ),
                  ),
                ),
              ],
              builder: (context, menu, _) => RoundButton(
                icon: Icons.more_horiz,
                tooltip: 'More',
                active: menu.isOpen,
                onTap: () => menu.isOpen ? menu.close() : menu.open(),
              ),
            ),
        ],
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.state,
    required this.today,
    required this.onTickSubtask,
    required this.onAddSubtask,
    required this.onEditSubtask,
    required this.onDeleteSubtask,
    required this.onOpenSubtask,
    this.onOpenRecurring,
  });

  final TaskDetailState state;
  final DateTime today;
  final ValueChanged<Task> onTickSubtask;
  final void Function(String name, Member? assignee) onAddSubtask;
  final void Function(Task sub, String name, Member? assignee) onEditSubtask;
  final ValueChanged<Task> onDeleteSubtask;
  final ValueChanged<Task> onOpenSubtask;

  /// Opens the schedule an occurrence came from (F8).
  final ValueChanged<RecurringTask>? onOpenRecurring;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final task = state.task;
    final detail = state.detail!;
    final me = state.me;
    final due = task.dueDate;
    final note = dueNote(task, today);
    final late = isOverdue(task, today);
    final proof = task.proofRule;
    return ListView(
      padding: const EdgeInsets.fromLTRB(15, 4, 15, 24),
      children: [
        Text(
          task.name,
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w500,
            color: c.textStrong,
          ),
        ),
        Row(
          spacing: 8,
          children: [
            if (task.code != null)
              Text(
                task.code!,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: c.textStrong,
                ),
              ),
            if (detail.tab.kind != TabKind.private)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  border: Border.all(color: c.borderDefault),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  detail.tab.kind == TabKind.division
                      ? '@${detail.tab.name}'
                      : detail.tab.name,
                  style: TextStyle(fontSize: 11, color: c.textDefault),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            PriorityBadge(task.priority),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                due == null
                    ? 'No due date'
                    : [
                        'Due ${shortDate(due, today)}, '
                            '${formatTime(TimeOfDay.fromDateTime(due))}',
                        ?note,
                      ].join(' · '),
                style: TextStyle(
                  fontSize: 12,
                  color: late ? c.tintRedText : c.textMuted,
                ),
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (!task.personal)
              MetaChip(
                leading: UserAvatar(
                  state.userOf(task.assigneeId) ?? detail.assignee,
                  mine: task.assigneeId == me?.id,
                ),
                label: task.assigneeId == null
                    ? 'Nobody'
                    : task.assigneeId == me?.id
                    ? 'Me'
                    : (detail.assignee?.name ?? ''),
              ),
            // Review only follows a proof (0004); any of them decides (0040).
            if (proof != null && detail.reviewers.isNotEmpty)
              GestureDetector(
                onTap: () => showReviewersSheet(
                  context,
                  detail.reviewers,
                  me?.id,
                  state.members,
                ),
                child: MetaChip(
                  key: const Key('reviewers-chip'),
                  leading: UserAvatar(
                    detail.reviewers.first,
                    mine: detail.reviewers.first.id == me?.id,
                  ),
                  label: 'Reviews: ${reviewersLabel(detail.reviewers, me?.id)}',
                ),
              ),
            if (proof != null)
              MetaChip(
                leading: Icon(
                  Icons.attach_file,
                  size: 16,
                  color: c.iconDefault,
                ),
                label: 'Proof: ${proof.label}',
              ),
            // An occurrence names its schedule (frame `recurring ! occurrence
            // ! task-detail`), and opens it.
            if (detail.recurring case final r?)
              GestureDetector(
                onTap: onOpenRecurring == null
                    ? null
                    : () => onOpenRecurring!(r),
                child: MetaChip(
                  key: const Key('recurring-chip'),
                  leading: Icon(Icons.repeat, size: 16, color: c.tintBlueText),
                  label: r.name,
                  color: c.tintBlueText,
                ),
              ),
          ],
        ),
        if (task.description case final d? when d.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(d, style: TextStyle(fontSize: 15, color: c.textMuted)),
        ],
        if (detail.readOnly) ...[
          const SizedBox(height: 16),
          Text(
            'This project is cancelled. Its tasks can be read, not changed.',
            style: TextStyle(fontSize: 13, color: c.textSubtle),
          ),
        ],
        if (!state.isSubtask) ...[
          const SizedBox(height: 16),
          _Subtasks(
            subtasks: detail.subtasks,
            readOnly: detail.readOnly,
            canChange: state.canChangeSubtasks,
            members: state.members,
            defaultAssignee: state.members
                .where((m) => m.user.id == task.assigneeId)
                .firstOrNull,
            nameOf: (id) => id == me?.id ? 'Me' : state.userOf(id)?.name,
            userOf: state.userOf,
            meId: me?.id,
            onTick: onTickSubtask,
            onAdd: onAddSubtask,
            onEdit: onEditSubtask,
            onDelete: onDeleteSubtask,
            onOpen: onOpenSubtask,
          ),
        ],
      ],
    );
  }
}

/// `section ! sub-tasks`: "n of m" with a bar, one row per sub-task, then
/// "+ Add sub-task". A row's box works only when the sub-task needs no
/// proof and no review (0028); tapping the row opens its own detail.
class _Subtasks extends StatefulWidget {
  const _Subtasks({
    required this.subtasks,
    required this.readOnly,
    required this.canChange,
    required this.members,
    required this.defaultAssignee,
    required this.nameOf,
    required this.userOf,
    required this.meId,
    required this.onTick,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    required this.onOpen,
  });

  final List<Task> subtasks;
  final bool readOnly;

  /// Add, edit and delete: the parent's editors (0028).
  final bool canChange;
  final List<Member> members;

  /// The new row starts with the parent's assignee, as the server does.
  final Member? defaultAssignee;
  final String? Function(int? id) nameOf;
  final User? Function(int? id) userOf;
  final int? meId;
  final ValueChanged<Task> onTick;
  final void Function(String name, Member? assignee) onAdd;
  final void Function(Task sub, String name, Member? assignee) onEdit;
  final ValueChanged<Task> onDelete;
  final ValueChanged<Task> onOpen;

  @override
  State<_Subtasks> createState() => _SubtasksState();
}

class _SubtasksState extends State<_Subtasks> {
  bool _adding = false;

  /// The sub-task whose row is the edit input, if any.
  int? _editing;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final subs = widget.subtasks;
    final done = subs.where((s) => s.status == TaskStatus.done).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'SUB TASKS',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.5,
                color: c.textMuted,
              ),
            ),
            const Spacer(),
            if (subs.isNotEmpty)
              Text(
                '$done of ${subs.length}',
                style: TextStyle(fontSize: 12, color: c.textMuted),
              ),
          ],
        ),
        if (subs.isNotEmpty) ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: done / subs.length,
              minHeight: 4,
              color: c.actionPrimary,
              backgroundColor: c.surfaceRaised,
            ),
          ),
          const SizedBox(height: 4),
        ],
        for (final s in subs)
          if (_editing == s.id)
            SubtaskInput(
              key: ValueKey('subtask-edit-${s.id}'),
              members: widget.members,
              meId: widget.meId,
              initial: s.name,
              assignee: widget.members
                  .where((m) => m.user.id == s.assigneeId)
                  .firstOrNull,
              onDone: (name, who) {
                widget.onEdit(s, name, who);
                setState(() => _editing = null);
              },
              onCancel: () => setState(() => _editing = null),
            )
          else if (widget.canChange)
            SwipeActions(
              onEdit: () => setState(() => _editing = s.id),
              onDelete: () => widget.onDelete(s),
              child: _row(c, s),
            )
          else
            _row(c, s),
        if (widget.canChange)
          if (_adding)
            SubtaskInput(
              members: widget.members,
              meId: widget.meId,
              assignee: widget.defaultAssignee,
              onDone: (name, who) {
                widget.onAdd(name, who);
                setState(() => _adding = false);
              },
              onCancel: () => setState(() => _adding = false),
            )
          else
            TextButton(
              onPressed: () => setState(() => _adding = true),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                foregroundColor: c.tintBlueText,
                textStyle: const TextStyle(fontSize: 13),
              ),
              child: const Text('+ Add sub-task'),
            ),
      ],
    );
  }

  Widget _row(AppColors c, Task s) {
    final done = s.status == TaskStatus.done;
    final tickable = !widget.readOnly && canTickSubtask(s);
    final user = widget.userOf(s.assigneeId);
    return InkWell(
      key: ValueKey('subtask-${s.id}'),
      onTap: () => widget.onOpen(s),
      child: SizedBox(
        height: 36,
        child: Row(
          children: [
            TaskCheckbox(
              status: s.status,
              label: s.name,
              onTap: tickable ? () => widget.onTick(s) : null,
            ),
            Expanded(
              child: Text(
                s.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  color: done ? c.textSubtle : c.textStrong,
                  decoration: done ? TextDecoration.lineThrough : null,
                ),
              ),
            ),
            if (s.assigneeId != null) ...[
              UserAvatar(user, mine: s.assigneeId == widget.meId),
              const SizedBox(width: 6),
              // A long name ("Rangga Aditya…") is cut, not the row.
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: Text(
                  widget.nameOf(s.assigneeId) ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, color: c.textStrong),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A status's tint in the stepper and the card (`task ! status-card`).
typedef _Tone = ({Color bg, Color border, Color text, Color solid});

_Tone _tone(AppColors c, TaskStatus s) => switch (s) {
  // ponytail: the buttons' solid fills are the frame's; there is no token
  // for slate, orange or emerald solids yet.
  TaskStatus.todo || TaskStatus.waiting => (
    bg: c.tintSlateBg,
    border: c.tintSlateBorder,
    text: c.tintSlateText,
    solid: const Color(0xFF64748B),
  ),
  TaskStatus.inProgress => (
    bg: c.tintBlueBg,
    border: c.tintBlueBorder,
    text: c.tintBlueText,
    solid: c.actionPrimary,
  ),
  TaskStatus.review => (
    bg: c.tintOrangeBg,
    border: c.tintOrangeBorder,
    text: c.tintOrangeText,
    solid: const Color(0xFFF97316),
  ),
  TaskStatus.done => (
    bg: c.tintEmeraldBg,
    border: c.tintEmeraldBorder,
    text: c.tintEmeraldText,
    solid: const Color(0xFF10B981),
  ),
};

/// The steps a task goes through: personal tasks have no review (0004).
List<TaskStatus> stepsFor(Task t) => t.personal
    ? const [TaskStatus.todo, TaskStatus.inProgress, TaskStatus.done]
    : const [
        TaskStatus.waiting,
        TaskStatus.inProgress,
        TaskStatus.review,
        TaskStatus.done,
      ];

/// The stepper at the task's status, then the button for the status and
/// viewer. Submit proof and Mark done wait while a sub-task is open.
class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.task,
    required this.action,
    required this.gated,
    required this.uploading,
    required this.subtasks,
    required this.onStartWorking,
    required this.onMarkDone,
    required this.onSubmitProof,
    required this.onApprove,
    required this.onReject,
  });

  final Task task;
  final DetailAction action;
  final bool gated;
  final bool uploading;
  final List<Task> subtasks;
  final VoidCallback onStartWorking;
  final VoidCallback onMarkDone;
  final VoidCallback onSubmitProof;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final tone = _tone(c, task.status);
    final waitsOnSubtasks =
        gated &&
        (action == DetailAction.markDone || action == DetailAction.submitProof);
    final done = subtasks.where((s) => s.status == TaskStatus.done).length;

    Widget button(String label, VoidCallback? onTap, {IconData? icon}) =>
        FilledButton.icon(
          onPressed: onTap,
          icon: icon == null ? null : Icon(icon, size: 18),
          label: Text(label),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(44),
            shape: const StadiumBorder(),
            backgroundColor: tone.solid,
            foregroundColor: c.textOnColor,
            disabledBackgroundColor: tone.solid.withValues(alpha: 0.4),
            disabledForegroundColor: c.textOnColor.withValues(alpha: 0.6),
            textStyle: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
        );

    final Widget? bar = switch (action) {
      DetailAction.startWorking => button('Start Working', onStartWorking),
      DetailAction.markDone => button(
        'Mark done',
        waitsOnSubtasks ? null : onMarkDone,
        icon: Icons.check,
      ),
      DetailAction.submitProof => button(
        uploading ? 'Sending proof…' : 'Submit proof',
        waitsOnSubtasks || uploading ? null : onSubmitProof,
        icon: Icons.upload_file_outlined,
      ),
      DetailAction.waitingForReview => button('Waiting for review', null),
      DetailAction.review => Row(
        spacing: 8,
        children: [
          OutlinedButton(
            onPressed: onReject,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 44),
              shape: const StadiumBorder(),
              foregroundColor: tone.text,
              side: BorderSide(color: tone.border),
            ),
            child: const Text('Reject'),
          ),
          Expanded(child: button('Approve', onApprove, icon: Icons.check)),
        ],
      ),
      DetailAction.done || DetailAction.none => null,
    };

    return Container(
      key: const Key('status-card'),
      margin: const EdgeInsets.fromLTRB(15, 0, 15, 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tone.bg,
        border: Border.all(color: tone.border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        spacing: 10,
        children: [
          _Stepper(task: task),
          if (waitsOnSubtasks)
            Text(
              '$done of ${subtasks.length} sub-tasks done',
              style: TextStyle(fontSize: 12, color: tone.text),
            ),
          ?bar,
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.task});

  final Task task;

  static String _label(TaskStatus s) => switch (s) {
    TaskStatus.todo => 'To Do',
    TaskStatus.waiting => 'Waiting',
    TaskStatus.inProgress => 'In Progress',
    TaskStatus.review => 'Review',
    TaskStatus.done => 'Done',
  };

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final steps = stepsFor(task);
    final at = steps.indexOf(task.status);
    final current = _tone(c, task.status);
    final children = <Widget>[];
    for (var i = 0; i < steps.length; i++) {
      final own = _tone(c, steps[i]);
      final past = i < at;
      final here = i == at;
      if (i > 0) {
        children.add(
          Expanded(
            child: Container(
              height: 2,
              margin: const EdgeInsets.fromLTRB(4, 6, 4, 0),
              color: i <= at ? current.text : c.textFaint,
            ),
          ),
        );
      }
      children.add(
        Column(
          key: ValueKey('step-${steps[i].name}'),
          spacing: 6,
          children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: past
                    ? current.text
                    : here
                    ? own.bg
                    : own.border,
                border: here ? Border.all(color: own.text, width: 3) : null,
              ),
            ),
            Text(
              _label(steps[i]),
              style: TextStyle(
                fontSize: 11,
                fontWeight: here ? FontWeight.w500 : FontWeight.w400,
                color: past ? current.text : own.text,
              ),
            ),
          ],
        ),
      );
    }
    return Semantics(
      key: ValueKey('stepper-${task.status.name}'),
      label: 'Status: ${_label(task.status)}',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    Widget box(double w, double h) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SkeletonBox(width: w, height: h),
    );
    return ListView(
      key: const Key('task-detail-skeleton'),
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(15, 4, 15, 0),
      children: [
        Align(alignment: Alignment.centerLeft, child: box(240, 28)),
        Align(alignment: Alignment.centerLeft, child: box(120, 16)),
        Align(alignment: Alignment.centerLeft, child: box(200, 32)),
        box(double.infinity, 48),
        for (var i = 0; i < 3; i++) box(double.infinity, 20),
      ],
    );
  }
}
