import 'package:flutter/material.dart';

import '../core/said.dart';
import '../core/theme/app_colors.dart';
import '../tasks/http_tasks_api.dart' show ApiException;
import '../widgets/labeled_field.dart';
import '../widgets/pill_button.dart';
import 'account_page.dart';

/// Shortest new password; the server checks it too (v2-A4).
const minPassword = 12;

/// Change password (v2-B7), frame `account ! change-password-page`.
///
/// From Account, as drawn: the back pill and Cancel go back. [forced] is the
/// login gate's version (v2-B6), which the frames don't draw: the user may
/// not leave until the password is changed, so there is no way back, only
/// Log out (owner, 2026-12-03).
class ChangePasswordPage extends StatefulWidget {
  const ChangePasswordPage({
    super.key,
    required this.onChange,
    this.forced = false,
    this.onBack,
    this.onLogOut,
    this.unread = false,
    this.onNotifications,
  }) : assert(forced ? onLogOut != null : onBack != null);

  /// Throws the server's refusal, shown under the field it is about.
  final Future<void> Function(String current, String newPassword) onChange;
  final bool forced;

  final bool unread;
  final VoidCallback? onNotifications;

  /// From Account: back, after Cancel or a change.
  final VoidCallback? onBack;

  /// Forced: the only other way out.
  final VoidCallback? onLogOut;

  @override
  State<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends State<ChangePasswordPage> {
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;

  /// The server's refusals: of the current password, of the new one, and
  /// anything about neither.
  String? _currentError;
  String? _newError;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  bool get _valid =>
      _current.text.isNotEmpty &&
      _new.text.length >= minPassword &&
      _confirm.text == _new.text;

  /// A mismatch, once the confirm field has something in it. Length is the
  /// hint's job.
  String? get _mismatch =>
      _confirm.text.isNotEmpty && _confirm.text != _new.text
      ? "The new passwords don't match."
      : null;

  void _clear() => _currentError = _newError = _error = null;

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _clear();
    });
    try {
      await widget.onChange(_current.text, _new.text);
      if (!widget.forced) widget.onBack!();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        switch (e.status) {
          case 401:
            _currentError = e.message;
          case 400 || 422:
            _newError = said(e.message);
          default:
            _error = e.message;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _error = "Can't reach the server");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    void changed(String _) => setState(_clear);
    final onUpdate = _busy || !_valid ? null : _save;

    return AccountPage(
      title: 'Change password',
      onBack: widget.forced ? null : widget.onBack,
      unread: widget.unread,
      onNotifications: widget.onNotifications,
      footer: widget.forced
          ? null
          : PillButtons(
              onCancel: widget.onBack!,
              label: 'Update password',
              onPressed: onUpdate,
            ),
      children: [
        if (widget.forced) ...[
          Text(
            'Choose a new password before you go on.',
            style: TextStyle(fontSize: 15, color: c.textDefault),
          ),
          const SizedBox(height: 20),
        ],
        LabeledField(
          label: 'CURRENT PASSWORD',
          fieldKey: const Key('current-password'),
          controller: _current,
          obscureText: true,
          autofillHints: const [AutofillHints.password],
          textInputAction: TextInputAction.next,
          onChanged: changed,
          error: _currentError,
        ),
        const SizedBox(height: 20),
        LabeledField(
          label: 'NEW PASSWORD',
          fieldKey: const Key('new-password'),
          controller: _new,
          obscureText: true,
          autofillHints: const [AutofillHints.newPassword],
          textInputAction: TextInputAction.next,
          hint: 'At least $minPassword characters.',
          onChanged: changed,
          error: _newError,
        ),
        const SizedBox(height: 20),
        LabeledField(
          label: 'CONFIRM NEW PASSWORD',
          fieldKey: const Key('confirm-password'),
          controller: _confirm,
          obscureText: true,
          textInputAction: TextInputAction.done,
          onChanged: changed,
          onSubmitted: (_) => onUpdate?.call(),
          error: _mismatch,
        ),
        if (_error case final error?) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: TextStyle(fontSize: 12, color: c.tintRedText),
            ),
          ),
        ],
        if (widget.forced) ...[
          const SizedBox(height: 24),
          PillButton('Update password', onPressed: onUpdate),
          const SizedBox(height: 4),
          Center(
            child: TextButton(
              onPressed: widget.onLogOut,
              child: Text(
                'Log out',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: c.textDefault,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
