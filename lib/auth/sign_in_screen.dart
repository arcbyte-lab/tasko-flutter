import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart' show fontFamily;
import '../tasks/models.dart';
import '../widgets/labeled_field.dart';
import 'auth_api.dart';
import 'sign_in_cubit.dart';

/// Sign in (v2-B43, v2-B44), the frames `sign-in ! …`: log in, locked,
/// forgot password, code, expired, new password, changed. One form at a
/// time; [SignInCubit] says which.
class SignInScreen extends StatelessWidget {
  const SignInScreen({
    super.key,
    required this.onLogin,
    this.api = const AuthApi(),
  });

  final void Function(String token, User user, {required bool remember})
  onLogin;
  final AuthApi api;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return BlocProvider(
      create: (_) => SignInCubit(onLogin: onLogin, api: api),
      child: BlocBuilder<SignInCubit, SignInState>(
        builder: (context, state) {
          final cubit = context.read<SignInCubit>();
          return PopScope(
            // Back on the phone goes to the form before, not out of the app.
            canPop: state.step == SignInStep.login,
            onPopInvokedWithResult: (popped, _) => popped ? null : cubit.back(),
            // Status bar icons that read on surface/base, in either theme.
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              value: Theme.of(context).brightness == Brightness.dark
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark,
              child: Scaffold(
                backgroundColor: c.surfaceBase,
                body: SafeArea(
                  child: LayoutBuilder(
                    builder: (context, box) => SingleChildScrollView(
                      // 216 under the status bar in the frame; less when the
                      // keyboard takes the room.
                      padding: EdgeInsets.fromLTRB(
                        15,
                        (box.maxHeight * 0.24).clamp(24, 216),
                        15,
                        24,
                      ),
                      // The hi-fi's own spacing: Material's default text style
                      // sets letters and lines wider.
                      child: DefaultTextStyle(
                        style: const TextStyle(fontFamily: fontFamily),
                        child: AutofillGroup(
                          child: switch (state.step) {
                            SignInStep.login => _Login(state, cubit),
                            SignInStep.locked => _Form(
                              title: 'Account locked',
                              subtitle: state.lockedFor,
                              button: 'Reset password',
                              onPressed: cubit.forgot,
                              links: [('Back', cubit.back)],
                            ),
                            SignInStep.forgot => _Forgot(state, cubit),
                            SignInStep.verify => _Verify(state, cubit),
                            SignInStep.expired => _Form(
                              title: 'Code expired',
                              subtitle: 'Request a new code to continue.',
                              fields: [
                                if (state.resendIn > 0) _Resend(state, cubit),
                                if (state.error != null) _Refusal(state.error!),
                              ],
                              button: 'Send new code',
                              onPressed: state.busy || state.resendIn > 0
                                  ? null
                                  : cubit.sendCode,
                              links: [('Back to sign in', cubit.back)],
                            ),
                            SignInStep.newPassword => _NewPassword(
                              state,
                              cubit,
                            ),
                            SignInStep.changed => _Form(
                              title: 'Password changed',
                              subtitle: 'Sign in with your new password.',
                              button: 'Back to sign in',
                              onPressed: cubit.back,
                            ),
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// What every form shares: a title, fields, one button, and links under it.
class _Form extends StatelessWidget {
  const _Form({
    required this.title,
    this.subtitle,
    this.fields = const [],
    required this.button,
    required this.onPressed,
    this.links = const [],
  });

  final String title;
  final String? subtitle;
  final List<Widget> fields;
  final String button;
  final VoidCallback? onPressed;

  /// One without an action is plain text.
  final List<(String, VoidCallback?)> links;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: TextStyle(
              fontSize: 36,
              fontWeight: FontWeight.w500,
              color: c.textStrong,
            ),
          ),
        ),
        if (subtitle case final s?) ...[
          const SizedBox(height: 6),
          Text(s, style: TextStyle(fontSize: 15, color: c.textMuted)),
        ],
        if (fields.isNotEmpty) ...[
          const SizedBox(height: 32),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 20,
            children: fields,
          ),
        ],
        const SizedBox(height: 32),
        FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(44),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: const StadiumBorder(),
            backgroundColor: c.actionPrimary,
            foregroundColor: c.textOnColor,
            disabledBackgroundColor: c.surfaceRaised,
            disabledForegroundColor: c.textMuted,
            textStyle: const TextStyle(
              fontFamily: fontFamily,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
          child: Text(button),
        ),
        const SizedBox(height: 8),
        for (final (label, onTap) in links)
          // 17 of text and 8 above and below: the frame's 16 between them.
          _Link(label, onTap),
      ],
    );
  }
}

class _Link extends StatelessWidget {
  const _Link(this.label, this.onTap);

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: AppColors.of(context).textStrong,
        ),
      ),
    );
    return Center(
      child: onTap == null
          ? text
          : Semantics(
              button: true,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(8),
                child: text,
              ),
            ),
    );
  }
}

/// A refusal that isn't about a field, such as no network.
class _Refusal extends StatelessWidget {
  const _Refusal(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      message,
      style: TextStyle(fontSize: 12, color: AppColors.of(context).tintRedText),
    ),
  );
}

