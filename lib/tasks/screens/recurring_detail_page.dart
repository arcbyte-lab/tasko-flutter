import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/theme/app_colors.dart';
import '../../core/toast.dart';
import '../../widgets/back_pill.dart';
import '../../widgets/chips.dart';
import '../../widgets/loading.dart';
import '../../widgets/round_button.dart';
import '../../widgets/user_avatar.dart';
import '../models.dart';
import '../recurring_cubits.dart';
import '../recurring_rules.dart';
import '../task_rules.dart';
import '../tasks_api.dart';
import '../widgets/pickers.dart';
import '../widgets/task_badges.dart';
import 'rule_sheet.dart';
import 'task_edit_parts.dart';
import 'task_detail_page.dart';
import 'task_sheets.dart';

/// Pushes one recurring task (F8, frame `recurring ! detail`), over the nav
/// bar. [place] is its division's name, for the "@tech" pill; [from] names
/// the screen it came from, for the back pill. Completes once it is closed,
/// so the caller can reload.
Future<void> openRecurringDetail(
  BuildContext context, {
  required TasksApi api,
  required int id,
  required String place,
  required DateTime today,
  String from = 'RECURRING',
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => BlocProvider(
      create: (_) => RecurringDetailCubit(api, id)..load(),
      child: RecurringDetailPage(
        api: api,
        place: place,
        today: today,
        from: from,
      ),
    ),
  ),
);

/// The detail, its "…" menu and delete confirm, and edit (frames `recurring
/// ! detail`, `! paused`, `! more-menu`, `! delete-confirm`, `! edit` and
/// its sheets). Only a lead sees Edit and the menu, which holds Pause or Start,
/// Stop recurring and Delete (0012, 0041).
class RecurringDetailPage extends StatefulWidget {
  const RecurringDetailPage({
    super.key,
    required this.api,
    required this.place,
    required this.today,
    this.from = 'RECURRING',
  });

  final TasksApi api;
  final String place;
  final DateTime today;
  final String from;

  @override
  State<RecurringDetailPage> createState() => _RecurringDetailPageState();
}

class _RecurringDetailPageState extends State<RecurringDetailPage> {
  /// Set while editing: the edit's fields.
  RecurringFormCubit? _form;

  @override
  void dispose() {
    _form?.close();
    super.dispose();
  }

  TaskTab get _division => TaskTab(
    TabKind.division,
    context.read<RecurringDetailCubit>().state.schedule!.divisionId,
    widget.place,
  );

  void _startEdit(RecurringTask s) => setState(
    () => _form = RecurringFormCubit(widget.api, _division, editing: s)..load(),
  );

  void _stopEdit() {
    _form?.close();
    setState(() => _form = null);
  }

  Future<void> _save() async {
    final saved = await _form!.save();
    if (!mounted) return;
    if (saved == null) {
      return showToast(
        context,
        _form!.state.refusal ?? "Couldn't save the changes",
        error: true,
        up: aboveButtons,
      );
    }
    _stopEdit();
    showToast(context, 'Changes saved');
    await context.read<RecurringDetailCubit>().load();
  }

  Future<void> _delete(RecurringDetailState state) async {
    final yes = await showRecurringDeleteConfirm(
      context,
      name: state.schedule!.name,
      message: state.deleteMessage,
    );
    if (yes && mounted) await context.read<RecurringDetailCubit>().delete();
  }

  Future<void> _stop(RecurringTask s) async {
    final yes = await showRecurringStopConfirm(context, s.name);
    if (yes && mounted) await context.read<RecurringDetailCubit>().stop();
  }

