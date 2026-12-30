import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../widgets/pill_button.dart';
import '../models.dart';
import '../task_rules.dart';
import '../widgets/pickers.dart';
import '../widgets/task_badges.dart';

/// A v2 sheet: its label, the body, then its buttons, as the task detail
/// frames draw them.
class SheetFrame extends StatelessWidget {
  const SheetFrame({
    super.key,
    required this.label,
    required this.child,
    required this.actions,
  });

  final String label;
  final Widget child;
  final Widget actions;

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
            const SizedBox(height: 16),
            Flexible(child: child),
            const SizedBox(height: 16),
            actions,
          ],
        ),
      ),
    );
  }
}

String _when(DateTime d, DateTime today) =>
    '${shortDate(d, today)}, ${formatTime(TimeOfDay.fromDateTime(d))}';

/// A question before something goes: true on [action], false on [cancel].
Future<bool> confirmSheet(
  BuildContext context, {
  required String label,
  required String question,
  required String message,
  required String action,
  String cancel = 'Cancel',
  bool danger = true,
}) async =>
    await showPicker<bool>(
      context,
      Builder(
        builder: (context) {
          final c = AppColors.of(context);
          return SheetFrame(
            label: label,
            actions: PillButtons(
              onCancel: () => Navigator.pop(context, false),
              cancel: cancel,
              label: action,
              danger: danger,
              onPressed: () => Navigator.pop(context, true),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text(
                  question,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w500,
                    color: c.textStrong,
                  ),
                ),
                Text(
                  message,
                  style: TextStyle(fontSize: 15, color: c.textMuted),
                ),
              ],
            ),
          );
        },
      ),
    ) ??
    false;

/// `… ! archive-confirm` (0030).
Future<bool> showArchiveConfirm(
  BuildContext context, {
  required String name,
  required int subtasks,
}) => confirmSheet(
  context,
  label: 'ARCHIVE TASK',
  question: 'Archive “$name”?',
  message:
      'It leaves every list${switch (subtasks) {
        0 => '',
        1 => ', with its sub-task',
        _ => ', with its $subtasks sub-tasks',
      }}. Its proofs and discussion are kept.',
  action: 'Archive',
  danger: false,
);

/// `task ! sub-tasks ! delete-confirm` (v2-B49).
Future<bool> showSubtaskDeleteConfirm(BuildContext context, String name) =>
    confirmSheet(
      context,
      label: 'DELETE SUB-TASK',
      question: 'Delete “$name”?',
      message: 'It is removed from this task.',
      action: 'Delete',
    );

/// `recurring ! detail ! stop-confirm` (v2-B55): stopping is for good.
Future<bool> showRecurringStopConfirm(BuildContext context, String name) =>
    confirmSheet(
      context,
      label: 'STOP RECURRING TASK',
      question: 'Stop “$name”?',
      message:
          "No new tasks are made. Tasks already made stay. It can't be "
          'started again.',
      action: 'Stop recurring',
    );

/// `recurring ! detail ! delete-confirm` (0024): the schedule goes with its
/// waiting tasks; [message] counts them.
Future<bool> showRecurringDeleteConfirm(
  BuildContext context, {
  required String name,
  required String message,
}) => confirmSheet(
  context,
  label: 'DELETE RECURRING TASK',
  question: 'Delete “$name”?',
  message: message,
  action: 'Delete',
);

/// `… ! reject` and `… ! extension-reject`: the required reason, or null.
Future<String?> showRejectSheet(
  BuildContext context, {
  String label = 'REJECT',
}) => showPicker<String>(
  context,
  _FieldSheet(
    label: label,
    field: 'Reason (required)',
    action: 'Reject',
    danger: true,
    lines: 3,
    valid: (v) => v.isNotEmpty,
  ),
);

/// `… ! link`: the http(s) link that is the proof (0007), or null.
Future<String?> showProofSheet(BuildContext context) => showPicker<String>(
  context,
  _FieldSheet(
    label: 'SUBMIT PROOF',
    field: 'Link (required)',
    action: 'Send for review',
    valid: (v) {
      final uri = Uri.tryParse(v);
      return uri != null &&
          (uri.scheme == 'https' || uri.scheme == 'http') &&
          uri.host.isNotEmpty;
    },
  ),
);

