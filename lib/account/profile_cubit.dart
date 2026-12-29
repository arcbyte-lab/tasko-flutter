import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/late_answers.dart';
import '../core/said.dart';
import '../tasks/http_tasks_api.dart' show ApiException;
import '../tasks/models.dart';
import '../tasks/tasks_api.dart';

/// A photo picked from the phone: its size, and its bytes once wanted.
typedef PickedPhoto = ({int size, Future<List<int>> Function() read});

/// Loose on purpose, as the server's: an @ with something either side and a
/// dot after it.
bool isValidEmail(String s) =>
    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(s);

/// The code sent to a new address, while its sheet is open.
class EmailCodeState {
  const EmailCodeState({
    this.busy = false,
    this.error,
    this.wrong = false,
    required this.resendIn,
  });

  final bool busy;
  final String? error;

  /// The [error] is about the code itself, so its field is red.
  final bool wrong;

  /// Seconds until a new code can be asked for.
  final int resendIn;
}

class ProfileState {
  const ProfileState({
    required this.user,
    required this.name,
    required this.email,
    this.saving = false,
    this.emailError,
    this.failure,
    this.code,
    this.photoUploading = false,
    this.photoError,
  });

  /// As loaded: what Cancel goes back to.
  final User user;
  final String name;
  final String email;
  final bool saving;

  /// Shown under the email field: it is taken, or not an address.
  final String? emailError;

  /// Any other refusal; the page toasts it and keeps the form.
  final String? failure;

  /// Not null while the new address waits for its code (v2-B45).
  final EmailCodeState? code;

  /// A photo is on its way up (v2-B13).
  final bool photoUploading;

  /// Why the last photo wasn't taken; the page toasts it. The old photo stays.
  final String? photoError;

  bool get nameValid => name.trim().isNotEmpty;
  bool get emailValid => isValidEmail(email.trim());

  /// The same address in another case isn't a change on the server either.
  bool get emailChanged =>
      email.trim().toLowerCase() != (user.email ?? '').toLowerCase();
  bool get changed => name.trim() != user.name || emailChanged;
  bool get canSave => changed && nameValid && emailValid && !saving;

  /// [emailError] and [failure] go unless given again.
  ProfileState copyWith({
    User? user,
    String? name,
    String? email,
    bool? saving,
    String? emailError,
    String? failure,
    EmailCodeState? Function()? code,
    bool? photoUploading,
    String? Function()? photoError,
  }) => ProfileState(
    user: user ?? this.user,
    name: name ?? this.name,
    email: email ?? this.email,
    saving: saving ?? this.saving,
    emailError: emailError,
    failure: failure,
    code: code != null ? code() : this.code,
    photoUploading: photoUploading ?? this.photoUploading,
    photoError: photoError != null ? photoError() : this.photoError,
  );
}

/// Edit profile's form (v2-B12): the name and email as typed. A new email is
/// used once the code sent to it is right (v2-B45, 0045); until then nothing
/// is saved, not the name either, so Cancel drops everything. [onSaved] gets
/// the new user. A new photo uploads at once and [onPhotoChanged] gets the
/// user with it, without leaving the page (v2-B13).
class ProfileCubit extends Cubit<ProfileState> with LateAnswers<ProfileState> {
  ProfileCubit(
    this._api,
    User user, {
    required this.onSaved,
    this.onPhotoChanged,
  }) : super(
         ProfileState(user: user, name: user.name, email: user.email ?? ''),
       );

  final TasksApi _api;
  final void Function(User user) onSaved;
  final void Function(User user)? onPhotoChanged;

  static const _resendSeconds = 60;

  /// The address the last code went to: another one can't use its wait.
  String? _codeSentTo;
  Timer? _tick;

  @override
  Future<void> close() {
    _tick?.cancel();
    return super.close();
  }

  /// Refuses one over 5 MB before sending. On success the form keeps what
  /// was typed; on failure the old photo stays and [ProfileState.photoError]
  /// says why.
  Future<void> changePhoto(PickedPhoto photo) async {
    if (state.photoUploading) return;
    // Cleared first, so the same error twice still shows twice.
    emit(state.copyWith(photoError: () => null));
    if (photo.size > photoMaxBytes) {
      emit(state.copyWith(photoError: () => 'The photo must be 5 MB or less'));
      return;
    }
    emit(state.copyWith(photoUploading: true));
    try {
      final user = await _api.uploadAvatar(await photo.read());
      emit(state.copyWith(user: user, photoUploading: false));
      onPhotoChanged?.call(user);
    } on ApiException catch (e) {
      emit(state.copyWith(photoUploading: false, photoError: () => e.message));
    } catch (_) {
      emit(
        state.copyWith(
          photoUploading: false,
          photoError: () => "Couldn't upload the photo",
        ),
      );
    }
  }

