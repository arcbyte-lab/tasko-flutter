import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/theme/app_colors.dart';
import '../../widgets/user_avatar.dart';
import '../models.dart';
import '../task_detail_cubit.dart';
import '../task_rules.dart';
import '../widgets/comment_composer.dart';
import '../widgets/comment_files.dart';
import '../widgets/pickers.dart';

/// Tapping the reviewer chip: everyone who may decide the task (0040).
Future<void> showReviewersSheet(
  BuildContext context,
  List<User> reviewers,
  int? meId,
  List<Member> members,
) => showPicker<void>(
  context,
  Builder(
    builder: (context) {
      final c = AppColors.of(context);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(15, 0, 15, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'REVIEWERS · ${reviewers.length}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.5,
                  color: c.textMuted,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Any of them can approve or decline it.',
                style: TextStyle(fontSize: 13, color: c.textSubtle),
              ),
              const SizedBox(height: 8),
              for (final u in reviewers)
                MemberRow(
                  user: u,
                  subtitle: memberRoleLabel(
                    members.where((m) => m.user.id == u.id).firstOrNull?.role ??
                        "",
                  ),
                  isMe: u.id == meId,
                ),
            ],
          ),
        ),
      );
    },
  ),
);

/// `home ! task-detail ! discussion`: the task's own comments, oldest first,
/// and a composer. The Discussion tab that lists every thread is F6.
Future<void> showTaskDiscussion(
  BuildContext context,
  TaskDetailCubit cubit,
  DateTime now, {
  required OpenImage onOpenImage,
}) => showPicker<void>(
  context,
  BlocProvider.value(
    value: cubit,
    child: TaskDiscussion(now: now, onOpenImage: onOpenImage),
  ),
);

class TaskDiscussion extends StatelessWidget {
  const TaskDiscussion({
    super.key,
    required this.now,
    required this.onOpenImage,
  });

