import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/toast.dart';
import '../../widgets/pill_button.dart';
import '../http_tasks_api.dart' show refusalOf;
import '../models.dart';
import '../tasks_api.dart';
import '../widgets/pickers.dart';
import 'task_sheets.dart';

/// Share (v2-B51), frames `project ! share-link-…` and `division !
/// share-link-…`: a switch for the read-only link of [tab], its address to
/// copy, and a question before it is turned off.
Future<void> showShareSheet(
  BuildContext context, {
  required TasksApi api,
  required TaskTab tab,
}) async {
  final String? link;
  try {
    link = await api.shareLink(tab);
  } catch (e) {
    if (context.mounted) {
      showToast(
        context,
        refusalOf(e) ?? "Couldn't load the link",
        error: true,
        up: aboveWorkbench,
      );
    }
    return;
  }
  if (!context.mounted) return;
  await showPicker<void>(context, ShareSheet(api: api, tab: tab, link: link));
}

class ShareSheet extends StatefulWidget {
  const ShareSheet({
    super.key,
    required this.api,
    required this.tab,
    required this.link,
  });

  final TasksApi api;
  final TaskTab tab;

  /// Its address when the sheet opens; null while it is off.
  final String? link;

  @override
  State<ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<ShareSheet> {
  late String? _link = widget.link;
  bool _busy = false;
  bool _copied = false;

  /// "Turn off this link?" stands in the sheet's place.
  bool _asking = false;

  Future<void> _change(Future<String?> Function() call) async {
    setState(() => _busy = true);
    try {
      final link = await call();
      if (!mounted) return;
      setState(() {
        _link = link;
        _asking = _copied = false;
      });
    } catch (e) {
      if (!mounted) return;
      showToast(
        context,
        refusalOf(e) ?? "Couldn't change the link",
        error: true,
        up: aboveButtons,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _link!));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final project = widget.tab.kind == TabKind.project;
    final name = widget.tab.name;
    final muted = TextStyle(fontSize: 15, color: c.textMuted);
    Widget heading(String title, String text) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w500,
            color: c.textStrong,
          ),
        ),
        Text(text, style: muted),
      ],
    );

    if (_asking) {
      return SheetFrame(
        label: 'SHARE LINK',
        actions: PillButtons(
          cancel: 'Keep link',
          onCancel: () => setState(() => _asking = false),
          label: 'Turn off',
          danger: true,
          onPressed: _busy
              ? null
              : () => _change(() async {
                  await widget.api.turnOffLink(widget.tab);
                  return null;
                }),
        ),
        child: heading(
          'Turn off this link?',
          "People who only have the link can't open "
              "${project ? '“$name”' : "$name's tasks"} anymore. "
              'The team keeps its access.',
        ),
      );
    }

    final link = _link;
    final what = project ? 'this project' : "$name's own tasks";
    final limits = project
        ? "They can't change anything or join the team."
        : "They can't change anything or join. "
              'Each project needs its own link.';
    return SheetFrame(
      label: 'SHARE LINK',
      actions: PillButton('Done', onPressed: () => Navigator.pop(context)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          heading(
            'Share “$name”',
            link == null
                ? 'Turn on the link to let anyone signed in to Tasko look at '
                      '$what. $limits'
                : 'Anyone signed in to Tasko can look at $what with the link. '
                      '$limits',
          ),
          const SizedBox(height: 8),
          MergeSemantics(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Read-only link',
                    style: TextStyle(fontSize: 15, color: c.textStrong),
                  ),
                ),
                Switch(
                  value: link != null,
                  activeThumbColor: c.textOnColor,
                  activeTrackColor: c.actionPrimary,
                  onChanged: _busy
                      ? null
                      : (on) => on
                            ? _change(() => widget.api.turnOnLink(widget.tab))
                            : setState(() => _asking = true),
                ),
              ],
            ),
          ),
          if (link != null)
            Container(
              height: 40,
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.only(left: 16),
              decoration: ShapeDecoration(
                shape: StadiumBorder(side: BorderSide(color: c.borderDefault)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      link.replaceFirst(RegExp('^https?://'), ''),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15, color: c.textStrong),
                    ),
                  ),
                  TextButton(
                    onPressed: _copy,
                    child: Text(
                      _copied ? 'Copied' : 'Copy',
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
        ],
      ),
    );
  }
}
