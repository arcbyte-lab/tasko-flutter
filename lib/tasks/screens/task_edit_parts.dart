import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../widgets/chips.dart';
import '../../widgets/pill_button.dart';
import '../../widgets/user_avatar.dart';
import '../models.dart';
import '../task_detail_cubit.dart';
import '../task_rules.dart';
import '../widgets/pickers.dart';
import '../widgets/task_badges.dart';

/// What edit mode calls back with (`home ! task-detail ! edit`, 0018).
/// Pickers resolve here; nothing is sent until [onSave].
class EditCallbacks {
  const EditCallbacks({
    required this.onName,
    required this.onNote,
    required this.onPriority,
    required this.onDueDate,
    required this.onAssignee,
    required this.onProofRule,
    required this.onCancel,
    required this.onSave,
  });

  final ValueChanged<String> onName;
  final ValueChanged<String> onNote;
  final ValueChanged<Priority> onPriority;
  final ValueChanged<DateTime> onDueDate;
  final ValueChanged<Member> onAssignee;
  final ValueChanged<ProofKind?> onProofRule;
  final VoidCallback onCancel;
  final VoidCallback onSave;
}

/// A field in edit mode: grey, with no line round it.
InputDecoration editField(BuildContext context, String hint) {
  final c = AppColors.of(context);
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: c.surfaceRaised),
  );
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: c.textSubtle),
    filled: true,
    fillColor: c.surfaceRaised,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    border: border,
    enabledBorder: border,
  );
}

/// The detail in edit mode: the title and note as fields; priority, due
/// date, assignee and proof as pickers, each only for those who may change
/// it (0018, 0040). There is no reviewer to pick (0040).
class TaskEditBody extends StatefulWidget {
  const TaskEditBody({
    super.key,
    required this.state,
    required this.today,
    required this.edit,
    this.subtasks,
  });

  /// Shown under the fields, working as when reading; null for a sub-task.
  final Widget? subtasks;

  final TaskDetailState state;
  final DateTime today;
  final EditCallbacks edit;

  @override
  State<TaskEditBody> createState() => _TaskEditBodyState();
}

class _TaskEditBodyState extends State<TaskEditBody> {
  late final _name = TextEditingController(text: widget.state.draft!.name);
  late final _note = TextEditingController(
    text: widget.state.draft!.description ?? '',
  );

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final s = widget.state;
    final d = s.draft!;
    final detail = s.detail!;
    final me = s.me;
    final due = d.dueDate;
    final assignee = s.draftAssignee;

    Widget chevron() =>
        Icon(Icons.keyboard_arrow_down, size: 20, color: c.iconDefault);

    /// A meta chip that opens a picker, with the frame's chevron.
    Widget pickChip({
      required Key key,
      required Widget leading,
      required String label,
      required VoidCallback? onTap,
    }) => GestureDetector(
      key: key,
      onTap: onTap,
      child: MetaChip(leading: leading, label: label, opens: onTap != null),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(15, 14, 15, 24),
      children: [
        TextField(
          key: const Key('edit-title'),
          controller: _name,
          onChanged: widget.edit.onName,
          style: TextStyle(
            fontSize: 28,
            letterSpacing: -1,
            fontWeight: FontWeight.w500,
            color: c.textStrong,
          ),
          minLines: 1,
          maxLines: 3,
          decoration: editField(context, 'Title'),
        ),
        const SizedBox(height: 8),
        Row(
          spacing: 8,
          children: [
            if (d.code != null)
              Text(
                d.code!,
                style: TextStyle(
                  fontSize: 14,
                  letterSpacing: -1,
                  fontWeight: FontWeight.w500,
                  color: c.textStrong,
                ),
              ),
            if (detail.tab.kind != TabKind.private)
              Flexible(child: PlacePill(detail.tab)),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            GestureDetector(
              key: const Key('edit-priority'),
              onTap: () async {
                final v = await showPicker<Priority>(
                  context,
                  PriorityPicker(initial: d.priority),
                );
                if (v != null) widget.edit.onPriority(v);
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [PriorityBadge(d.priority), chevron()],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: GestureDetector(
                key: const Key('edit-due'),
                onTap: s.canEditDue
                    ? () async {
                        final v = await showPicker<DateTime>(
                          context,
                          DueDatePicker(
                            initial: due,
                            today: widget.today,
                            withTime: true,
                          ),
                        );
                        if (v != null) widget.edit.onDueDate(v);
                      }
                    : null,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: Text(
                        due == null
                            ? 'No due date'
                            : 'Due ${shortDate(due, widget.today)}, '
                                  '${formatTime(TimeOfDay.fromDateTime(due))}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: c.textMuted),
                      ),
                    ),
                    if (s.canEditDue) chevron(),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (!s.canEditDue && !d.personal) ...[
          const SizedBox(height: 6),
          Text(
            'Need more time? Ask for an extension.',
            textAlign: TextAlign.end,
            style: TextStyle(fontSize: 12, color: c.textSubtle),
          ),
        ],
        const SizedBox(height: 12),
        if (!d.personal)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              pickChip(
                key: const Key('edit-assignee'),
                leading: UserAvatar(assignee, mine: assignee?.id == me?.id),
                label: assignee == null
                    ? 'Nobody'
                    : assignee.id == me?.id
                    ? 'Me'
                    : assignee.name,
                onTap: s.canEditAssignee
                    ? () async {
                        final v = await showPicker<Member>(
                          context,
                          AssigneePicker(
                            members: s.members,
                            initial: s.members
                                .where((m) => m.user.id == d.assigneeId)
                                .firstOrNull,
                          ),
                        );
                        if (v != null) widget.edit.onAssignee(v);
                      }
                    : null,
              ),
              pickChip(
                key: const Key('edit-proof'),
                leading: Icon(
                  Icons.attach_file,
                  size: 16,
                  color: c.iconDefault,
                ),
                label: 'Proof: ${d.proofRule?.label ?? 'None'}',
                onTap: s.canEditProofRule
                    ? () async {
                        final v = await showPicker<({ProofKind? proof})>(
                          context,
                          ProofPicker(initial: d.proofRule),
                        );
                        if (v != null) widget.edit.onProofRule(v.proof);
                      }
                    : null,
              ),
            ],
          ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('edit-note'),
          controller: _note,
          onChanged: widget.edit.onNote,
          minLines: 3,
          maxLines: 8,
          style: TextStyle(fontSize: 15, color: c.textMuted),
          decoration: editField(context, 'Add note'),
        ),
        if (widget.subtasks case final subtasks?) ...[
          const SizedBox(height: 16),
          subtasks,
        ],
      ],
    );
  }
}

/// `edit ! actions`: Cancel and Save changes, in place of the status card.
class TaskEditBar extends StatelessWidget {
  const TaskEditBar({super.key, required this.onCancel, required this.onSave});

  final VoidCallback onCancel;

  /// Null while there is nothing to save.
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(15, 0, 15, 12),
    child: PillButtons(
      onCancel: onCancel,
      label: 'Save changes',
      onPressed: onSave,
    ),
  );
}
