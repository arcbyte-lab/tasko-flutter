import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../tasks/http_tasks_api.dart' show ApiException;
import '../tasks/models.dart';
import '../tasks/tasks_api.dart';

enum SessionStatus { reading, loggedOut, mustChangePassword, loggedIn }

/// Who is logged in, and where the app may go (v2-B6). [api] is set in
/// [SessionStatus.mustChangePassword] and [SessionStatus.loggedIn].
class SessionState {
  const SessionState(this.status, {this.api, this.user});

  final SessionStatus status;
  final TasksApi? api;

  /// Null when the server could not be asked at start (offline).
  final User? user;
}

/// The login gate. A stored token is checked with `/me`; a user who must
/// change their password (v2-A4) goes to the change-password page and
/// nowhere else until it is changed. A 401 anywhere logs out.
class SessionCubit extends Cubit<SessionState> {
  SessionCubit({
    required this.apiFor,
    this.storage = const FlutterSecureStorage(),
  }) : super(const SessionState(SessionStatus.reading));

  /// Builds the API for a token; it calls [unauthorized] on a 401 and
  /// [passwordChangeRequired] on the server's 403 (v2-B3).
  final TasksApi Function(String token, SessionCubit session) apiFor;
  final FlutterSecureStorage storage;
  static const _key = 'token';

  String? _token;

  /// The token the current [SessionState.api] carries.
  String? get token => _token;

  @override
  void emit(SessionState state) {
    if (!isClosed) super.emit(state);
  }

  /// At launch: the stored token, if any, checked with `/me`.
  Future<void> start() async {
    final token = await storage.read(key: _key);
    if (token == null) return emit(const SessionState(SessionStatus.loggedOut));
    final api = apiFor(token, this);
    _token = token;
    try {
      _enter(api, await api.me());
    } on ApiException catch (e) {
      if (e.status == 401) return forget();
      // ponytail: any other refusal at start trusts the token; the screens
      // show their own errors.
      emit(SessionState(SessionStatus.loggedIn, api: api));
    } catch (_) {
      // Offline: trust the token, as before v2-B6.
      emit(SessionState(SessionStatus.loggedIn, api: api));
    }
  }

  /// The login screen accepted the NIK and password. [remember] false: the
  /// token isn't stored, so the login ends when the app closes.
  Future<void> loggedIn(String token, User user, {bool remember = true}) async {
    if (remember) {
      await storage.write(key: _key, value: token);
    } else {
      await storage.delete(key: _key);
    }
    _token = token;
    _enter(apiFor(token, this), user);
  }

  void _enter(TasksApi api, User user) => emit(
    SessionState(
      user.mustChangePassword
          ? SessionStatus.mustChangePassword
          : SessionStatus.loggedIn,
      api: api,
      user: user,
    ),
  );

  /// The server's 403 `password_change_required`.
  void passwordChangeRequired() {
    final api = state.api;
    if (api == null) return;
    emit(
      SessionState(
        SessionStatus.mustChangePassword,
        api: api,
        user: state.user,
      ),
    );
  }

  /// Throws the server's refusal (a wrong current password, a short new one)
  /// for the page to show; stays on the page then.
  Future<void> changePassword(String current, String newPassword) async {
    final api = state.api!;
    await api.changePassword(current, newPassword);
    _enter(api, await api.me());
  }

  /// The profile was saved with the same email: the new name everywhere.
  void userChanged(User user) =>
      emit(SessionState(state.status, api: state.api, user: user));

  /// A 401: the login expired or was ended elsewhere.
  Future<void> unauthorized() => forget();

  /// Back to login: the stored token is deleted.
  Future<void> forget() async {
    _token = null;
    await storage.delete(key: _key);
    emit(const SessionState(SessionStatus.loggedOut));
  }
}