/// One required field over one button, grey until [valid]. Pops the text,
/// trimmed.
class _FieldSheet extends StatefulWidget {
  const _FieldSheet({
    required this.label,
    required this.field,
    required this.action,
    required this.valid,
    this.danger = false,
    this.lines = 1,
  });

  final String label;
  final String field;
  final String action;
  final bool Function(String text) valid;
  final bool danger;
  final int lines;

  @override
  State<_FieldSheet> createState() => _FieldSheetState();
}

class _FieldSheetState extends State<_FieldSheet> {
  String _text = '';

  @override
  Widget build(BuildContext context) => SheetFrame(
    label: widget.label,
    actions: PillButton(
      widget.action,
      danger: widget.danger,
      onPressed: widget.valid(_text)
          ? () => Navigator.pop(context, _text)
          : null,
    ),
    child: SingleChildScrollView(
      child: _Field(
        label: widget.field,
        lines: widget.lines,
        autofocus: true,
        keyboardType: widget.lines == 1 ? TextInputType.url : null,
        onChanged: (v) => setState(() => _text = v.trim()),
      ),
    ),
  );
}

/// A labelled text box on a sheet.
class _Field extends StatelessWidget {
  const _Field({
    super.key,
    required this.label,
    required this.onChanged,
    this.lines = 1,
    this.hint,
    this.autofocus = false,
    this.keyboardType,
  });

