import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/theme/app_colors.dart';
import '../../core/toast.dart';
import '../../widgets/user_avatar.dart';
import '../create_project_cubit.dart';
import '../members_cubit.dart';
import '../models.dart';
import '../project_cubits.dart';
import '../task_rules.dart';
import '../tasks_api.dart';
import '../widgets/pickers.dart';
import '../widgets/task_badges.dart';
import '../widgets/team_widgets.dart';

/// A sheet over Home, as the create sheets open (v2 frames).
Future<T?> _sheet<T>(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: sheetFill(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: builder,
    );

/// The label over a sheet: "EDIT PROJECT", "TASKO WEB TEAM · 7".
class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w500,
      letterSpacing: 0.5,
      color: AppColors.of(context).textMuted,
    ),
  );
}

/// The title and description fields of the create and edit sheets
/// (`create-task ! title-note`).
class _TitleNote extends StatelessWidget {
  const _TitleNote({
    required this.name,
    required this.description,
    required this.onName,
    required this.onDescription,
    this.autofocus = false,
  });

  final TextEditingController name;
  final TextEditingController description;
  final ValueChanged<String> onName;
  final ValueChanged<String> onDescription;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('project-name'),
          controller: name,
          autofocus: autofocus,
          onChanged: onName,
          textInputAction: TextInputAction.next,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: c.textStrong,
          ),
          decoration: InputDecoration.collapsed(
            hintText: 'New project',
            hintStyle: TextStyle(color: c.textMuted),
          ),
        ),
        const SizedBox(height: 4),
        TextField(
          key: const Key('project-description'),
          controller: description,
          onChanged: onDescription,
          minLines: 1,
          maxLines: 4,
          style: TextStyle(fontSize: 15, color: c.textMuted),
          decoration: InputDecoration.collapsed(
            hintText: 'Add description',
            hintStyle: TextStyle(color: c.textSubtle),
          ),
        ),
      ],
    );
  }
}

