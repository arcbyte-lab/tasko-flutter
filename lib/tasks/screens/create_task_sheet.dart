import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/theme/app_colors.dart';
import '../../core/toast.dart';
import '../../widgets/pill_button.dart';
import '../create_task_cubit.dart';
import '../models.dart';
import '../task_rules.dart';
import '../tasks_api.dart';
import '../widgets/pickers.dart';
import '../widgets/task_badges.dart';
import '../recurring_rules.dart';
import 'rule_sheet.dart';

/// Opens the create sheet for [tab]. Resolves to the new task, or null when
/// the sheet is dismissed. Given [tabs] (from "my tasks", decision 0017), a
/// chip lets the user pick which of them it goes in. Given a [repeat], it is
/// the create-recurring sheet (frame `recurring ! create-recurring-sheet`):
/// no calendar, and Done makes a recurring task.
Future<Task?> showCreateTaskSheet(
  BuildContext context, {
  required TasksApi api,
  required TaskTab tab,
  required DateTime today,
  List<TaskTab>? tabs,
  Repeat? repeat,
}) => showModalBottomSheet<Task>(
  context: context,
  isScrollControlled: true,
  // Keeps a tall sheet (keyboard up) clear of the status bar.
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: sheetFill(context),
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
  ),
  builder: (_) => BlocProvider(
    create: (_) => CreateTaskCubit(api, tab, repeat: repeat)..load(),
    child: _CreateTaskPanel(
      today: today,
      tabs: tabs,
      recurring: repeat != null,
    ),
  ),
);

/// Wires [CreateTaskForm] to the cubit and opens the pickers.
class _CreateTaskPanel extends StatelessWidget {
  const _CreateTaskPanel({
    required this.today,
    this.tabs,
    this.recurring = false,
  });

  final DateTime today;
  final List<TaskTab>? tabs;
  final bool recurring;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CreateTaskCubit>();
    return BlocBuilder<CreateTaskCubit, CreateTaskState>(
      builder: (context, state) => CreateTaskForm(
        state: state,
        today: today,
        isTeam: cubit.isTeam,
        recurring: recurring,
        // A division's leads make recurring tasks (0012, 0024).
        canRepeat: canManageRepeats(state.tab),
        onTab: tabs == null
            ? null
            : () async {
                final v = await showPicker<TaskTab>(
                  context,
                  TabPicker(tabs: tabs!, initial: cubit.tab),
                );
                if (v != null) cubit.setTab(v);
              },
        onName: cubit.setName,
        onNote: cubit.setNote,
        onDueDate: () async {
          final v = await showPicker<DateTime>(
            context,
            DueDatePicker(initial: state.dueDate, today: today),
          );
          if (v != null) cubit.setDueDate(v);
        },
        onPriority: () async {
          final v = await showPicker<Priority>(
            context,
            PriorityPicker(initial: state.priority),
          );
          if (v != null) cubit.setPriority(v);
        },
        onAssignee: () async {
          final v = await showPicker<Member>(
            context,
            AssigneePicker(members: state.members, initial: state.assignee),
          );
          if (v != null) cubit.setAssignee(v);
        },
        onRepeat: () async {
          // The rule starts from the due date, or today; its time and, for a
          // monthly rule, its day become the first task's date.
          final from = state.dueDate ?? today;
          final v = await showRuleSheet(
            context,
            rule: state.repeat ?? Repeat(weekdays: [from.weekday]),
            time: timeOf(state.dueDate),
            day: from.day,
          );
          if (v == null) return;
          cubit.setRepeat(v.rule);
          final [h, m] = v.time.split(':').map(int.parse).toList();
          final day = v.day == null ? from : nextDayOfMonth(v.day!, today);
          cubit.setDueDate(DateTime(day.year, day.month, day.day, h, m));
        },
        onProof: () async {
          final v = await showPicker<({ProofKind? proof})>(
            context,
            ProofPicker(initial: state.proofRule),
          );
          if (v != null) cubit.setProofRule(v.proof);
        },
        onDone: () async {
          if (state.repeat != null) {
            final made = await cubit.submitRecurring();
            if (!context.mounted) return;
            if (made != null) {
              Navigator.pop(context);
            } else if (cubit.state.failed) {
              showToast(
                context,
                cubit.state.refusal ?? "Couldn't create the recurring task",
              );
            }
            return;
          }
          final task = await cubit.submit();
          if (!context.mounted) return;
          if (task != null) {
            Navigator.pop(context, task);
          } else if (cubit.state.failed) {
            showToast(context, "Couldn't create the task");
          }
        },
      ),
    );
  }
}

