import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/late_answers.dart';
import '../tasks/http_tasks_api.dart' show ApiException;
import '../tasks/models.dart';
import 'auth_api.dart';

/// Where the person is, one per form in the hi-fi (`sign-in ! …`).
enum SignInStep { login, locked, forgot, verify, expired, newPassword, changed }

class SignInState {
  const SignInState(
    this.step, {
    this.nik = '',
    this.busy = false,
    this.error,
    this.wrong = false,
    this.lockedFor,
    this.resendIn = 0,
  });

  final SignInStep step;

  /// Kept from form to form, so it is typed once.
  final String nik;
  final bool busy;
  final String? error;

  /// What was typed is wrong, so its fields are red. False when it wasn't
  /// about that, such as no network.
  final bool wrong;

  /// "Too many attempts. Try again in 15 minutes."
  final String? lockedFor;

  /// Seconds until a new code can be asked for.
  final int resendIn;

  /// The same form; [error] and [wrong] go unless given again.
  SignInState _with({
    bool busy = false,
    String? error,
    bool wrong = false,
    int? resendIn,
  }) => SignInState(
    step,
    nik: nik,
    busy: busy,
    error: error,
    wrong: wrong,
    lockedFor: lockedFor,
    resendIn: resendIn ?? this.resendIn,
  );
}

/// Sign in by NIK, and reset a password by an emailed code (v2-B42).
class SignInCubit extends Cubit<SignInState> with LateAnswers<SignInState> {
  SignInCubit({required this.onLogin, this.api = const AuthApi()})
    : super(const SignInState(SignInStep.login));

  final AuthApi api;

  /// [remember] false: signed in until the app closes.
  final void Function(String token, User user, {required bool remember})
  onLogin;

  static const _resendSeconds = 60;
  static final _nikShape = RegExp(r'^[A-Z]+-[0-9]+$');

  /// How long to wait, in the server's refusal of an early new code.
  static final _wait = RegExp(r'new code in (\d+) second');

  /// What the right code was traded for.
  String? _token;
  Timer? _tick;

  @override
  Future<void> close() {
    _tick?.cancel();
    return super.close();
  }

  Future<void> logIn(String nik, String password, {required bool remember}) =>
      _ask(nik, () async {
        final (token, user) = await api.logIn(nik.trim(), password);
        onLogin(token, user, remember: remember);
        emit(state._with());
      });

  /// The NIK goes along, so the person needn't type it again.
  void forgot([String? nik]) => _go(SignInStep.forgot, nik: nik?.trim());

  /// The form before this one; login has none.
  void back() => _go(switch (state.step) {
    SignInStep.verify => SignInStep.forgot,
    _ => SignInStep.login,
  });

  /// From Forgot password, "Resend code" and "Send new code".
  Future<void> sendCode([String? nik]) async {
    final to = (nik ?? state.nik).trim();
    if (!_nikShape.hasMatch(to)) {
      return emit(
        state._with(error: 'Enter a valid NIK (e.g. SI-000128)', wrong: true),
      );
    }
    await _ask(to, () async {
      var wait = _resendSeconds;
      try {
        await api.sendCode(to);
      } on ApiException catch (e) {
        final left = _wait.firstMatch(e.message);
        if (left == null) rethrow;
        wait = int.parse(left[1]!);
        // The code of a moment ago no longer works: only waiting helps.
        if (state.step == SignInStep.expired) {
          _countDown(wait);
          return emit(state._with(resendIn: wait));
        }
      }
      _countDown(wait);
      _go(SignInStep.verify, resendIn: wait);
    });
  }

  Future<void> verify(String code) => _ask(state.nik, () async {
    _token = await api.checkCode(state.nik, code.trim());
    _go(SignInStep.newPassword);
  });

  Future<void> savePassword(String password) => _ask(state.nik, () async {
    await api.savePassword(state.nik, _token!, password);
    _token = null;
    _go(SignInStep.changed);
  });

  /// Typing again clears the red.
  void edited() {
    if (state.error != null) emit(state._with(busy: state.busy));
  }

  void _go(SignInStep step, {String? nik, int? resendIn}) => emit(
    SignInState(
      step,
      nik: nik ?? state.nik,
      resendIn: resendIn ?? state.resendIn,
    ),
  );

  /// Runs one call: busy while it lasts, and its refusal on the right form.
  Future<void> _ask(String nik, Future<void> Function() call) async {
    if (state.busy) return;
    emit(
      SignInState(
        state.step,
        nik: nik.trim(),
        busy: true,
        resendIn: state.resendIn,
      ),
    );
    try {
      await call();
    } on ApiException catch (e) {
      _refused(e);
    } catch (_) {
      emit(state._with(error: "Can't reach the server"));
    }
  }

  void _refused(ApiException e) {
    switch (e.status) {
      case 423:
        emit(
          SignInState(
            SignInStep.locked,
            nik: state.nik,
            lockedFor: e.message,
            resendIn: state.resendIn,
          ),
        );
      case 410:
        _token = null;
        _go(SignInStep.expired);
      default:
        emit(
          state._with(
            error: _said[e.message.split('.').first] ?? e.message,
            wrong: e.status == 401 || e.status == 422,
          ),
        );
    }
  }

  /// The server's first sentence, in the hi-fi's words.
  static const _said = {
    'These credentials do not match our records': 'Credentials invalid',
    'Incorrect code': 'Incorrect code',
    'The given password has appeared in a data leak':
        'This password was found in a data leak. Choose another one.',
  };

  void _countDown(int seconds) {
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (timer) {
      final left = state.resendIn - 1;
      if (left <= 0) timer.cancel();
      // Kept as it was: a tick must not clear an error.
      emit(
        state._with(
          busy: state.busy,
          error: state.error,
          wrong: state.wrong,
          resendIn: left < 0 ? 0 : left,
        ),
      );
    });
  }
}
