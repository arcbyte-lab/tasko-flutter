import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/app_theme.dart';
import '../models.dart';
import '../task_rules.dart';
import '../../widgets/user_avatar.dart';
import 'pickers.dart' show PriorityBars;
import 'task_badges.dart';

/// The task row (tasko/0044, component `task-row ! state-first`): the status
/// icon, then two lines, the due date and the assignee's avatar. Line 1: the
/// title. Line 2: the priority's bars, where the task lives and its code
/// ("Tasko Web · TW-0042"). An overdue date is red. The icon is not a
/// checkbox: a task is moved on in Task Detail.
class TaskRow extends StatelessWidget {
  const TaskRow({
    super.key,
    required this.task,
    required this.now,
    required this.onTap,
    this.assignee,
    this.mine = false,
    this.tabName,
  });

  final Task task;
  final DateTime now;

  /// Opens Task Detail.
  final VoidCallback onTap;

  /// Whoever the task is assigned to, or the viewer for a personal task.
  /// Null when nobody.
  final User? assignee;

  /// [assignee] is the viewer: a solid blue avatar.
  final bool mine;

  /// Where the task lives: its division or project, before the code.
  final String? tabName;

  static Color priorityColor(
    Priority p, [
    AppPalette palette = AppPalette.light,
  ]) => switch (p) {
    Priority.urgent => V1Colors.destructive,
    Priority.high => palette.foreground,
    Priority.medium || Priority.low => palette.muted,
  };

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final done = task.status == TaskStatus.done;
    final overdue = isOverdue(task, now);
    final due = task.dueDate;
    // "Tasko Web · TW-0042": where the task lives, then its code.
    final placeText = [?tabName, ?task.code].join(' · ');

    return MergeSemantics(
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
          child: Row(
            spacing: 12,
            children: [
              StatusMark(task.status),
              Expanded(
                child: Column(
                  spacing: 4,
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      task.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        height: 19 / 15,
                        color: done ? c.textMuted : c.textDefault,
                      ),
                    ),
                    Row(
                      spacing: 6,
                      children: [
                        Semantics(
                          label:
                              '${PriorityBadge.label(task.priority)} priority',
                          child: PriorityBars(task.priority),
                        ),
                        if (placeText.isNotEmpty)
                          Expanded(
                            child: Text(
                              placeText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                height: 15 / 12,
                                color: c.textMuted,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (due != null)
                Text(
                  shortDate(due, now),
                  semanticsLabel:
                      '${overdue ? 'Overdue' : 'Due'} ${shortDate(due, now)}',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13,
                    height: 16 / 13,
                    color: overdue ? c.tintRedText : c.textMuted,
                  ),
                ),
              UserAvatar(assignee, mine: mine, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

/// A task's state as a 16 px icon (component `task-row ! status-mark`): a
/// dashed ring (waiting, and a personal task's to do), half full (in
/// progress), three quarters full (under review), a check on a disc (done).
/// Screen readers hear the status's name.
class StatusMark extends StatelessWidget {
  const StatusMark(this.status, {super.key});

  final TaskStatus status;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Semantics(
      label: StatusBadge.label(status),
      child: CustomPaint(
        size: const Size.square(16),
        painter: StatusMarkPainter(status, switch (status) {
          TaskStatus.todo || TaskStatus.waiting => c.tintSlateText,
          TaskStatus.inProgress => c.tintBlueText,
          TaskStatus.review => c.tintOrangeText,
          TaskStatus.done => c.tintEmeraldText,
        }, c.surfacePure),
      ),
    );
  }
}

class StatusMarkPainter extends CustomPainter {
  const StatusMarkPainter(this.status, this.color, this.check);

  final TaskStatus status;
  final Color color;

  /// The done disc's check.
  final Color check;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final fill = Paint()..color = color;
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    // A 14 px ring with its stroke inside, and an 8 px pie, from the top.
    final ring = Rect.fromCircle(center: center, radius: 6.25);
    void pie(double turns) => canvas.drawArc(
      Rect.fromCircle(center: center, radius: 4),
      -math.pi / 2,
      turns * 2 * math.pi,
      true,
      fill,
    );
    switch (status) {
      case TaskStatus.todo || TaskStatus.waiting:
        const step = 2 * math.pi / 11;
        for (var i = 0; i < 11; i++) {
          canvas.drawArc(
            ring,
            -math.pi / 2 + (i - 0.25) * step,
            step / 2,
            false,
            line,
          );
        }
      case TaskStatus.inProgress:
        canvas.drawOval(ring, line);
        pie(1 / 2);
      case TaskStatus.review:
        canvas.drawOval(ring, line);
        pie(3 / 4);
      case TaskStatus.done:
        canvas.drawCircle(center, 7, fill);
        canvas.drawPath(
          Path()
            ..moveTo(center.dx - 3, center.dy)
            ..relativeLineTo(2.2, 2.2)
            ..relativeLineTo(3.8, -4.2),
          line
            ..color = check
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
    }
  }

  @override
  bool shouldRepaint(StatusMarkPainter old) =>
      old.status != status || old.color != color || old.check != check;
}