  final DateTime now;
  final OpenImage onOpenImage;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final state = context.watch<TaskDetailCubit>().state;
    final comments = state.detail?.comments ?? const <Comment>[];
    final write = state.detail != null && !state.detail!.readOnly;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          15,
          0,
          15,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'DISCUSSION · ${comments.length}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.5,
                color: c.textMuted,
              ),
            ),
            const SizedBox(height: 16),
            Flexible(
              child: comments.isEmpty
                  ? Text(
                      'No comments yet.',
                      style: TextStyle(fontSize: 15, color: c.textSubtle),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: comments.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 14),
                      itemBuilder: (_, i) => _CommentRow(
                        comments[i],
                        now,
                        state.me?.id,
                        onOpenImage,
                      ),
                    ),
            ),
            if (write) ...[
              const SizedBox(height: 16),
              CommentComposer(
                onSend: context.read<TaskDetailCubit>().addComment,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CommentRow extends StatelessWidget {
  const _CommentRow(this.comment, this.now, this.meId, this.onOpenImage);

  final Comment comment;
  final DateTime now;
  final int? meId;
  final OpenImage onOpenImage;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        UserAvatar(comment.author, tone: AvatarTone.colorful),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Row(
                spacing: 6,
                children: [
                  Flexible(
                    child: Text(
                      comment.author.id == meId ? 'Me' : comment.author.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: c.textStrong,
                      ),
                    ),
                  ),
                  Text(
                    relativeTime(comment.createdAt, now),
                    style: TextStyle(fontSize: 12, color: c.textSubtle),
                  ),
                ],
              ),
              if (comment.body.isNotEmpty)
                Text(
                  comment.body,
                  style: TextStyle(fontSize: 15, color: c.textStrong),
                ),
              if (comment.files.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: CommentFiles(comment.files, onOpenImage: onOpenImage),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// `sub-task ! input` and `sub-task ! editing`: a name, the assignee picker
/// pill and a confirm button. [initial] and [assignee] fill it for an edit.
class SubtaskInput extends StatefulWidget {
  const SubtaskInput({
    super.key,
    required this.members,
    required this.meId,
    required this.onDone,
    required this.onCancel,
    this.initial = '',
    this.assignee,
  });

  final List<Member> members;
  final int? meId;
  final String initial;
  final Member? assignee;
  final void Function(String name, Member? assignee) onDone;
  final VoidCallback onCancel;

  @override
  State<SubtaskInput> createState() => _SubtaskInputState();
}

class _SubtaskInputState extends State<SubtaskInput> {
  late final _field = TextEditingController(text: widget.initial);
  late Member? _assignee = widget.assignee;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final m = await showPicker<Member>(
      context,
      AssigneePicker(members: widget.members, initial: _assignee),
    );
    if (m != null) setState(() => _assignee = m);
  }

  void _done() => widget.onDone(_field.text, _assignee);

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final who = _assignee == null
        ? 'Assignee'
        : _assignee!.user.id == widget.meId
        ? 'Me'
        : _assignee!.user.name;
    return Container(
      key: const Key('subtask-input'),
      height: 44,
      padding: const EdgeInsets.fromLTRB(30, 0, 6, 0),
      decoration: BoxDecoration(
        color: c.surfaceRaised,
        border: Border.all(color: c.actionPrimary),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        spacing: 4,
        children: [
          Expanded(
            child: TextField(
              controller: _field,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _done(),
              onTapOutside: (_) {
                if (_field.text.trim().isEmpty) widget.onCancel();
              },
              style: TextStyle(fontSize: 15, color: c.textStrong),
              decoration: InputDecoration.collapsed(
                hintText: 'Sub-task',
                hintStyle: TextStyle(color: c.textSubtle),
              ),
            ),
          ),
          if (widget.members.isNotEmpty)
            Material(
              color: c.borderDefault,
              borderRadius: BorderRadius.circular(8),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: _pick,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 3, 4, 3),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      UserAvatar(
                        _assignee?.user,
                        size: 20,
                        mine: _assignee?.user.id == widget.meId,
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 72),
                        child: Text(
                          who,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, color: c.textStrong),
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
              ),
            ),
          IconButton.filled(
            tooltip: 'Save sub-task',
            onPressed: _done,
            style: IconButton.styleFrom(
              backgroundColor: c.actionPrimary,
              foregroundColor: c.textOnColor,
              fixedSize: const Size(32, 32),
              minimumSize: const Size(32, 32),
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            icon: const Icon(Icons.check, size: 20),
          ),
        ],
      ),
    );
  }
}

/// `sub-task ! swiped`: a swipe left shows edit and delete in place of the
/// assignee; a swipe right or an action hides them again.
class SwipeActions extends StatefulWidget {
  const SwipeActions({
    super.key,
    required this.child,
    required this.onEdit,
    required this.onDelete,
  });

  final Widget child;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  State<SwipeActions> createState() => _SwipeActionsState();
}

class _SwipeActionsState extends State<SwipeActions> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    Widget action(String tip, IconData icon, Color bg, VoidCallback onTap) =>
        Tooltip(
          message: tip,
          child: Material(
            color: bg,
            child: InkWell(
              onTap: () {
                setState(() => _open = false);
                onTap();
              },
              child: SizedBox(
                width: 56,
                height: 44,
                child: Icon(icon, size: 22, color: c.textOnColor),
              ),
            ),
          ),
        );
    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v < -100 && !_open) setState(() => _open = true);
        if (v > 100 && _open) setState(() => _open = false);
      },
      child: Row(
        children: [
          Expanded(child: widget.child),
          if (_open) ...[
            action(
              'Edit sub-task',
              Icons.edit_outlined,
              c.borderDefault,
              widget.onEdit,
            ),
            action(
              'Delete sub-task',
              Icons.delete_outline,
              c.actionDanger,
              widget.onDelete,
            ),
          ],
        ],
      ),
    );
  }
}