  /// Edit and "…", the same while editing.
  List<Widget> _actions(RecurringDetailState state, RecurringTask s) {
    final cubit = context.read<RecurringDetailCubit>();
    VoidCallback? idle(VoidCallback f) => state.busy ? null : f;
    return [
      if (state.canEdit)
        RoundButton(
          icon: Icons.edit_outlined,
          tooltip: _form == null ? 'Edit' : 'Stop editing',
          active: _form != null,
          onTap: _form == null ? () => _startEdit(s) : _stopEdit,
        ),
      if (state.canManage)
        MoreMenu([
          if (state.canPause)
            (
              icon: Icons.pause,
              label: 'Pause',
              danger: false,
              onTap: idle(cubit.pause),
            ),
          if (state.canStart)
            (
              icon: Icons.play_arrow,
              label: 'Start',
              danger: false,
              onTap: idle(cubit.start),
            ),
          if (state.canStop)
            (
              icon: Icons.cancel_outlined,
              label: 'Stop recurring',
              danger: false,
              onTap: idle(() => _stop(s)),
            ),
          (
            icon: Icons.delete_outline,
            label: 'Delete',
            danger: true,
            onTap: idle(() => _delete(state)),
          ),
        ]),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final cubit = context.read<RecurringDetailCubit>();
    return BlocConsumer<RecurringDetailCubit, RecurringDetailState>(
      listener: (context, state) {
        if (state.deleted) Navigator.pop(context);
        if (state.problem case final problem?) {
          showToast(
            context,
            problem,
            error: true,
            up: _form == null ? 0 : aboveButtons,
          );
        }
        // Stopped while it was being edited: nothing is left to change.
        if (_form != null && state.schedule != null && !state.canEdit) {
          _stopEdit();
        }
      },
      builder: (context, state) {
        final s = state.schedule;
        final form = _form;
        return Scaffold(
          backgroundColor: c.surfacePure,
          body: SafeArea(
            child: switch (s) {
              _ when state.failed => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _TopBar(
                    from: widget.from,
                    onBack: () => Navigator.pop(context),
                  ),
                  RetryBanner(
                    message: "Couldn't load the recurring task",
                    onRetry: cubit.retry,
                  ),
                ],
              ),
              null => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _TopBar(
                    from: widget.from,
                    onBack: () => Navigator.pop(context),
                  ),
                  const Padding(
                    padding: EdgeInsets.all(15),
                    child: Column(
                      spacing: 12,
                      children: [
                        SkeletonBox(height: 36),
                        SkeletonBox(height: 24),
                        SkeletonBox(height: 160),
                      ],
                    ),
                  ),
                ],
              ),
              final s when form != null => BlocProvider.value(
                value: form,
                child: _Edit(
                  schedule: s,
                  occurrences: state.detail!.occurrences,
                  place: widget.place,
                  today: widget.today,
                  from: widget.from,
                  actions: _actions(state, s),
                  onBack: () => Navigator.pop(context),
                  onCancel: _stopEdit,
                  onSave: _save,
                ),
              ),
              final s => _View(
                state: state,
                schedule: s,
                today: widget.today,
                place: widget.place,
                from: widget.from,
                onBack: () => Navigator.pop(context),
                actions: _actions(state, s),
                onOpen: (t) => openTaskDetail(
                  context,
                  api: widget.api,
                  task: t,
                  today: widget.today,
                  from: s.name.toUpperCase(),
                ).then((_) => cubit.load()),
              ),
            },
          ),
        );
      },
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.from,
    required this.onBack,
    this.actions = const [],
  });

  final String from;
  final VoidCallback onBack;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(15, 12, 15, 12),
    child: Row(
      spacing: 4,
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: BackPill(onBack, label: from),
          ),
        ),
        ...actions,
      ],
    ),
  );
}

