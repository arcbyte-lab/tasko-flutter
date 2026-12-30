import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/toast.dart';
import '../../notifications/notifications_sheet.dart';
import '../home_cubit.dart';
import '../models.dart';
import '../tasks_api.dart';
import '../task_rules.dart';
import '../widgets/create_menu.dart';
import '../widgets/project_menu.dart';
import 'create_task_sheet.dart';
import 'home_view.dart';
import 'project_sheets.dart';
import 'share_sheet.dart';
import 'task_detail_page.dart';

/// The notifications over any tab. True when a project's row was tapped and
/// Home now shows that project.
Future<bool> openNotifications(BuildContext context) async {
  final cubit = context.read<HomeCubit>();
  final project = await showNotificationsSheet(context);
  // Someone may have added the viewer to a project (decision 0010).
  await cubit.reloadTabs();
  await cubit.reload();
  if (project == null) return false;
  final shown = await cubit.showProject(project);
  if (!shown && context.mounted) {
    showToast(context, 'You are no longer in that project');
  }
  return shown;
}

/// The create menu (B39), narrowed to what the viewer may do: New Project
/// for division leads only (0010), New Task, and New Recurring Task for
/// division leads (0012, 0024). Off Home, [onProject] runs once a project was
/// made, and [onCreated] once a task's sheet has closed.
List<CreateAction> createActions(
  BuildContext context,
  HomeState state, {
  VoidCallback? onProject,
  VoidCallback? onCreated,
}) {
  final cubit = context.read<HomeCubit>();
  final api = context.read<TasksApi>();
  final places = [
    for (final t in state.tabs)
      if (t.kind != TabKind.myTasks && t.kind != TabKind.allTasks) t,
  ];
  final leads = state.tabs.where(canCreateProject).toList();
  final active = state.activeTab;
  return [
    if (leads.isNotEmpty)
      (
        icon: Icons.grid_view_outlined,
        label: 'New Project',
        onTap: () async {
          final tab = await showCreateProjectSheet(
            context,
            api: api,
            division: leads.first,
            me: state.user!,
            today: state.today,
          );
          if (tab == null) return;
          await cubit.addTab(tab);
          onProject?.call();
        },
      ),
    (
      icon: Icons.add_box_outlined,
      label: 'New Task',
      onTap: () async {
        await showCreateTaskSheet(
          context,
          api: api,
          tab: active != null && places.contains(active)
              ? active
              : TaskTab.private,
          today: state.today,
          tabs: places,
        );
        onCreated?.call();
        await cubit.reload();
      },
    ),
    if (leads.isNotEmpty)
      (
        icon: Icons.repeat,
        label: 'New Recurring Task',
        onTap: () async {
          await showCreateTaskSheet(
            context,
            api: api,
            tab: leads.first,
            today: state.today,
            tabs: leads,
            repeat: Repeat(weekdays: [state.today.weekday]),
          );
          onCreated?.call();
          await cubit.reload();
        },
      ),
  ];
}

