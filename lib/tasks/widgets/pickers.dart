import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../models.dart';
import '../task_rules.dart';
import '../../widgets/pill_button.dart';
import '../../widgets/user_avatar.dart';
import 'task_badges.dart';
import 'team_widgets.dart';

/// Opens [child] as a second sheet over the create sheet. Resolves to the
/// value passed to [PickerFrame.onDone], or null on cancel.
Future<T?> showPicker<T>(BuildContext context, Widget child) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      // Keeps a tall sheet (keyboard up) clear of the status bar.
      useSafeArea: true,
      backgroundColor: sheetFill(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        side: BorderSide(color: _c(context).borderDefault),
      ),
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 10, bottom: 14),
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: _c(context).textFaint,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Flexible(child: child),
        ],
      ),
    );

/// A picker sheet (v2 frames `… ! … -sheet`): its label, the body, then
/// Cancel and Done.
class PickerFrame extends StatelessWidget {
  const PickerFrame({
    super.key,
    required this.label,
    required this.child,
    required this.onDone,
  });

  final String label;
  final Widget child;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          15,
          0,
          15,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.5,
                color: c.textMuted,
              ),
            ),
            const SizedBox(height: 8),
            Flexible(child: child),
            const SizedBox(height: 16),
            PillButtons(
              onCancel: () => Navigator.pop(context),
              label: 'Done',
              onPressed: onDone,
            ),
          ],
        ),
      ),
    );
  }
}

/// Which tab a task created from "my tasks" goes in: the workspaces, then
/// the projects, under their labels (decision 0017).
class TabPicker extends StatefulWidget {
  const TabPicker({super.key, required this.tabs, required this.initial});

  final List<TaskTab> tabs;
  final TaskTab initial;

  @override
  State<TabPicker> createState() => _TabPickerState();
}

class _TabPickerState extends State<TabPicker> {
  late TaskTab _value = widget.initial;

  @override
  Widget build(BuildContext context) {
    Widget row(TaskTab t) => InkWell(
      onTap: () => setState(() => _value = t),
      child: Container(
        height: 46,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: _c(context).borderDefault)),
        ),
        child: Row(
          children: [
            Expanded(child: Text(t.name, style: TextStyle(fontSize: 15))),
            Radio<TaskTab>(value: t),
          ],
        ),
      ),
    );
    Widget label(String text) => Padding(
      padding: EdgeInsets.only(top: 12, bottom: 4),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.5,
          color: _c(context).textMuted,
        ),
      ),
    );
    final projects = widget.tabs.where((t) => t.kind == TabKind.project);
    return PickerFrame(
      label: 'CREATE IN',
      onDone: () => Navigator.pop(context, _value),
      child: RadioGroup<TaskTab>(
        groupValue: _value,
        onChanged: (v) => setState(() => _value = v!),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              label('WORKSPACES'),
              for (final t in widget.tabs)
                if (t.kind != TabKind.project) row(t),
              if (projects.isNotEmpty) ...[
                label('PROJECTS'),
                ...projects.map(row),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 1 to 4 rising bars; urgent is red, the rest primary.
class PriorityBars extends StatelessWidget {
  const PriorityBars(this.priority, {super.key});

  final Priority priority;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    // Frame `priority-bars ! …`: lit bars in the level's tint text, the
    // rest in its tint border.
    final (fill, unlit) = switch (priority) {
      Priority.low => (c.tintBlueText, c.tintBlueBorder),
      Priority.medium => (c.tintAmberText, c.tintAmberBorder),
      Priority.high => (c.tintRedText, c.tintRedBorder),
      Priority.urgent => (c.tintRoseText, c.tintRoseBorder),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < 4; i++)
          Container(
            width: 3,
            height: 4.0 + i * 3,
            margin: const EdgeInsets.only(right: 2),
            decoration: BoxDecoration(
              color: i <= priority.index ? fill : unlit,
              borderRadius: BorderRadius.circular(1),
            ),
          ),
      ],
    );
  }
}

class PriorityPicker extends StatefulWidget {
  const PriorityPicker({super.key, required this.initial});

  final Priority initial;

  @override
  State<PriorityPicker> createState() => _PriorityPickerState();
}

class _PriorityPickerState extends State<PriorityPicker> {
  late Priority _value = widget.initial;

