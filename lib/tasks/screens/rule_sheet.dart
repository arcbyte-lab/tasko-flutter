import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../models.dart';
import '../recurring_rules.dart';
import '../task_rules.dart';
import '../widgets/pickers.dart';

/// What the rule sheet picked: the rule, its time ("HH:MM"), and for a
/// monthly rule made from the create sheet, the day of the month.
typedef RuleChoice = ({Repeat rule, String time, int? day});

/// The rule sheet (F8, frames `recurring ! detail ! edit ! rule-sheet` and
/// `home ! create-task-sheet ! recurring-clicked ! recurring-menu-sheet !
/// weekly / monthly`): every N units, the weekdays (weekly) or the day
/// (monthly, when [day] is given), the time, the end, and the sentence.
/// Null on Cancel.
Future<RuleChoice?> showRuleSheet(
  BuildContext context, {
  required Repeat rule,
  required String time,
  int? day,
}) => showModalBottomSheet<RuleChoice>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: sheetFill(context),
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
  ),
  builder: (_) => RuleSheet(rule: rule, time: time, day: day),
);

enum _Ends { never, on, after }

class RuleSheet extends StatefulWidget {
  const RuleSheet({
    super.key,
    required this.rule,
    required this.time,
    this.day,
  });

  final Repeat rule;
  final String time;
  final int? day;

  @override
  State<RuleSheet> createState() => _RuleSheetState();
}

class _RuleSheetState extends State<RuleSheet> {
  late final _every = TextEditingController(text: '${widget.rule.every}');
  late final _count = TextEditingController(text: '${widget.rule.count ?? 10}');
  late final _day = TextEditingController(text: '${widget.day ?? 1}');
  late RepeatUnit _unit = widget.rule.unit;
  late final _weekdays = {...widget.rule.weekdays};
  late String _time = widget.time;
  late DateTime? _until = widget.rule.until;
  late _Ends _ends = widget.rule.count != null
      ? _Ends.after
      : widget.rule.until != null
      ? _Ends.on
      : _Ends.never;

  @override
  void dispose() {
    _every.dispose();
    _count.dispose();
    _day.dispose();
    super.dispose();
  }

  static int _number(TextEditingController c, int max) =>
      (int.tryParse(c.text) ?? 1).clamp(1, max);

  /// What the fields say now. "On" with no date picked means never; a week
  /// with no day picked keeps the first one it had.
  Repeat get _rule => Repeat(
    every: _number(_every, 999),
    unit: _unit,
    weekdays: _unit != RepeatUnit.week
        ? const []
        : _weekdays.isEmpty
        ? [widget.rule.weekdays.firstOrNull ?? DateTime.now().weekday]
        : (_weekdays.toList()..sort()),
    until: _ends == _Ends.on ? _until : null,
    count: _ends == _Ends.after ? _number(_count, 999) : null,
  );