/// The title, then the rule and the division's pill, which moves to the far
/// end in edit ([apart]).
class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.rule,
    required this.place,
    this.apart = false,
  });

  final Widget title;
  final Widget rule;
  final String place;
  final bool apart;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(15, 8, 15, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          title,
          Row(
            spacing: 8,
            mainAxisAlignment: apart
                ? MainAxisAlignment.spaceBetween
                : MainAxisAlignment.start,
            children: [
              Flexible(child: rule),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: ShapeDecoration(
                  shape: StadiumBorder(
                    side: BorderSide(color: c.borderDefault),
                  ),
                ),
                child: Text(
                  '@$place',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: c.textStrong,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

TextStyle _titleStyle(AppColors c) => TextStyle(
  fontSize: 28,
  fontWeight: FontWeight.w500,
  letterSpacing: -1,
  color: c.textStrong,
);

TextStyle _ruleStyle(Color color) => TextStyle(
  fontSize: 14,
  fontWeight: FontWeight.w500,
  letterSpacing: -0.5,
  color: color,
);

String _ruleLabel(RecurringTask s) => '${everyLabel(s.rule)} · ${s.dueTime}';

class _View extends StatelessWidget {
  const _View({
    required this.state,
    required this.schedule,
    required this.place,
    required this.today,
    required this.from,
    required this.actions,
    required this.onBack,
    required this.onOpen,
  });

  final RecurringDetailState state;
  final RecurringTask schedule;
  final String place;
  final DateTime today;
  final String from;
  final List<Widget> actions;
  final VoidCallback onBack;
  final ValueChanged<Task> onOpen;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final s = schedule;
    final paused = s.status == RecurringStatus.paused;
    final quiet = paused || s.status == RecurringStatus.ended;
    return ListView(
      children: [
        _TopBar(from: from, onBack: onBack, actions: actions),
        _Header(
          title: Text(s.name, style: _titleStyle(c)),
          rule: Text(_ruleLabel(s), style: _ruleStyle(c.textStrong)),
          place: place,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15),
          child: Row(
            spacing: 10,
            children: [
              PriorityBadge(s.priority),
              Expanded(
                child: Text(
                  detailLine(s, today),
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: quiet ? c.textMuted : c.tintBlueText,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(15, 16, 15, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 20,
            children: [
              _Chips(schedule: s),
              if (s.description case final d? when d.isNotEmpty)
                Text(d, style: TextStyle(fontSize: 15, color: c.textMuted)),
              _Occurrences(
                occurrences: state.detail!.occurrences,
                today: today,
                onOpen: onOpen,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Chips extends StatelessWidget {
  const _Chips({required this.schedule, this.onAssignee, this.onProof});

  final RecurringTask schedule;

  /// Edit only: each chip opens its sheet, with a chevron.
  final VoidCallback? onAssignee;
  final VoidCallback? onProof;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final s = schedule;
    Widget chip(Widget leading, String label, VoidCallback? onTap) =>
        onTap == null
        ? MetaChip(leading: leading, label: label)
        : InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(100),
            child: MetaChip(leading: leading, label: label, opens: true),
          );
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        chip(
          UserAvatar(
            s.assigneeId == null
                ? null
                : User(id: s.assigneeId!, name: s.assigneeName ?? '?'),
          ),
          s.assigneeName ?? 'Nobody',
          onAssignee,
        ),
        if (s.proofRule != null || onProof != null)
          chip(
            Icon(Icons.attach_file, size: 16, color: c.iconDefault),
            'Proof: ${s.proofRule?.label ?? 'None'}',
            onProof,
          ),
      ],
    );
  }
}

/// OCCURRENCES (frame `section ! sub-tasks`): each task's date and code, when
/// it was finished (red when late), and its status, newest first.
class _Occurrences extends StatelessWidget {
  const _Occurrences({
    required this.occurrences,
    required this.today,
    this.onOpen,
  });

  final List<Task> occurrences;
  final DateTime today;
  final ValueChanged<Task>? onOpen;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final muted = TextStyle(fontSize: 12, color: c.textMuted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'OCCURRENCES',
                style: muted.copyWith(
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            Text(
              '${occurrences.length} ${occurrences.length == 1 ? 'task' : 'tasks'}',
              style: muted,
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (occurrences.isEmpty)
          Text('No tasks yet', style: muted)
        else
          for (final t in occurrences)
            InkWell(
              onTap: onOpen == null ? null : () => onOpen!(t),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(
                            t.dueDate == null
                                ? 'No date'
                                : '${dayLabel(t.dueDate!, today)} · ${timeOf(t.dueDate)}',
                            style: TextStyle(
                              fontSize: 15,
                              color: c.textDefault,
                            ),
                          ),
                          Text(t.code ?? '', style: muted),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      spacing: 4,
                      children: [
                        if (t.completedAt case final done?)
                          Text(
                            '${shortDate(done, today)}, ${timeOf(done)}',
                            style: muted.copyWith(
                              color:
                                  t.dueDate != null && done.isAfter(t.dueDate!)
                                  ? c.tintRedText
                                  : c.textMuted,
                            ),
                          ),
                        StatusBadge(t.status),
                      ],
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

/// Opens a sheet from edit with no field focused before or after: a closing
/// sheet hands focus back to the last field a frame later, and with it the
/// keyboard (found in the F8 demo).
Future<T?> _noKeyboard<T>(Future<T?> Function() open) async {
  FocusManager.instance.primaryFocus?.unfocus();
  final v = await open();
  await WidgetsBinding.instance.endOfFrame;
  FocusManager.instance.primaryFocus?.unfocus();
  return v;
}

/// Edit (frame `recurring ! detail ! edit`): the name, the rule (the rule
/// sheet), priority, the assignee and proof sheets, the note; the change
/// applies from the next task, so the list fades. Cancel or Save changes.
class _Edit extends StatelessWidget {
  const _Edit({
    required this.schedule,
    required this.occurrences,
    required this.place,
    required this.today,
    required this.from,
    required this.actions,
    required this.onBack,
    required this.onCancel,
    required this.onSave,
  });

  final RecurringTask schedule;
  final List<Task> occurrences;
  final String place;
  final DateTime today;
  final String from;
  final List<Widget> actions;
  final VoidCallback onBack;
  final VoidCallback onCancel;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final form = context.read<RecurringFormCubit>();
    return BlocBuilder<RecurringFormCubit, RecurringFormState>(
      builder: (context, f) {
        final shown = RecurringTask(
          id: schedule.id,
          divisionId: schedule.divisionId,
          creatorId: schedule.creatorId,
          name: f.name,
          rule: f.rule,
          dueTime: f.dueTime,
          priority: f.priority,
          proofRule: f.proofRule,
          assigneeId: f.assigneeId,
          assigneeName:
              f.assignee?.user.name ??
              (f.assigneeId == schedule.assigneeId
                  ? schedule.assigneeName
                  : null),
          runCount: schedule.runCount,
          nextRunAt: schedule.nextRunAt,
          status: schedule.status,
        );
        return Column(
          children: [
            Expanded(
              child: ListView(
                children: [
                  _TopBar(from: from, onBack: onBack, actions: actions),
                  _Header(
                    apart: true,
                    title: TextFormField(
                      initialValue: schedule.name,
                      onChanged: form.setName,
                      style: _titleStyle(c),
                      decoration: editField(context, 'Title'),
                    ),
                    rule: InkWell(
                      onTap: () async {
                        final v = await _noKeyboard(
                          () => showRuleSheet(
                            context,
                            rule: f.rule,
                            time: f.dueTime,
                          ),
                        );
                        if (v == null) return;
                        form
                          ..setRule(v.rule)
                          ..setDueTime(v.time);
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              _ruleLabel(shown),
                              style: _ruleStyle(c.tintBlueText),
                            ),
                          ),
                          Icon(
                            Icons.keyboard_arrow_down,
                            size: 20,
                            color: c.iconDefault,
                          ),
                        ],
                      ),
                    ),
                    place: place,
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 15),
                    child: Row(
                      children: [
                        InkWell(
                          onTap: () async {
                            final p = await _noKeyboard(
                              () => showPicker<Priority>(
                                context,
                                PriorityPicker(initial: f.priority),
                              ),
                            );
                            if (p != null) form.setPriority(p);
                          },
                          child: Row(
                            children: [
                              PriorityBadge(f.priority),
                              Icon(
                                Icons.keyboard_arrow_down,
                                size: 20,
                                color: c.iconDefault,
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Text(
                            detailLine(shown, today),
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: c.tintBlueText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(15, 16, 15, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 20,
                      children: [
                        _Chips(
                          schedule: shown,
                          onAssignee: () async {
                            final m = await _noKeyboard(
                              () => showPicker<Member>(
                                context,
                                AssigneePicker(
                                  members: f.members,
                                  initial: f.assignee,
                                ),
                              ),
                            );
                            if (m != null) form.setAssignee(m.user.id);
                          },
                          onProof: () async {
                            final v = await _noKeyboard(
                              () => showPicker<({ProofKind? proof})>(
                                context,
                                ProofPicker(initial: f.proofRule),
                              ),
                            );
                            if (v != null) form.setProofRule(v.proof);
                          },
                        ),
                        TextFormField(
                          initialValue: schedule.description ?? '',
                          onChanged: form.setNote,
                          minLines: 2,
                          maxLines: 5,
                          style: TextStyle(fontSize: 15, color: c.textMuted),
                          decoration: editField(context, 'Add note'),
                        ),
                        Text(
                          'Changes apply from the next task. Tasks already '
                          'created keep their dates and details.',
                          style: TextStyle(fontSize: 13, color: c.textMuted),
                        ),
                        Opacity(
                          opacity: 0.45,
                          child: _Occurrences(
                            occurrences: occurrences,
                            today: today,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            TaskEditBar(onCancel: onCancel, onSave: f.canSave ? onSave : null),
          ],
        );
      },
    );
  }
}