class _Login extends StatefulWidget {
  const _Login(this.state, this.cubit);

  final SignInState state;
  final SignInCubit cubit;

  @override
  State<_Login> createState() => _LoginState();
}

class _LoginState extends State<_Login> {
  late final _nik = TextEditingController(text: widget.state.nik);
  final _password = TextEditingController();
  bool _remember = true;

  @override
  void dispose() {
    _nik.dispose();
    _password.dispose();
    super.dispose();
  }

  void _submit() =>
      widget.cubit.logIn(_nik.text, _password.text, remember: _remember);

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final state = widget.state;
    void edited(String _) => widget.cubit.edited();
    return _Form(
      title: 'Tasko',
      subtitle: 'Log in with your NIK and password.',
      fields: [
        LabeledField(
          label: 'NIK',
          fieldKey: const Key('nik'),
          controller: _nik,
          capitals: true,
          autofillHints: const [AutofillHints.username],
          textInputAction: TextInputAction.next,
          onChanged: edited,
          wrong: state.wrong,
        ),
        LabeledField(
          label: 'PASSWORD',
          fieldKey: const Key('password'),
          controller: _password,
          obscureText: true,
          autofillHints: const [AutofillHints.password],
          onChanged: edited,
          onSubmitted: (_) => _submit(),
          error: state.error,
          wrong: state.wrong,
        ),
        MergeSemantics(
          child: InkWell(
            onTap: () => setState(() => _remember = !_remember),
            borderRadius: BorderRadius.circular(5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 10,
              children: [
                SizedBox.square(
                  dimension: 18,
                  child: Checkbox(
                    value: _remember,
                    onChanged: (on) => setState(() => _remember = on!),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    activeColor: c.actionPrimary,
                    checkColor: c.textOnColor,
                    side: BorderSide(color: c.textSubtle, width: 1.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ),
                Text(
                  'Remember me',
                  style: TextStyle(fontSize: 13, color: c.textStrong),
                ),
              ],
            ),
          ),
        ),
      ],
      button: 'Log in',
      onPressed: state.busy ? null : _submit,
      links: [('Forgot password?', () => widget.cubit.forgot(_nik.text))],
    );
  }
}

class _Forgot extends StatefulWidget {
  const _Forgot(this.state, this.cubit);

  final SignInState state;
  final SignInCubit cubit;

  @override
  State<_Forgot> createState() => _ForgotState();
}

class _ForgotState extends State<_Forgot> {
  late final _nik = TextEditingController(text: widget.state.nik);

  @override
  void dispose() {
    _nik.dispose();
    super.dispose();
  }

  void _submit() => widget.cubit.sendCode(_nik.text);