  @override
  Widget build(BuildContext context) => PickerFrame(
    label: 'PRIORITY',
    onDone: () => Navigator.pop(context, _value),
    child: RadioGroup<Priority>(
      groupValue: _value,
      onChanged: (v) => setState(() => _value = v!),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final p in Priority.values)
            InkWell(
              onTap: () => setState(() => _value = p),
              child: SizedBox(
                height: 47,
                child: Row(
                  children: [
                    PriorityBars(p),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        PriorityBadge.label(p),
                        style: const TextStyle(fontSize: 15),
                      ),
                    ),
                    Radio<Priority>(value: p),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// PROOF TYPE (frame `… ! paperclip-clicked ! proof-type-sheet`, 0030):
/// File, Image or URL link, each with a radio; tapping the chosen one again
/// clears it, so the
/// task needs no proof. Resolves to a record, so "none" differs from
/// Cancel.
class ProofPicker extends StatefulWidget {
  const ProofPicker({super.key, required this.initial});

  final ProofKind? initial;

  @override
  State<ProofPicker> createState() => _ProofPickerState();
}

class _ProofPickerState extends State<ProofPicker> {
  late ProofKind? _value = widget.initial;

  static const _options = [
    (ProofKind.file, 'File', Icons.insert_drive_file_outlined),
    (ProofKind.image, 'Image', Icons.image_outlined),
    (ProofKind.link, 'URL link', Icons.link),
  ];

  @override
  Widget build(BuildContext context) => PickerFrame(
    label: 'PROOF TYPE',
    onDone: () => Navigator.pop(context, (proof: _value)),
    child: RadioGroup<ProofKind>(
      groupValue: _value,
      onChanged: (v) => setState(() => _value = v),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (kind, label, icon) in _options)
            InkWell(
              onTap: () =>
                  setState(() => _value = _value == kind ? null : kind),
              child: SizedBox(
                height: 47,
                child: Row(
                  children: [
                    Icon(icon, size: 24, color: _c(context).iconDefault),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(label, style: const TextStyle(fontSize: 15)),
                    ),
                    // Frame `radio ! on / off`; tapping the chosen one clears it.
                    Radio<ProofKind>(value: kind, toggleable: true),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// A month grid and a time. A new date starts at 09:00 (as in Santian).
/// Without [withTime], a day only: a project's due date (owner, 2026-12-03).
class DueDatePicker extends StatefulWidget {
  const DueDatePicker({
    super.key,
    required this.initial,
    required this.today,
    this.withTime = true,
  });

  final DateTime? initial;
  final DateTime today;
  final bool withTime;

  @override
  State<DueDatePicker> createState() => _DueDatePickerState();
}

class _DueDatePickerState extends State<DueDatePicker> {
  late DateTime? _day = widget.initial;
  late TimeOfDay _time = widget.initial == null
      ? TimeOfDay(hour: 9, minute: 0)
      : TimeOfDay.fromDateTime(widget.initial!);
  late DateTime _month = DateTime(
    (widget.initial ?? widget.today).year,
    (widget.initial ?? widget.today).month,
  );

  @override
  Widget build(BuildContext context) {
    final leading = _month.weekday - 1;
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final rows = ((leading + days) / 7).ceil();
    final muted = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      color: _c(context).textMuted,
    );

    Widget cell(int index) {
      final day = index - leading + 1;
      if (day < 1 || day > days) return Expanded(child: SizedBox());
      final date = DateTime(_month.year, _month.month, day);
      final selected = _day != null && isSameDay(_day!, date);
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          label: 'Due $day',
          excludeSemantics: true,
          child: InkResponse(
            onTap: () => setState(() => _day = date),
            child: SizedBox(
              height: 40,
              child: Center(
                child: Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? _c(context).actionPrimary : null,
                    border: !selected && isSameDay(date, widget.today)
                        ? Border.all(color: _c(context).textStrong)
                        : null,
                  ),
                  child: Text(
                    '$day',
                    style: TextStyle(
                      fontSize: 15,
                      color: selected ? Colors.white : _c(context).textStrong,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return PickerFrame(
      label: 'DUE DATE',
      onDone: () {
        final d = _day;
        Navigator.pop(
          context,
          d == null
              ? null
              : widget.withTime
              ? DateTime(d.year, d.month, d.day, _time.hour, _time.minute)
              : DateTime(d.year, d.month, d.day),
        );
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Previous month',
                onPressed: () => setState(
                  () => _month = DateTime(_month.year, _month.month - 1),
                ),
                icon: Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  '${monthNames[_month.month - 1]} ${_month.year}',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15),
                ),
              ),
              IconButton(
                tooltip: 'Next month',
                onPressed: () => setState(
                  () => _month = DateTime(_month.year, _month.month + 1),
                ),
                icon: Icon(Icons.chevron_right),
              ),
            ],
          ),
          Row(
            children: [
              for (final d in ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
                Expanded(
                  child: Center(child: Text(d, style: muted)),
                ),
            ],
          ),
          SizedBox(height: 4),
          for (var r = 0; r < rows; r++)
            Row(children: [for (var c = 0; c < 7; c++) cell(r * 7 + c)]),
          if (widget.withTime) ...[
            SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: Text('Time', style: TextStyle(fontSize: 15))),
                OutlinedButton.icon(
                  onPressed: () async {
                    final t = await showTimePicker(
                      context: context,
                      initialTime: _time,
                    );
                    if (t != null) setState(() => _time = t);
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _c(context).textStrong,
                    side: BorderSide(color: _c(context).borderDefault),
                    shape: StadiumBorder(),
                  ),
                  icon: Icon(
                    Icons.schedule,
                    size: 18,
                    color: _c(context).textMuted,
                  ),
                  label: Text(formatTime(_time)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

String formatTime(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Search, then the members with the current user first, labelled "me".
class AssigneePicker extends StatefulWidget {
  const AssigneePicker({
    super.key,
    required this.members,
    required this.initial,
  });

  final List<Member> members;
  final Member? initial;

  @override
  State<AssigneePicker> createState() => _AssigneePickerState();
}

class _AssigneePickerState extends State<AssigneePicker> {
  late Member? _value = widget.initial;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final me = widget.members.firstOrNull;
    final shown = widget.members
        .where((m) => m.user.name.toLowerCase().contains(_query.toLowerCase()))
        .toList();
    return PickerFrame(
      label: 'ASSIGNEE',
      onDone: () => Navigator.pop(context, _value),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            onChanged: (v) => setState(() => _query = v),
            style: TextStyle(fontSize: 15),
            decoration: searchDecoration(context, 'Search members'),
          ),
          SizedBox(height: 8),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final m in shown)
                  MemberRow(
                    user: m.user,
                    subtitle: memberRoleLabel(m.role),
                    isMe: m == me,
                    selected: m.user.id == _value?.user.id,
                    onTap: () => setState(() => _value = m),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

InputDecoration searchDecoration(BuildContext context, String hint) =>
    InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: _c(context).textMuted),
      prefixIcon: Icon(Icons.search, color: _c(context).textMuted),
      isDense: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(100),
        borderSide: BorderSide(color: _c(context).borderDefault),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(100),
        borderSide: BorderSide(color: _c(context).borderDefault),
      ),
    );

/// Everyone active, searched on the server, for adding a project member
/// (arcbyte decision 0010). [exclude] are the current members. The pick joins
/// as Member unless its pill says PIC (`project ! team ! add-member`).
/// Resolves to the chosen person and their role.
class UserSearchPicker extends StatefulWidget {
  const UserSearchPicker({
    super.key,
    required this.search,
    required this.exclude,
  });

  final Future<List<User>> Function(String q) search;
  final Set<int> exclude;

  @override
  State<UserSearchPicker> createState() => _UserSearchPickerState();
}

class _UserSearchPickerState extends State<UserSearchPicker> {
  List<User>? _found;
  Member? _value;
  Timer? _debounce;
  var _latest = 0;

  @override
  void initState() {
    super.initState();
    _run('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  /// Only the newest query's answer is shown, whatever order they arrive in.
  Future<void> _run(String q) async {
    final mine = ++_latest;
    final users = await widget.search(q);
    if (!mounted || mine != _latest) return;
    setState(
      () => _found = [
        for (final u in users)
          if (!widget.exclude.contains(u.id)) u,
      ],
    );
  }

  @override
  Widget build(BuildContext context) => PickerFrame(
    label: 'ADD MEMBER',
    onDone: () => Navigator.pop(context, _value),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          autofocus: true,
          onChanged: (v) {
            _debounce?.cancel();
            _debounce = Timer(Duration(milliseconds: 300), () => _run(v));
          },
          style: TextStyle(fontSize: 15),
          decoration: searchDecoration(context, 'Search users'),
        ),
        SizedBox(height: 8),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final u in _found ?? <User>[])
                Builder(
                  builder: (context) {
                    final picked = u.id == _value?.user.id ? _value : null;
                    return TeamRow(
                      user: u,
                      subtitle: u.email ?? '',
                      isMe: false,
                      selected: picked != null,
                      onTap: () => setState(() => _value = Member(u, 'member')),
                      trailing: [
                        if (picked != null) ...[
                          PickedRolePill(
                            picked.role,
                            onRole: (r) =>
                                setState(() => _value = Member(u, r)),
                          ),
                          Icon(Icons.check, color: _c(context).tintBlueText),
                        ],
                      ],
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// An avatar, the name ("me" for the viewer), a subtitle, and a check when
/// [selected] or else [trailing].
class MemberRow extends StatelessWidget {
  const MemberRow({
    super.key,
    required this.user,
    required this.subtitle,
    required this.isMe,
    this.selected = false,
    this.onTap,
    this.trailing,
  });

  final User user;
  final String subtitle;
  final bool isMe;
  final bool selected;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? _c(context).tintBlueBg : Colors.transparent,
    borderRadius: BorderRadius.circular(6),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(
          children: [
            UserAvatar(user, mine: isMe, size: 32, label: isMe ? 'Me' : null),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(isMe ? 'Me' : user.name, style: TextStyle(fontSize: 15)),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: _c(context).textMuted,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check, color: _c(context).actionPrimary)
            else
              ?trailing,
          ],
        ),
      ),
    ),
  );
}

/// A member's role under their name, as the frames write it:
/// "Person-in-charge", "Member", "Admin".
String memberRoleLabel(String role) =>
    role.isEmpty ? role : role[0].toUpperCase() + role.substring(1);

AppColors _c(BuildContext context) => AppColors.of(context);

/// Every sheet's fill, as drawn.
Color sheetFill(BuildContext context) => _c(context).surfaceBase;
