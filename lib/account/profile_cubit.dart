import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/late_answers.dart';
import '../tasks/http_tasks_api.dart' show ApiException;
import '../tasks/models.dart';
import '../tasks/tasks_api.dart';

/// A photo picked from the phone: its size, and its bytes once wanted.
typedef PickedPhoto = ({int size, Future<List<int>> Function() read});

/// Loose on purpose, as the server's: an @ with something either side and a
/// dot after it.
bool isValidEmail(String s) =>
    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(s);

class ProfileState {
  const ProfileState({
    required this.user,
    required this.name,
    required this.email,
    this.saving = false,
    this.emailTaken = false,
    this.failed = false,
    this.photoUploading = false,
    this.photoError,
  });

  /// As loaded: what Cancel goes back to.
  final User user;
  final String name;
  final String email;
  final bool saving;

  /// The server's 409: shown under the email field.
  final bool emailTaken;

  /// Any other failure; the page toasts and keeps the form.
  final bool failed;

  /// A photo is on its way up (v2-B13).
  final bool photoUploading;

  /// Why the last photo wasn't taken; the page toasts it. The old photo stays.
  final String? photoError;

  bool get nameValid => name.trim().isNotEmpty;
  bool get emailValid => isValidEmail(email.trim());
  bool get changed =>
      name.trim() != user.name || email.trim() != (user.email ?? '');
  bool get canSave => changed && nameValid && emailValid && !saving;

  ProfileState copyWith({
    User? user,
    String? name,
    String? email,
    bool? saving,
    bool? emailTaken,
    bool? failed,
    bool? photoUploading,
    String? Function()? photoError,
  }) => ProfileState(
    user: user ?? this.user,
    name: name ?? this.name,
    email: email ?? this.email,
    saving: saving ?? this.saving,
    emailTaken: emailTaken ?? this.emailTaken,
    failed: failed ?? this.failed,
    photoUploading: photoUploading ?? this.photoUploading,
    photoError: photoError != null ? photoError() : this.photoError,
  );
}

/// Edit profile's form (v2-B12, 0031): the name and email as typed. Saving
/// with a new email signs out, since the server ended every login (0039):
/// [onEmailChanged] gets the new email. Otherwise [onSaved] gets the new user.
/// A new photo uploads at once and [onPhotoChanged] gets the user with it,
/// without leaving the page (v2-B13).
class ProfileCubit extends Cubit<ProfileState> with LateAnswers<ProfileState> {
  ProfileCubit(
    this._api,
    User user, {
    required this.onSaved,
    required this.onEmailChanged,
    this.onPhotoChanged,
  }) : super(
         ProfileState(user: user, name: user.name, email: user.email ?? ''),
       );

  final TasksApi _api;
  final void Function(User user) onSaved;
  final void Function(String email) onEmailChanged;
  final void Function(User user)? onPhotoChanged;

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

  void nameChanged(String name) =>
      emit(state.copyWith(name: name, failed: false));

  void emailChanged(String email) =>
      emit(state.copyWith(email: email, emailTaken: false, failed: false));

  /// Drops the changes.
  void cancel() => emit(
    ProfileState(
      user: state.user,
      name: state.user.name,
      email: state.user.email ?? '',
    ),
  );

  Future<void> save() async {
    if (!state.canSave) return;
    final s = state;
    final name = s.name.trim();
    final email = s.email.trim();
    emit(s.copyWith(saving: true, failed: false, emailTaken: false));
    try {
      final user = await _api.updateMe(
        name: name == s.user.name ? null : name,
        email: email == s.user.email ? null : email,
      );
      // The same address in another case isn't a change on the server either.
      if (email.toLowerCase() != (s.user.email ?? '').toLowerCase()) {
        return onEmailChanged(email);
      }
      emit(ProfileState(user: user, name: user.name, email: user.email ?? ''));
      onSaved(user);
    } on ApiException catch (e) {
      emit(
        state.copyWith(
          saving: false,
          emailTaken: e.status == 409,
          failed: e.status != 409,
        ),
      );
    } catch (_) {
      emit(state.copyWith(saving: false, failed: true));
    }
  }
}