  final String label;
  final ValueChanged<String> onChanged;
  final int lines;
  final String? hint;
  final bool autofocus;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        ExcludeSemantics(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: c.textMuted,
            ),
          ),
        ),
        Semantics(
          label: label,
          child: TextField(
            autofocus: autofocus,
            onChanged: onChanged,
            minLines: lines,
            maxLines: lines == 1 ? 1 : 5,
            keyboardType: keyboardType,
            style: TextStyle(fontSize: 15, color: c.textStrong),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(color: c.textMuted),
              filled: true,
              fillColor: c.surfaceRaised,
              contentPadding: const EdgeInsets.all(12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// `… ! extension-sheet` (0018): the current due, a new one, and a required
/// reason. Resolves to (new due, reason), or null.
Future<(DateTime, String)?> showExtensionRequest(
  BuildContext context, {
  required DateTime? currentDue,
  required DateTime today,
}) => showPicker<(DateTime, String)>(
  context,
  _ExtensionSheet(currentDue: currentDue, today: today),
);

class _ExtensionSheet extends StatefulWidget {
  const _ExtensionSheet({required this.currentDue, required this.today});

  final DateTime? currentDue;
  final DateTime today;

  @override
  State<_ExtensionSheet> createState() => _ExtensionSheetState();
}

class _ExtensionSheetState extends State<_ExtensionSheet> {
  DateTime? _newDue;
  String _reason = '';

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final current = widget.currentDue;
    final late = current != null && current.isBefore(widget.today);
    final ready = _newDue != null && _reason.trim().isNotEmpty;

    Widget row(String label, Widget value) => SizedBox(
      height: 47,
      child: Row(
        children: [
          Text(label, style: TextStyle(fontSize: 15, color: c.textMuted)),
          const SizedBox(width: 12),
          Expanded(
            child: Align(alignment: Alignment.centerRight, child: value),
          ),
        ],
      ),
    );

    return SheetFrame(
      label: 'REQUEST EXTENSION',
      actions: PillButtons(
        onCancel: () => Navigator.pop(context),
        label: 'Send request',
        onPressed: ready
            ? () => Navigator.pop(context, (_newDue!, _reason.trim()))
            : null,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            row(
              'Current due',
              Text(
                current == null ? 'None' : _when(current, widget.today),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  color: late ? c.tintRedText : c.textStrong,
                ),
              ),
            ),
            row(
              'New due',
              InkWell(
                key: const Key('extension-new-due'),
                onTap: () async {
                  final d = await showPicker<DateTime>(
                    context,
                    DueDatePicker(
                      initial: _newDue ?? current,
                      today: widget.today,
                    ),
                  );
                  if (d != null) setState(() => _newDue = d);
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 2,
                  children: [
                    Flexible(
                      child: Text(
                        _newDue == null
                            ? 'Pick a date'
                            : _when(_newDue!, widget.today),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: c.tintBlueText,
                        ),
                      ),
                    ),
                    Icon(Icons.chevron_right, size: 22, color: c.iconDefault),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            _Field(
              key: const Key('extension-reason'),
              label: 'Reason (required)',
              hint: 'Why it needs more time',
              lines: 3,
              onChanged: (v) => setState(() => _reason = v),
            ),
          ],
        ),
      ),
    );
  }
}

/// `… ! submission-history-sheet`: every submission, newest first, with its
/// kind, who sent it and when, and its review (v2-A17). Tapping an uploaded
/// image calls [onOpenImage] with the task's image proofs (v2-B24).
Future<void> showSubmissions(
  BuildContext context, {
  required List<Proof> proofs,
  required int? meId,
  required DateTime today,
  void Function(List<MediaFile> images, int index)? onOpenImage,
}) => showPicker<void>(
  context,
  Builder(
    builder: (context) {
      final c = AppColors.of(context);
      return SheetFrame(
        label: 'SUBMISSIONS · ${proofs.length}',
        actions: PillButton(
          'Close',
          secondary: true,
          onPressed: () => Navigator.pop(context),
        ),
        child: proofs.isEmpty
            ? Text(
                'Nothing sent yet.',
                style: TextStyle(fontSize: 15, color: c.textSubtle),
              )
            : ListView(
                shrinkWrap: true,
                children: [
                  for (final p in proofs)
                    _SubmissionRow(
                      p,
                      meId,
                      today,
                      onTap: p.kind == ProofKind.image && onOpenImage != null
                          ? () {
                              final images = [
                                for (final x in proofs)
                                  if (x.kind == ProofKind.image) _asImage(x),
                              ];
                              onOpenImage(
                                images,
                                images.indexWhere((x) => x.url == p.url),
                              );
                            }
                          : null,
                    ),
                ],
              ),
      );
    },
  ),
);

/// An image proof as the viewer shows Media's files.
MediaFile _asImage(Proof p) => MediaFile(
  id: p.url,
  name: p.fileName ?? 'image',
  type: MediaType.image,
  size: p.size,
  url: p.url,
  uploadedAt: p.createdAt,
  uploader: p.author,
);

class _SubmissionRow extends StatelessWidget {
  const _SubmissionRow(this.proof, this.meId, this.today, {this.onTap});

  final Proof proof;
  final int? meId;
  final DateTime today;
  final VoidCallback? onTap;

  String _who(User u) => u.id == meId ? 'Me' : u.name;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final p = proof;
    final Widget state = switch (p.review) {
      ProofReview.waiting => const StatusBadge(
        TaskStatus.review,
        text: 'Under Review',
      ),
      ProofReview.approved => const StatusBadge(
        TaskStatus.done,
        text: 'Approved',
      ),
      ProofReview.rejected => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: c.tintRedBg,
          border: Border.all(color: c.tintRedBorder),
          borderRadius: BorderRadius.circular(100),
        ),
        child: Text(
          'Declined',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: c.tintRedText,
          ),
        ),
      ),
    };
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(switch (p.kind) {
              ProofKind.image => Icons.image_outlined,
              ProofKind.file => Icons.insert_drive_file_outlined,
              ProofKind.link => Icons.link,
            }, color: c.iconDefault),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [
                Text(
                  p.fileName ?? p.url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: c.textStrong,
                  ),
                ),
                Text(
                  '${_who(p.author)} · ${_when(p.createdAt, today)}',
                  style: TextStyle(fontSize: 12, color: c.textMuted),
                ),
                if (p.review == ProofReview.rejected && p.note != null)
                  Text(
                    p.reviewer == null
                        ? p.note!
                        : '${_who(p.reviewer!)}: ${p.note}',
                    style: TextStyle(fontSize: 12, color: c.tintRedText),
                  ),
              ],
            ),
          ),
          state,
        ],
      ),
    );
    return onTap == null ? row : InkWell(onTap: onTap, child: row);
  }
}
