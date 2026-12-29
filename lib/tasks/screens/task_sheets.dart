import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../models.dart';
import '../task_rules.dart';
import '../widgets/pickers.dart';
import '../widgets/task_badges.dart';

/// A v2 sheet: its label, the body, then text actions at the bottom right
/// (`… ! actions`), as the task detail frames draw them.
class _SheetFrame extends StatelessWidget {
  const _SheetFrame({
    required this.label,
    required this.child,
    required this.actions,
  });

  final String label;
  final Widget child;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          15,
          0,
          15,
          8 + MediaQuery.viewInsetsOf(context).bottom,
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
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: actions),
          ],
        ),
      ),
    );
  }
}

Widget _textAction(
  BuildContext context,
  String label,
  Color color,
  VoidCallback? onTap,
) => TextButton(
  onPressed: onTap,
  child: Text(
    label,
    style: TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w500,
      color: onTap == null ? AppColors.of(context).textDisabled : color,
    ),
  ),
);

String _when(DateTime d, DateTime today) =>
    '${shortDate(d, today)}, ${formatTime(TimeOfDay.fromDateTime(d))}';

/// `… ! archive-confirm` (0030): resolves true to archive.
Future<bool> showArchiveConfirm(
  BuildContext context, {
  required String name,
  required int subtasks,
}) async =>
    await showPicker<bool>(
      context,
      Builder(
        builder: (context) {
          final c = AppColors.of(context);
          final withSubs = switch (subtasks) {
            0 => '',
            1 => ', with its sub-task',
            _ => ', with its $subtasks sub-tasks',
          };
          return _SheetFrame(
            label: 'ARCHIVE TASK',
            actions: [
              _textAction(
                context,
                'Cancel',
                c.textMuted,
                () => Navigator.pop(context, false),
              ),
              _textAction(
                context,
                'Archive',
                c.actionDanger,
                () => Navigator.pop(context, true),
              ),
            ],
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text(
                  'Archive “$name”?',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w500,
                    color: c.textStrong,
                  ),
                ),
                Text(
                  'It leaves every list$withSubs. '
                  'Its proofs and discussion are kept.',
                  style: TextStyle(fontSize: 15, color: c.textMuted),
                ),
              ],
            ),
          );
        },
      ),
    ) ??
    false;

/// `recurring ! detail ! delete-confirm` (0024): the schedule goes with its
/// waiting tasks; [message] counts them. True on Delete.
Future<bool> showRecurringDeleteConfirm(
  BuildContext context, {
  required String name,
  required String message,
}) async =>
    await showPicker<bool>(
      context,
      Builder(
        builder: (context) {
          final c = AppColors.of(context);
          return _SheetFrame(
            label: 'DELETE RECURRING TASK',
            actions: [
              _textAction(
                context,
                'Cancel',
                c.textMuted,
                () => Navigator.pop(context, false),
              ),
              _textAction(
                context,
                'Delete',
                c.actionDanger,
                () => Navigator.pop(context, true),
              ),
            ],
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text(
                  'Delete “$name”?',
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

    return _SheetFrame(
      label: 'REQUEST EXTENSION',
      actions: [
        _textAction(
          context,
          'Cancel',
          c.textMuted,
          () => Navigator.pop(context),
        ),
        _textAction(
          context,
          'Send request',
          c.tintBlueText,
          ready
              ? () => Navigator.pop(context, (_newDue!, _reason.trim()))
              : null,
        ),
      ],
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
            Text(
              'Reason (required)',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: c.textMuted,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('extension-reason'),
              onChanged: (v) => setState(() => _reason = v),
              minLines: 3,
              maxLines: 5,
              style: TextStyle(fontSize: 15, color: c.textStrong),
              decoration: InputDecoration(
                hintText: 'Why it needs more time',
                hintStyle: TextStyle(color: c.textSubtle),
                filled: true,
                fillColor: c.surfaceRaised,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
              ),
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
      return _SheetFrame(
        label: 'SUBMISSIONS · ${proofs.length}',
        actions: [
          _textAction(
            context,
            'Close',
            c.tintBlueText,
            () => Navigator.pop(context),
          ),
        ],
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
