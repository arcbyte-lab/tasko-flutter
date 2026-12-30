import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../tasks/models.dart';

/// A task's box on the v2 tokens (v2-B5): ticked when done, a dash while in
/// review (it waits on the reviewer), empty otherwise. A null [onTap]
/// disables it, as for a sub-task that needs proof (0028).
class TaskCheckbox extends StatelessWidget {
  const TaskCheckbox({
    super.key,
    required this.status,
    required this.onTap,
    required this.label,
  });

  final TaskStatus status;
  final VoidCallback? onTap;

  /// What a screen reader says: the task's name.
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final review = status == TaskStatus.review;
    return Semantics(
      checked: status == TaskStatus.done,
      enabled: onTap != null && !review,
      label: label,
      child: Checkbox(
        value: review ? null : status == TaskStatus.done,
        tristate: review,
        onChanged: onTap == null || review ? null : (_) => onTap!(),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        activeColor: c.actionPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        side: BorderSide(color: c.textSubtle, width: 1.5),
      ),
    );
  }
}