/// The v2 create sheet (B43, frames `home ! create-task-sheet ! private /
/// division / project`): where it goes, the title and note, what is picked
/// so far, then the icon row and Done. Private gets the calendar and flag
/// only; a team task adds the assignee and proof; a division lead also gets
/// repeat (0012): with a rule, Done makes a recurring task (F8, 0024).
class CreateTaskForm extends StatelessWidget {
  const CreateTaskForm({
    super.key,
    required this.state,
    required this.today,
    required this.isTeam,
    this.recurring = false,
    this.canRepeat = false,
    this.onTab,
    required this.onName,
    required this.onNote,
    required this.onDueDate,
    required this.onPriority,
    required this.onAssignee,
    required this.onProof,
    this.onRepeat,
    required this.onDone,
  });

  final CreateTaskState state;
  final DateTime today;
  final bool isTeam;

  /// The create-recurring sheet: no calendar, "New recurring task".
  final bool recurring;
  final bool canRepeat;

  /// Picks the tab; null shows where it goes without a picker.
  final VoidCallback? onTab;
  final ValueChanged<String> onName;
  final ValueChanged<String> onNote;
  final VoidCallback onDueDate;
  final VoidCallback onPriority;
  final VoidCallback onAssignee;
  final VoidCallback onProof;
  final VoidCallback? onRepeat;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final due = state.dueDate;
    final assignee = state.assignee;
    final isMe = assignee != null && assignee == state.members.firstOrNull;
    final place = state.tab.kind == TabKind.private
        ? 'Private'
        : state.tab.name;
    // What is picked so far: the frame's icons carry no text.
    final picked = [
      if (due != null)
        '${shortDate(due, today)}, ${formatTime(TimeOfDay.fromDateTime(due))}',
      PriorityBadge.label(state.priority),
      if (isTeam && assignee != null) isMe ? 'Me' : assignee.user.name,
    ].join(' · ');

    Widget icon(
      IconData i,
      String tooltip,
      VoidCallback? onTap, {
      bool set = false,
    }) => IconButton(
      // Frame `create-task ! icons-row`: 20-px icons, 40 from one to the next.
      tooltip: tooltip,
      onPressed: onTap,
      style: IconButton.styleFrom(
        fixedSize: const Size(40, 44),
        minimumSize: Size.zero,
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: Icon(i, size: 20, color: set ? c.actionPrimary : c.iconDefault),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        15,
        0,
        15,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: onTab,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      place,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: c.tintBlueText),
                    ),
                  ),
                  if (onTab != null)
                    Icon(
                      Icons.expand_more,
                      size: 20,
                      color: c.actionPrimary,
                      semanticLabel: 'Choose where',
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              autofocus: true,
              onChanged: onName,
              textInputAction: TextInputAction.next,
              style: TextStyle(
                fontSize: 20,
                letterSpacing: -1,
                fontWeight: FontWeight.w600,
                color: c.textStrong,
              ),
              decoration: InputDecoration.collapsed(
                hintText: recurring ? 'New recurring task' : 'New task',
                hintStyle: TextStyle(color: c.textMuted),
              ),
            ),
            const SizedBox(height: 4),
            TextField(
              onChanged: onNote,
              minLines: 1,
              maxLines: 4,
              style: TextStyle(fontSize: 15, color: c.textDefault),
              decoration: InputDecoration.collapsed(
                hintText: 'Add note',
                hintStyle: TextStyle(color: c.textSubtle),
              ),
            ),
            const SizedBox(height: 12),
            // With a rule, the frame's blue line opens the rule sheet.
            if (state.repeat case final r?)
              InkWell(
                onTap: onRepeat,
                child: Text(
                  ruleSummary(r, timeOf(due), today),
                  style: TextStyle(fontSize: 13, color: c.tintBlueText),
                ),
              )
            else
              Text(picked, style: TextStyle(fontSize: 12, color: c.textMuted)),
            const SizedBox(height: 8),
            Row(
              children: [
                // Five icons (a lead's team task) shrink a little on a narrow
                // phone rather than overflow.
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    // The first icon starts at the margin.
                    child: Transform.translate(
                      offset: const Offset(-10, 0),
                      child: Row(
                        children: [
                          if (!recurring)
                            icon(
                              Icons.calendar_today_outlined,
                              'Due date',
                              onDueDate,
                              set: due != null,
                            ),
                          if (canRepeat)
                            icon(
                              Icons.repeat,
                              'Repeat',
                              onRepeat,
                              set: state.repeat != null,
                            ),
                          icon(
                            Icons.flag_outlined,
                            'Priority',
                            onPriority,
                            set: true,
                          ),
                          if (isTeam) ...[
                            icon(
                              Icons.person_outline,
                              'Assignee',
                              state.members.isEmpty ? null : onAssignee,
                              set: assignee != null,
                            ),
                            icon(Icons.attach_file, 'Proof', onProof),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 72,
                  height: 36,
                  child: PillButton(
                    'Done',
                    onPressed: state.canSubmit ? onDone : null,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