  @override
  Widget build(BuildContext context) => _Form(
    title: 'Forgot password',
    subtitle: 'Enter your NIK. We will send a code to your registered email.',
    fields: [
      LabeledField(
        label: 'NIK',
        fieldKey: const Key('nik'),
        controller: _nik,
        capitals: true,
        autofillHints: const [AutofillHints.username],
        onChanged: (_) => widget.cubit.edited(),
        onSubmitted: (_) => _submit(),
        error: widget.state.error,
        wrong: widget.state.wrong,
      ),
    ],
    button: 'Send code',
    onPressed: widget.state.busy ? null : _submit,
    links: [('Back to sign in', widget.cubit.back)],
  );
}

class _Verify extends StatefulWidget {
  const _Verify(this.state, this.cubit);

  final SignInState state;
  final SignInCubit cubit;

  @override
  State<_Verify> createState() => _VerifyState();
}

class _VerifyState extends State<_Verify> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _submit() => widget.cubit.verify(_code.text);

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final ready = !state.busy && _code.text.trim().isNotEmpty;
    return _Form(
      title: 'Enter code',
      subtitle:
          'If ${state.nik} is registered, a 6-digit code was emailed. '
          'It expires in 10 minutes.',
      fields: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            LabeledField(
              label: 'CODE',
              fieldKey: const Key('code'),
              controller: _code,
              placeholder: '6 digits',
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              onChanged: (_) => setState(widget.cubit.edited),
              onSubmitted: (_) => ready ? _submit() : null,
              error: state.error,
              wrong: state.wrong,
            ),
            _Resend(state, widget.cubit),
          ],
        ),
      ],
      button: 'Verify',
      onPressed: ready ? _submit : null,
      links: [('No code? Contact HR', null), ('Back', widget.cubit.back)],
    );
  }
}

/// "Resend code in 60 s", then "Resend code" to tap.
class _Resend extends StatelessWidget {
  const _Resend(this.state, this.cubit);

  final SignInState state;
  final SignInCubit cubit;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    if (state.resendIn > 0) {
      return Text(
        'Resend code in ${state.resendIn} s',
        style: TextStyle(fontSize: 12, color: c.textMuted),
      );
    }
    return Semantics(
      button: true,
      child: InkWell(
        onTap: state.busy ? null : cubit.sendCode,
        child: Text(
          'Resend code',
          style: TextStyle(fontSize: 12, color: c.tintBlueText),
        ),
      ),
    );
  }
}

class _NewPassword extends StatefulWidget {
  const _NewPassword(this.state, this.cubit);

  final SignInState state;
  final SignInCubit cubit;

  @override
  State<_NewPassword> createState() => _NewPasswordState();
}

class _NewPasswordState extends State<_NewPassword> {
  final _new = TextEditingController();
  final _confirm = TextEditingController();

  @override
  void dispose() {
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _submit() => widget.cubit.savePassword(_new.text);

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final same = _new.text == _confirm.text;
    final ready = !state.busy && same && _new.text.isNotEmpty;
    void edited(String _) => setState(widget.cubit.edited);
    return _Form(
      title: 'Set new password',
      fields: [
        LabeledField(
          label: 'NEW PASSWORD',
          fieldKey: const Key('new-password'),
          controller: _new,
          obscureText: true,
          autofillHints: const [AutofillHints.newPassword],
          textInputAction: TextInputAction.next,
          onChanged: edited,
          hint: 'At least 12 characters.',
          error: state.error,
          wrong: state.wrong,
        ),
        LabeledField(
          label: 'CONFIRM PASSWORD',
          fieldKey: const Key('confirm-password'),
          controller: _confirm,
          obscureText: true,
          autofillHints: const [AutofillHints.newPassword],
          onChanged: edited,
          onSubmitted: (_) => ready ? _submit() : null,
          error: same || _confirm.text.isEmpty
              ? null
              : 'Passwords do not match',
        ),
      ],
      button: 'Save password',
      onPressed: ready ? _submit : null,
    );
  }
}
