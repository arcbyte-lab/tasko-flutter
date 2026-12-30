import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../models.dart';
import '../task_rules.dart';

/// Home's calendar (frames `home ! default` and `home ! scrolled-down`):
/// "October 2026" and TODAY, the weekday letters, then the month, or only
/// [week] once the list scrolls (B38). A ring round a day has one arc per
/// kind of task due (0016, H12); today is filled blue. A horizontal swipe
/// moves a month, or a week when folded.
class HomeCalendar extends StatelessWidget {
  const HomeCalendar({
    super.key,
    required this.month,
    required this.week,
    required this.today,
    required this.taskDays,
    required this.selectedDay,
    required this.showsWeek,
    required this.onDayTap,
    required this.onMonthChange,
    required this.onWeekChange,
    required this.onToday,
  });

  /// The first of the month shown.
  final DateTime month;

  /// The Monday of the week shown when folded.
  final DateTime week;
  final DateTime today;

  /// Every task by due day, whatever its status.
  final Map<DateTime, List<Task>> taskDays;
  final DateTime? selectedDay;
  final bool showsWeek;
  final ValueChanged<DateTime> onDayTap;
  final ValueChanged<int> onMonthChange;
  final ValueChanged<int> onWeekChange;
  final VoidCallback onToday;

  static const _letters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    // A folded week is named by its Thursday's month, the one holding most
    // of its days (ISO 8601): Nov 30 – Dec 6 is December.
    final shown = showsWeek
        ? DateTime(week.year, week.month, week.day + 3)
        : month;
    final first = mondayOf(DateTime(month.year, month.month));
    final rows = showsWeek
        ? 1
        : ((DateTime(month.year, month.month + 1, 0).day +
                      DateTime(month.year, month.month).weekday -
                      1) /
                  7)
              .ceil();
    final start = showsWeek ? week : first;
    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v.abs() < 200) return;
        final step = v < 0 ? 1 : -1;
        showsWeek ? onWeekChange(step) : onMonthChange(step);
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 9),
        child: Column(
          children: [
            // Frame: 52 tall, the title 14 from the top.
            SizedBox(
              height: 52,
              child: Row(
                children: [
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${monthNames[shown.month - 1]} ',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: c.textStrong,
                            ),
                          ),
                          TextSpan(
                            text: '${shown.year}',
                            style: TextStyle(color: c.textMuted),
                          ),
                        ],
                      ),
                      style: const TextStyle(fontSize: 22),
                    ),
                  ),
                  TextButton(
                    onPressed: onToday,
                    child: Text(
                      'TODAY',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: c.tintBlueText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Row(
              children: [
                for (final l in _letters)
                  Expanded(
                    child: Center(
                      child: Text(
                        l,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: c.textMuted,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              alignment: Alignment.topCenter,
              child: Column(
                children: [
                  for (var r = 0; r < rows; r++)
                    Row(
                      children: [
                        for (var i = 0; i < 7; i++)
                          Expanded(
                            child: _day(
                              c,
                              DateTime(
                                start.year,
                                start.month,
                                start.day + r * 7 + i,
                              ),
                              shown,
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _day(AppColors c, DateTime date, DateTime shown) {
    final marks = dayMarks(taskDays[date] ?? const [], date, today);
    final isToday = date == today;
    final selected = selectedDay != null && isSameDay(date, selectedDay!);
    final outside = !showsWeek && date.month != shown.month;
    final weekend = date.weekday >= DateTime.saturday;
    final fill = isToday
        ? c.actionPrimary
        : selected
        ? c.surfaceRaised
        : null;
    final open = taskDays[date]?.length ?? 0;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Day ${date.day}${open == 0 ? '' : ', $open tasks'}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => onDayTap(date),
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          height: 44,
          child: Center(
            child: CustomPaint(
              foregroundPainter: DayRingPainter(marks),
              child: Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                // A filled day is 28 wide: a gap inside its ring, as drawn.
                decoration: ShapeDecoration(
                  color: fill,
                  shape: CircleBorder(
                    side: BorderSide(color: c.surfaceBase, width: 4),
                  ),
                ),
                child: Text(
                  '${date.day}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: isToday ? FontWeight.w500 : null,
                    color: isToday
                        ? c.textOnColor
                        : outside
                        ? c.textFaint
                        : weekend
                        ? c.textSubtle
                        : c.textStrong,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The ring round a day: one arc per kind of task, split evenly and drawn
/// clockwise from the top in [DayMark] order (hifi H12). No tasks, no ring.
class DayRingPainter extends CustomPainter {
  DayRingPainter(this.marks);

  final Set<DayMark> marks;

  static const _colors = {
    DayMark.overdue: Color(0xFFEF4444),
    DayMark.open: Color(0xFF3B82F6),
    DayMark.review: Color(0xFFF59E0B),
    DayMark.done: Color(0xFF10B981),
  };

  @override
  void paint(Canvas canvas, Size size) {
    if (marks.isEmpty) return;
    const width = 2.0;
    const pi = 3.141592653589793;
    final rect = (Offset.zero & size).deflate(width / 2);
    final kinds = [
      for (final m in DayMark.values)
        if (marks.contains(m)) m,
    ];
    final sweep = 2 * pi / kinds.length;
    for (var i = 0; i < kinds.length; i++) {
      canvas.drawArc(
        rect,
        -pi / 2 + i * sweep,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = _colors[kinds[i]]!,
      );
    }
  }

  @override
  bool shouldRepaint(DayRingPainter old) => !setEquals(old.marks, marks);
}