/// `create-task ! toolbar`: the calendar and people icons, lit once set, a
/// line of what is picked (the icons carry no text), and the action.
class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.picked,
    required this.dueSet,
    required this.peopleSet,
    required this.onDueDate,
    required this.onPeople,
    required this.peopleTooltip,
    required this.action,
    required this.onAction,
  });

  final String picked;
  final bool dueSet;
  final bool peopleSet;
  final VoidCallback onDueDate;
  final VoidCallback? onPeople;
  final String peopleTooltip;
  final String action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    Widget icon(IconData i, String tooltip, VoidCallback? onTap, bool set) =>
        IconButton(
          tooltip: tooltip,
          onPressed: onTap,
          icon: Icon(i, size: 22, color: set ? c.actionPrimary : c.textMuted),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (picked.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(picked, style: TextStyle(fontSize: 12, color: c.textMuted)),
        ],
        const SizedBox(height: 8),
        Row(
          children: [
            icon(Icons.calendar_today_outlined, 'Due date', onDueDate, dueSet),
            icon(Icons.person_outline, peopleTooltip, onPeople, peopleSet),
            const Spacer(),
            TextButton(
              onPressed: onAction,
              child: Text(
                action,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: onAction == null ? c.textDisabled : c.tintBlueText,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

String _dueLine(DateTime? due, DateTime today) =>
    due == null ? '' : 'Due ${shortDate(due, today)}';

/// Create project (v2-B19, frame `home ! create-project-sheet`) on
/// [CreateProjectCubit] (v2-B16), in the lead's one division (0039).
/// Resolves to the new project's tab, or null when dismissed.
Future<TaskTab?> showCreateProjectSheet(
  BuildContext context, {
  required TasksApi api,
  required TaskTab division,
  required User me,
  required DateTime today,
}) => _sheet<TaskTab>(
  context,
  (sheet) => BlocProvider(
    create: (_) => CreateProjectCubit(
      api,
      divisionId: division.id,
      me: me,
      onCreated: (tab) => Navigator.pop(sheet, tab),
    ),
    child: CreateProjectForm(api: api, today: today, division: division.name),
  ),
);

class CreateProjectForm extends StatefulWidget {
  const CreateProjectForm({
    super.key,
    required this.api,
    required this.today,
    required this.division,
  });

  final TasksApi api;
  final DateTime today;

  /// The creator's division, under "Me" in the members sheet.
  final String division;

  @override
  State<CreateProjectForm> createState() => _CreateProjectFormState();
}

class _CreateProjectFormState extends State<CreateProjectForm> {
  final _name = TextEditingController();
  final _description = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CreateProjectCubit>();
    final s = context.watch<CreateProjectCubit>().state;
    final people = s.members.length;
    final picked = [
      _dueLine(s.dueDate, widget.today),
      if (people > 0) '$people member${people == 1 ? '' : 's'}',
    ].where((x) => x.isNotEmpty).join(' · ');
    return BlocListener<CreateProjectCubit, CreateProjectState>(
      listenWhen: (a, b) => !a.failed && b.failed,
      listener: (context, _) =>
          showToast(context, "Couldn't create the project"),
      child: _SheetBody(
        children: [
          _TitleNote(
            name: _name,
            description: _description,
            onName: cubit.nameChanged,
            onDescription: cubit.descriptionChanged,
            autofocus: true,
          ),
          _Toolbar(
            picked: picked,
            dueSet: s.dueDate != null,
            peopleSet: people > 0,
            onDueDate: () async {
              final v = await showPicker<DateTime>(
                context,
                DueDatePicker(
                  initial: s.dueDate,
                  today: widget.today,
                  withTime: false,
                ),
              );
              if (v != null) cubit.dueDateChanged(v);
            },
            peopleTooltip: 'Members',
            onPeople: () async {
              final picked = await showPicker<List<Member>>(
                context,
                ProjectMembersPicker(
                  me: cubit.me,
                  myDivision: widget.division,
                  picked: s.members,
                  search: widget.api.searchUsers,
                ),
              );
              if (picked != null) cubit.membersChanged(picked);
            },
            action: 'Done',
            onAction: s.canSave ? cubit.save : null,
          ),
        ],
      ),
    );
  }
}

/// The create and edit sheets' padding, clear of the keyboard.
class _SheetBody extends StatelessWidget {
  const _SheetBody({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      15,
      0,
      15,
      8 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

/// MEMBERS (frame `… ! user-clicked ! members-sheet`): the creator first,
/// Owner and locked (0023); then the picked, lit, each with a role pill;
/// then whoever the search finds. A tap picks or unpicks; picking starts as
/// Member. The role menu offers PIC, Member and Viewer: the creator owns a
/// new project and hands it over later from the team (v2-B16). Resolves to
/// the picks.
class ProjectMembersPicker extends StatefulWidget {
  const ProjectMembersPicker({
    super.key,
    required this.me,
    required this.myDivision,
    required this.picked,
    required this.search,
  });

  final User me;
  final String myDivision;
  final List<Member> picked;
  final Future<List<User>> Function(String q) search;

  @override
  State<ProjectMembersPicker> createState() => _ProjectMembersPickerState();
}

class _ProjectMembersPickerState extends State<ProjectMembersPicker> {
  late final _picked = [...widget.picked];
  List<User> _found = const [];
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

  Future<void> _run(String q) async {
    final mine = ++_latest;
    final users = await widget.search(q);
    if (mounted && mine == _latest) setState(() => _found = users);
  }

  void _toggle(User u) => setState(() {
    final i = _picked.indexWhere((m) => m.user.id == u.id);
    i >= 0 ? _picked.removeAt(i) : _picked.add(Member(u, 'member'));
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final ids = {for (final m in _picked) m.user.id};
    return PickerFrame(
      label: 'MEMBERS',
      onDone: () => Navigator.pop(context, _picked),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            onChanged: (v) {
              _debounce?.cancel();
              _debounce = Timer(
                const Duration(milliseconds: 300),
                () => _run(v),
              );
            },
            style: const TextStyle(fontSize: 15),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Search users',
              hintStyle: TextStyle(color: c.textSubtle),
              prefixIcon: Icon(Icons.search, color: c.textMuted),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: c.borderDefault),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: c.borderDefault),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                TeamRow(
                  user: widget.me,
                  subtitle: widget.myDivision,
                  isMe: true,
                  trailing: [
                    const RolePill('owner'),
                    Icon(Icons.lock_outline, size: 20, color: c.textMuted),
                  ],
                ),
                for (final m in _picked)
                  Builder(
                    builder: (row) => TeamRow(
                      user: m.user,
                      subtitle: m.division ?? m.user.email ?? '',
                      isMe: false,
                      selected: true,
                      onTap: () => _toggle(m.user),
                      trailing: [
                        Builder(
                          builder: (pill) => RolePill(
                            m.role,
                            onTap: () async {
                              final box = pill.findRenderObject()! as RenderBox;
                              final role = await showRoleMenu(
                                pill,
                                anchor:
                                    box.localToGlobal(Offset.zero) & box.size,
                                roles: const [
                                  'person-in-charge',
                                  'member',
                                  'viewer',
                                ],
                                current: m.role,
                              );
                              if (role == null) return;
                              setState(() {
                                final i = _picked.indexOf(m);
                                _picked[i] = Member(
                                  m.user,
                                  role,
                                  division: m.division,
                                );
                              });
                            },
                          ),
                        ),
                        Icon(Icons.check, color: c.actionPrimary),
                      ],
                    ),
                  ),
                for (final u in _found)
                  if (u.id != widget.me.id && !ids.contains(u.id))
                    TeamRow(
                      user: u,
                      subtitle: u.email ?? '',
                      isMe: false,
                      onTap: () => _toggle(u),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Edit project (v2-B19, frame `home ! edit-project-sheet`) on
/// [EditProjectCubit] (v2-B17): the name, the description, the due date
/// (a day), and the people icon opens the team. Resolves to the saved Info,
/// or null when dismissed.
Future<ProjectInfo?> showEditProjectSheet(
  BuildContext context, {
  required TasksApi api,
  required TaskTab project,
  required ProjectInfo info,
  required DateTime today,
  required VoidCallback onTeam,
}) => _sheet<ProjectInfo>(
  context,
  (sheet) => BlocProvider(
    create: (_) => EditProjectCubit(
      api,
      project,
      info,
      onSaved: (saved) => Navigator.pop(sheet, saved),
    ),
    child: EditProjectForm(info: info, today: today, onTeam: onTeam),
  ),
);

class EditProjectForm extends StatefulWidget {
  const EditProjectForm({
    super.key,
    required this.info,
    required this.today,
    required this.onTeam,
  });

  final ProjectInfo info;
  final DateTime today;
  final VoidCallback onTeam;

  @override
  State<EditProjectForm> createState() => _EditProjectFormState();
}

class _EditProjectFormState extends State<EditProjectForm> {
  late final _name = TextEditingController(text: widget.info.name);
  late final _description = TextEditingController(
    text: widget.info.description ?? '',
  );

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<EditProjectCubit>();
    final s = context.watch<EditProjectCubit>().state;
    final people = widget.info.memberCount;
    return BlocListener<EditProjectCubit, ProjectFormState>(
      listenWhen: (a, b) => !a.failed && b.failed,
      listener: (context, _) => showToast(context, "Couldn't save the project"),
      child: _SheetBody(
        children: [
          const _Label('EDIT PROJECT'),
          const SizedBox(height: 16),
          _TitleNote(
            name: _name,
            description: _description,
            onName: cubit.nameChanged,
            onDescription: cubit.descriptionChanged,
          ),
          _Toolbar(
            picked: [
              _dueLine(s.dueDate, widget.today),
              '$people member${people == 1 ? '' : 's'}',
            ].where((x) => x.isNotEmpty).join(' · '),
            dueSet: s.dueDate != null,
            peopleSet: true,
            onDueDate: () async {
              final v = await showPicker<DateTime>(
                context,
                DueDatePicker(
                  initial: s.dueDate,
                  today: widget.today,
                  withTime: false,
                ),
              );
              if (v != null) cubit.dueDateChanged(v);
            },
            peopleTooltip: 'Team',
            onPeople: widget.onTeam,
            action: 'Save',
            onAction: cubit.canSave ? cubit.save : null,
          ),
        ],
      ),
    );
  }
}

/// What closing the team sheet means for Home.
enum TeamResult { done, left }

/// The team (v2-B19, frames `home ! project-on-hold ! team-sheet ! owner`,
/// `! plain-member`, `! add-member`, `! owner ! role-menu`) on
/// [MembersCubit] and the rules of v2-B18: an owner or PIC adds members and
/// changes roles through the pill's menu; Owner hands the project over;
/// the owner's row is locked; anyone else may Leave project.
Future<TeamResult?> showTeamSheet(
  BuildContext context, {
  required TasksApi api,
  required TaskTab project,
  required int meId,
}) => _sheet<TeamResult>(
  context,
  (_) => BlocProvider(
    create: (_) => MembersCubit(api, project)..load(),
    child: TeamSheet(meId: meId),
  ),
);

class TeamSheet extends StatelessWidget {
  const TeamSheet({super.key, required this.meId});

  final int meId;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final cubit = context.read<MembersCubit>();
    final members = context.watch<MembersCubit>().state;
    final myRole = members?.where((m) => m.user.id == meId).firstOrNull?.role;
    final manages = myRole == 'owner' || myRole == 'person-in-charge';

    /// Runs a change; the server's refusal toasts, the list stays as it was.
    Future<void> change(Future<void> Function() call) async {
      try {
        await call();
      } catch (_) {
        if (context.mounted) showToast(context, "Couldn't change the team");
      }
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 0, 15, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: _Label(
                    '${cubit.tab.name.toUpperCase()} TEAM'
                    '${members == null ? '' : ' · ${members.length}'}',
                  ),
                ),
                if (manages)
                  TextButton(
                    onPressed: () async {
                      final user = await showPicker<User>(
                        context,
                        UserSearchPicker(
                          search: cubit.search,
                          exclude: {...?members?.map((m) => m.user.id)},
                        ),
                      );
                      if (user != null) await change(() => cubit.add(user));
                    },
                    child: Text(
                      'Add member',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: c.tintBlueText,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Flexible(
              child: members == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      shrinkWrap: true,
                      children: [
                        for (final m in members)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: _MemberRow(
                              member: m,
                              meId: meId,
                              myRole: myRole,
                              onRole: (role) => change(
                                () => role == removeFromTeam
                                    ? cubit.remove(m)
                                    : cubit.setRole(m, role),
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (canLeaveTeam(myRole))
                  TextButton(
                    onPressed: () async {
                      final me = members!.firstWhere((m) => m.user.id == meId);
                      try {
                        await cubit.leave(me);
                        if (context.mounted) {
                          Navigator.pop(context, TeamResult.left);
                        }
                      } catch (_) {
                        if (context.mounted) {
                          showToast(context, "Couldn't leave the project");
                        }
                      }
                    },
                    child: Text(
                      'Leave project',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: c.actionDanger,
                      ),
                    ),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(context, TeamResult.done),
                  child: Text(
                    'Done',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: c.tintBlueText,
                    ),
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

/// One member: their division under the name, the role pill (with a menu
/// when the viewer may change it), and a lock on the owner's row.
class _MemberRow extends StatelessWidget {
  const _MemberRow({
    required this.member,
    required this.meId,
    required this.myRole,
    required this.onRole,
  });

  final Member member;
  final int meId;
  final String? myRole;
  final ValueChanged<String> onRole;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final roles = teamRolesFor(myRole, member);
    final removable = canRemoveFromTeam(myRole, member, meId);
    return TeamRow(
      user: member.user,
      subtitle: member.division ?? '',
      isMe: member.user.id == meId,
      trailing: [
        Builder(
          builder: (pill) => RolePill(
            member.role,
            onTap: roles.isEmpty
                ? null
                : () async {
                    final box = pill.findRenderObject()! as RenderBox;
                    final picked = await showRoleMenu(
                      pill,
                      anchor: box.localToGlobal(Offset.zero) & box.size,
                      roles: roles,
                      current: member.role,
                      canRemove: removable,
                    );
                    if (picked != null && picked != member.role) {
                      onRole(picked);
                    }
                  },
          ),
        ),
        if (member.role == 'owner')
          Icon(
            Icons.lock_outline,
            size: 20,
            color: c.textMuted,
            semanticLabel: 'Locked',
          ),
      ],
    );
  }
}

/// A project's status as a badge, in the task badges' colours.
Widget projectStatusBadge(ProjectStatus s) => switch (s) {
  ProjectStatus.planning => const StatusBadge(
    TaskStatus.waiting,
    text: 'Planning',
  ),
  ProjectStatus.inProgress => const StatusBadge(TaskStatus.inProgress),
  ProjectStatus.completed => const StatusBadge(
    TaskStatus.done,
    text: 'Completed',
  ),
  ProjectStatus.cancelled => const StatusBadge(
    TaskStatus.waiting,
    text: 'Cancelled',
  ),
  ProjectStatus.archived => const StatusBadge(
    TaskStatus.waiting,
    text: 'Archived',
  ),
};

/// "Oct 30 · 23 days left", "Oct 30 · due today", "Oct 3 · 4 days overdue".
String dueSummary(DateTime due, DateTime today) {
  final days = dateOnly(due).difference(dateOnly(today)).inDays;
  final when = switch (days) {
    0 => 'due today',
    1 => '1 day left',
    -1 => '1 day overdue',
    > 1 => '$days days left',
    _ => '${-days} days overdue',
  };
  return '${shortDate(due, today)} · $when';
}

/// Project info (v2-B20, frame `home ! project-on-hold ! info-sheet`): the
/// name and status, the description, progress over top-level live tasks
/// (owner, 2026-12-03), the counts by status, due and division, then who
/// runs it; "n members" opens the team.
Future<void> showProjectInfoSheet(
  BuildContext context, {
  required ProjectInfo info,
  required DateTime today,
  required int meId,
  required VoidCallback onTeam,
}) => _sheet<void>(
  context,
  (_) => ProjectInfoSheet(info: info, today: today, meId: meId, onTeam: onTeam),
);

class ProjectInfoSheet extends StatelessWidget {
  const ProjectInfoSheet({
    super.key,
    required this.info,
    required this.today,
    required this.meId,
    required this.onTeam,
  });

  final ProjectInfo info;
  final DateTime today;
  final int meId;
  final VoidCallback onTeam;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final muted = TextStyle(fontSize: 15, color: c.textMuted);
    final strong = TextStyle(fontSize: 15, color: c.textDefault);
    final share = info.total == 0 ? 0.0 : info.done / info.total;
    Widget row(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Text(label, style: muted),
          const SizedBox(width: 12),
          Expanded(
            child: Text(value, textAlign: TextAlign.end, style: strong),
          ),
        ],
      ),
    );
    Widget chip(Widget child, {VoidCallback? onTap}) => Material(
      color: c.surfaceRaised,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 10, 4),
          child: child,
        ),
      ),
    );
    Widget person(String role, User u) => chip(
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          UserAvatar(u, mine: u.id == meId, size: 22),
          const SizedBox(width: 6),
          Text(
            '$role · ${u.id == meId ? 'Me' : u.name}',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: c.textDefault,
            ),
          ),
        ],
      ),
    );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 0, 15, 8),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Label('PROJECT INFO'),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      info.name,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: c.textStrong,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  projectStatusBadge(info.status),
                ],
              ),
              if (info.description case final d?) ...[
                const SizedBox(height: 6),
                Text(d, style: muted),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Text('Progress', style: muted),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      textAlign: TextAlign.end,
                      info.total == 0
                          ? 'No tasks yet'
                          : '${info.done} of ${info.total} tasks · '
                                '${(share * 100).round()}%',
                      style: strong,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: share,
                  minHeight: 6,
                  color: c.actionPrimary,
                  backgroundColor: c.surfaceRaised,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 6,
                runSpacing: 10,
                children: [
                  for (final s in [
                    TaskStatus.waiting,
                    TaskStatus.inProgress,
                    TaskStatus.review,
                    TaskStatus.done,
                  ])
                    StatusBadge(
                      s,
                      text: '${StatusBadge.label(s)} ${info.counts[s] ?? 0}',
                    ),
                ],
              ),
              const SizedBox(height: 6),
              row(
                'Due',
                info.dueDate == null
                    ? 'No due date'
                    : dueSummary(info.dueDate!, today),
              ),
              row('Division', info.divisionName),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (info.owner case final o?) person('Owner', o),
                  if (info.personInCharge case final p?) person('PIC', p),
                  chip(
                    Padding(
                      padding: const EdgeInsets.fromLTRB(6, 4, 0, 4),
                      child: Text(
                        '${info.memberCount} member${info.memberCount == 1 ? '' : 's'}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: c.tintBlueText,
                        ),
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(context);
                      onTeam();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    'Done',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: c.tintBlueText,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Duplicate project (v2-B20, frames `home ! project-on-hold !
/// clone-project-sheet` and its copy modes) on [DuplicateProjectCubit]
/// (v2-B17, 0029): the copy's name and description, COPY with its three
/// choices, a due date (a day), and Duplicate. Resolves to the copy's tab.
Future<TaskTab?> showDuplicateProjectSheet(
  BuildContext context, {
  required TasksApi api,
  required TaskTab project,
  required DateTime today,
}) => _sheet<TaskTab>(
  context,
  (sheet) => BlocProvider(
    create: (_) => DuplicateProjectCubit(
      api,
      project,
      onCreated: (copy) => Navigator.pop(sheet, copy),
    ),
    child: DuplicateProjectForm(today: today),
  ),
);

class DuplicateProjectForm extends StatefulWidget {
  const DuplicateProjectForm({super.key, required this.today});

  final DateTime today;

  @override
  State<DuplicateProjectForm> createState() => _DuplicateProjectFormState();
}

class _DuplicateProjectFormState extends State<DuplicateProjectForm> {
  late final _name = TextEditingController(
    text: context.read<DuplicateProjectCubit>().state.name,
  );
  final _description = TextEditingController();

  static const _modes = [
    (CopyMode.tasks, 'Tasks only'),
    (CopyMode.team, 'Tasks and team'),
    (CopyMode.assignees, 'Tasks, team and assignees'),
  ];

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final cubit = context.read<DuplicateProjectCubit>();
    final s = context.watch<DuplicateProjectCubit>().state;
    return BlocListener<DuplicateProjectCubit, ProjectFormState>(
      listenWhen: (a, b) => !a.failed && b.failed,
      listener: (context, _) =>
          showToast(context, "Couldn't duplicate the project"),
      child: _SheetBody(
        children: [
          const _Label('DUPLICATE PROJECT'),
          const SizedBox(height: 16),
          _TitleNote(
            name: _name,
            description: _description,
            onName: cubit.nameChanged,
            onDescription: cubit.descriptionChanged,
          ),
          const SizedBox(height: 16),
          const _Label('COPY'),
          RadioGroup<CopyMode>(
            groupValue: s.copy,
            onChanged: (m) => cubit.copyChanged(m!),
            child: Column(
              children: [
                for (final (mode, label) in _modes)
                  InkWell(
                    onTap: () => cubit.copyChanged(mode),
                    child: SizedBox(
                      height: 47,
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              label,
                              style: TextStyle(
                                fontSize: 15,
                                color: c.textDefault,
                              ),
                            ),
                          ),
                          Radio<CopyMode>(
                            value: mode,
                            activeColor: c.actionPrimary,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          _Toolbar(
            picked: _dueLine(s.dueDate, widget.today),
            dueSet: s.dueDate != null,
            peopleSet: s.copy != CopyMode.tasks,
            onDueDate: () async {
              final v = await showPicker<DateTime>(
                context,
                DueDatePicker(
                  initial: s.dueDate,
                  today: widget.today,
                  withTime: false,
                ),
              );
              if (v != null) cubit.dueDateChanged(v);
            },
            peopleTooltip: 'Team comes along',
            onPeople: null,
            action: 'Duplicate',
            onAction: cubit.canSave ? cubit.save : null,
          ),
        ],
      ),
    );
  }
}

/// Cancel project (v2-B20, frame `home ! project-on-hold !
/// cancel-project-sheet`, 0029): what happens, then Keep project or Cancel
/// project. Resolves to true when confirmed.
Future<bool> showCancelProjectSheet(
  BuildContext context, {
  required ProjectInfo info,
}) async =>
    await _sheet<bool>(context, (_) => CancelProjectSheet(info: info)) ?? false;

class CancelProjectSheet extends StatelessWidget {
  const CancelProjectSheet({super.key, required this.info});

  final ProjectInfo info;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final open = info.total - info.done;
    Widget action(String label, Color color, bool value) => TextButton(
      onPressed: () => Navigator.pop(context, value),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: color,
        ),
      ),
    );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 0, 15, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Label('CANCEL PROJECT'),
            const SizedBox(height: 16),
            Text(
              'Cancel “${info.name}”?',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                color: c.textStrong,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'It moves to Cancelled with $open task${open == 1 ? '' : 's'} '
              'still open. The team keeps read access.',
              style: TextStyle(fontSize: 15, color: c.textMuted),
            ),
            const SizedBox(height: 16),
            // Wraps rather than overflow with large text.
            Wrap(
              alignment: WrapAlignment.end,
              children: [
                action('Keep project', c.textMuted, false),
                action('Cancel project', c.actionDanger, true),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