/// A held chip's menu (B40), narrowed by role (owner, 2026-12-03): Open info
/// and Open team for every member of a project, Share (v2-B51) and Edit for
/// its owner and person in charge, Duplicate for the division's leads and
/// Cancel for the owner (0029). A division's has only Share, for its leads.
/// No Gantt in v2 (0031). Each opens its v2 sheet (B19, B20).
Future<void> openChipMenu(
  BuildContext context,
  HomeState state,
  TaskTab project,
  Rect chip,
) {
  final cubit = context.read<HomeCubit>();
  final api = context.read<TasksApi>();
  final meId = state.user!.id;

  /// Info for a sheet; a failure toasts and resolves to null.
  Future<ProjectInfo?> info() async {
    try {
      return await api.projectInfo(project);
    } catch (_) {
      if (context.mounted) {
        showToast(
          context,
          "Couldn't load the project",
          error: true,
          up: aboveWorkbench,
        );
      }
      return null;
    }
  }

  return showProjectMenu(
    context,
    chip: chip,
    label: project.name,
    actions: [
      if (project.kind == TabKind.project) ...[
        (
          icon: Icons.info_outline,
          label: 'Open info',
          danger: false,
          onTap: () async {
            final i = await info();
            if (i == null || !context.mounted) return;
            await showProjectInfoSheet(
              context,
              info: i,
              today: state.today,
              meId: meId,
              onTeam: () => _openTeam(context, project, meId),
            );
          },
        ),
        (
          icon: Icons.group_outlined,
          label: 'Open team',
          danger: false,
          onTap: () => _openTeam(context, project, meId),
        ),
      ],
      if (canShare(project))
        (
          icon: Icons.share_outlined,
          label: 'Share',
          danger: false,
          onTap: () => showShareSheet(context, api: api, tab: project),
        ),
      if (canDuplicateProject(project, state.tabs))
        (
          icon: Icons.copy_outlined,
          label: 'Duplicate project',
          danger: false,
          onTap: () async {
            final copy = await showDuplicateProjectSheet(
              context,
              api: api,
              project: project,
              today: state.today,
            );
            // The copy's chip is selected (0029).
            if (copy != null) await cubit.addTab(copy);
          },
        ),
      if (canEditProject(project))
        (
          icon: Icons.edit_outlined,
          label: 'Edit project',
          danger: false,
          onTap: () async {
            final i = await info();
            if (i == null || !context.mounted) return;
            final saved = await showEditProjectSheet(
              context,
              api: api,
              project: project,
              info: i,
              today: state.today,
              onTeam: () => _openTeam(context, project, meId),
            );
            // A new name shows on the chip.
            if (saved != null) await cubit.reloadTabs();
          },
        ),
      if (canCancelProject(project))
        (
          icon: Icons.cancel_outlined,
          label: 'Cancel project',
          danger: true,
          onTap: () async {
            final i = await info();
            if (i == null || !context.mounted) return;
            if (!await showCancelProjectSheet(context, info: i)) return;
            try {
              // It leaves Home; Home moves off it if it was open.
              await cubit.cancelProject(project);
            } catch (_) {
              if (context.mounted) {
                showToast(
                  context,
                  "Couldn't cancel the project",
                  error: true,
                  up: aboveWorkbench,
                );
              }
            }
          },
        ),
    ],
  );
}

/// Opens Task Detail, then reloads the list.
Future<void> _openTask(BuildContext context, HomeState state, Task task) async {
  final cubit = context.read<HomeCubit>();
  await openTaskDetail(
    context,
    api: context.read<TasksApi>(),
    task: task,
    today: state.today,
    from: state.workspaceOpen ? 'MY WORKBENCH' : 'HOME',
  );
  await cubit.reload();
}

/// Connects [HomeView] (or [WorkbenchView], once opened) to [HomeCubit].
class HomePanel extends StatelessWidget {
  const HomePanel({super.key, this.keyboardOpen = false});

  final bool keyboardOpen;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<HomeCubit>();
    return BlocBuilder<HomeCubit, HomeState>(
      builder: (context, state) => state.workspaceOpen
          ? WorkbenchView(
              state: state,
              onBack: cubit.closeWorkspace,
              onSelectTab: cubit.selectTab,
              onToggleCompleted: cubit.toggleCompleted,
              onSearch: (q) => q.isEmpty ? cubit.stopSearch() : cubit.search(q),
              createActions: createActions(context, state),
              onHoldProject: (project, chip) =>
                  openChipMenu(context, state, project, chip),
              onNotifications: () => openNotifications(context),
              onOpen: (task) => _openTask(context, state, task),
            )
          : HomeView(
              state: state,
              keyboardOpen: keyboardOpen,
              onSelectTab: cubit.selectTab,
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
              onOpenWorkbench: cubit.openWorkspace,
              createActions: createActions(context, state),
              onHoldProject: (project, chip) =>
                  openChipMenu(context, state, project, chip),
              onNotifications: () => openNotifications(context),
              onOpen: (task) => _openTask(context, state, task),
            ),
    );
  }
}

/// The team sheet (v2-B19). Joined, left, re-roled or handed over: the tabs
/// and roles may differ after, so Home reloads them.
Future<void> _openTeam(BuildContext context, TaskTab project, int meId) async {
  final cubit = context.read<HomeCubit>();
  await showTeamSheet(
    context,
    api: context.read<TasksApi>(),
    project: project,
    meId: meId,
  );
  await cubit.reloadTabs();
}