  void nameChanged(String name) => emit(state.copyWith(name: name));

  void emailChanged(String email) => emit(state.copyWith(email: email));

  /// Drops the changes.
  void cancel() => emit(
    ProfileState(
      user: state.user,
      name: state.user.name,
      email: state.user.email ?? '',
    ),
  );

  /// A new name is saved; a new email first gets its code.
  Future<void> save() async {
    if (!state.canSave) return;
    emit(state.copyWith(saving: true));
    if (!state.emailChanged) return _finish();
    try {
      final wait = await _sendCode();
      emit(
        state.copyWith(
          saving: false,
          code: () => EmailCodeState(resendIn: wait),
        ),
      );
      _countDown();
    } on ApiException catch (e) {
      final aboutIt = e.status == 409 || e.status == 422;
      emit(
        state.copyWith(
          saving: false,
          emailError: aboutIt ? e.message : null,
          failure: aboutIt
              ? null
              : e.status == 429 || e.status == 503
              ? e.message
              : _couldnt,
        ),
      );
    } catch (_) {
      emit(state.copyWith(saving: false, failure: _couldnt));
    }
  }

  static const _couldnt = "Couldn't save your profile";

  /// Sends a code to the typed address; the seconds until the next one. When
  /// it is too soon and the last code went to this same address, that one
  /// still works.
  Future<int> _sendCode() async {
    final email = state.email.trim();
    var wait = _resendSeconds;
    try {
      await _api.sendEmailCode(email);
    } on ApiException catch (e) {
      final left = waitForCode(e.message);
      if (left == null || _codeSentTo != email) rethrow;
      wait = left;
    }
    _codeSentTo = email;
    return wait;
  }

  Future<void> verify(String code) => _withCode(() async {
    final user = await _api.confirmEmail(code.trim());
    _tick?.cancel();
    _codeSentTo = null;
    emit(state.copyWith(user: user, email: user.email, code: () => null));
    await _finish();
  });

  Future<void> resend() => _withCode(() async {
    final wait = await _sendCode();
    emit(state.copyWith(code: () => EmailCodeState(resendIn: wait)));
    _countDown();
  });

  /// Typing again clears the red.
  void codeEdited() {
    final code = state.code;
    if (code?.error == null) return;
    emit(state.copyWith(code: () => EmailCodeState(resendIn: code!.resendIn)));
  }

  /// Cancel, or the sheet pulled down: back to the form as it was typed.
  void closeCode() {
    _tick?.cancel();
    if (state.code != null) emit(state.copyWith(code: () => null));
  }

  /// Saves the name if it changed, and hands the user on.
  Future<void> _finish() async {
    try {
      final name = state.name.trim();
      final user = name == state.user.name
          ? state.user
          : await _api.rename(name);
      emit(ProfileState(user: user, name: user.name, email: user.email ?? ''));
      onSaved(user);
    } catch (_) {
      emit(state.copyWith(saving: false, failure: _couldnt));
    }
  }

  /// One call from the sheet: busy while it lasts, its refusal in the sheet.
  Future<void> _withCode(Future<void> Function() call) async {
    final before = state.code;
    if (before == null || before.busy) return;
    void show({String? error, bool busy = false, bool wrong = false}) {
      final now = state.code;
      // Closed in the meantime: nothing left to show it on.
      if (now == null) return;
      emit(
        state.copyWith(
          code: () => EmailCodeState(
            busy: busy,
            error: error,
            wrong: wrong,
            resendIn: now.resendIn,
          ),
        ),
      );
    }

    show(busy: true);
    try {
      await call();
    } on ApiException catch (e) {
      show(
        error: said(e.message),
        wrong: e.status == 422 || e.status == 410 || e.status == 409,
      );
    } catch (_) {
      show(error: "Can't reach the server");
    }
  }

  void _countDown() {
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (timer) {
      final code = state.code;
      final left = (code?.resendIn ?? 0) - 1;
      if (left <= 0) timer.cancel();
      if (code == null) return;
      // Kept as it was: a tick must not clear an error.
      emit(
        state.copyWith(
          code: () => EmailCodeState(
            busy: code.busy,
            error: code.error,
            wrong: code.wrong,
            resendIn: left < 0 ? 0 : left,
          ),
        ),
      );
    });
  }
}