  Future<void> _pickTime() async {
    final [h, m] = _time.split(':').map(int.parse).toList();
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: h, minute: m),
    );
    if (t == null) return;
    String two(int n) => n.toString().padLeft(2, '0');
    setState(() => _time = '${two(t.hour)}:${two(t.minute)}');
  }

  Future<void> _pickUntil() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _until ?? now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 10),
    );
    if (d == null) return;
    setState(() {
      _until = d;
      _ends = _Ends.on;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final label = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      color: c.textMuted,
    );
    final value = TextStyle(fontSize: 15, color: c.textDefault);
    Widget row(String name, Widget control) => SizedBox(
      height: 40,
      child: Row(
        children: [
          Expanded(child: Text(name, style: label)),
          control,
        ],
      ),
    );
    Widget radio(_Ends e, String name, [List<Widget> more = const []]) =>
        InkWell(
          onTap: () => setState(() => _ends = e),
          child: SizedBox(
            height: 40,
            child: Row(
              spacing: 12,
              children: [
                _Radio(on: _ends == e),
                Text(name, style: value),
                ...more,
              ],
            ),
          ),
        );
    final monthly = _unit == RepeatUnit.month && widget.day != null;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        15,
        0,
        15,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 16,
        children: [
          Text(
            'Recurring',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: c.textStrong,
            ),
          ),
          row(
            'Every',
            Row(
              spacing: 8,
              children: [
                _Box(
                  child: _NumberField(
                    _every,
                    tooltip: 'Every',
                    onChanged: () => setState(() {}),
                  ),
                ),
                _Box(
                  child: DropdownButton<RepeatUnit>(
                    value: _unit,
                    underline: const SizedBox.shrink(),
                    isDense: true,
                    style: value,
                    dropdownColor: c.surfaceRaised,
                    icon: Icon(Icons.expand_more, color: c.iconDefault),
                    items: [
                      for (final u in RepeatUnit.values)
                        DropdownMenuItem(
                          value: u,
                          child: Text(
                            '${u.name[0].toUpperCase()}${u.name.substring(1)}',
                          ),
                        ),
                    ],
                    onChanged: (u) => setState(() => _unit = u!),
                  ),
                ),
              ],
            ),
          ),
          if (_unit == RepeatUnit.week)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var d = 1; d <= 7; d++)
                  _DayToggle(
                    key: ValueKey('weekday-$d'),
                    day: d,
                    on: _weekdays.contains(d),
                    onTap: () => setState(
                      () => _weekdays.contains(d)
                          ? _weekdays.remove(d)
                          : _weekdays.add(d),
                    ),
                  ),
              ],
            ),
          if (monthly)
            row(
              'On day',
              _Box(
                child: _NumberField(
                  _day,
                  tooltip: 'On day',
                  onChanged: () => setState(() {}),
                ),
              ),
            ),
          row(
            'At',
            InkWell(
              onTap: _pickTime,
              child: _Box(child: Text(_time, style: value)),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Text('Ends', style: label),
              radio(_Ends.never, 'Never'),
              radio(_Ends.on, 'On', [
                InkWell(
                  onTap: _pickUntil,
                  child: _Box(
                    child: Text(
                      _until == null
                          ? 'Pick date'
                          : shortDate(_until!, DateTime.now()),
                      style: _until == null
                          ? value.copyWith(color: c.textSubtle)
                          : value,
                    ),
                  ),
                ),
              ]),
              radio(_Ends.after, 'After', [
                _Box(
                  child: _NumberField(
                    _count,
                    tooltip: 'After',
                    onChanged: () => setState(() => _ends = _Ends.after),
                  ),
                ),
                Text('Occurrences', style: value),
              ]),
            ],
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              spacing: 10,
              children: [
                Icon(Icons.repeat, size: 15, color: c.textMuted),
                Expanded(
                  child: Text(
                    ruleSentence(_rule, _time),
                    style: TextStyle(fontSize: 13, color: c.textMuted),
                  ),
                ),
              ],
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            spacing: 8,
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  'Cancel',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: c.textMuted,
                  ),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop<RuleChoice>(context, (
                  rule: _rule,
                  time: _time,
                  day: monthly ? _number(_day, 31) : null,
                )),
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
    );
  }
}

/// A 40-px field with a hairline border, as the frame draws each control.
class _Box extends StatelessWidget {
  const _Box({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    height: 40,
    padding: const EdgeInsets.symmetric(horizontal: 14),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      border: Border.all(color: AppColors.of(context).borderDefault),
      borderRadius: BorderRadius.circular(8),
    ),
    child: child,
  );
}

class _NumberField extends StatelessWidget {
  const _NumberField(
    this.controller, {
    required this.tooltip,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String tooltip;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 28,
    child: Semantics(
      label: tooltip,
      child: TextField(
        controller: controller,
        onChanged: (_) => onChanged(),
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(3),
        ],
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 15,
          color: AppColors.of(context).textDefault,
        ),
        decoration: const InputDecoration.collapsed(hintText: ''),
      ),
    ),
  );
}

/// One weekday, M to S: blue when on.
class _DayToggle extends StatelessWidget {
  const _DayToggle({
    super.key,
    required this.day,
    required this.on,
    required this.onTap,
  });

  final int day;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Semantics(
      button: true,
      selected: on,
      label: weekdayShort[day - 1],
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? c.actionPrimary : c.surfaceRaised,
            shape: BoxShape.circle,
          ),
          child: Text(
            'MTWTFSS'[day - 1],
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: on ? c.textOnColor : c.textDefault,
            ),
          ),
        ),
      ),
    );
  }
}

class _Radio extends StatelessWidget {
  const _Radio({required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      width: 18,
      height: 18,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: on ? c.actionPrimary : c.textSubtle,
          width: 1.5,
        ),
      ),
      child: on
          ? Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: c.actionPrimary,
                shape: BoxShape.circle,
              ),
            )
          : null,
    );
  }
}
