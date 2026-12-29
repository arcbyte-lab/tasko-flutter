import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:http/http.dart' show ClientException;

import 'account/change_password_page.dart';
import 'auth/sign_in_screen.dart';
import 'auth/session_cubit.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/appearance_cubit.dart';
import 'core/toast.dart';
import 'tasks/home_cubit.dart';
import 'tasks/http_tasks_api.dart';
import 'shell/app_shell.dart';
import 'tasks/tasks_api.dart';

final _navigator = GlobalKey<NavigatorState>();

Future<void> main() async {
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('$error\n$stack');
    return toastError(_navigator.currentState?.overlay, error);
  };
  WidgetsFlutterBinding.ensureInitialized();
  // Read before the first frame, so a stored Light doesn't flash Dark.
  final appearance = AppearanceCubit();
  await appearance.load();
  runApp(BlocProvider.value(value: appearance, child: const TaskoApp()));
}

/// Shows an error no screen handled, so nothing fails silently: the
/// server's message for a refused change (409, 422, …), "can't reach the
/// server" offline. A 401 shows nothing; the app is already back at login.
/// False when there is nowhere to show it yet.
bool toastError(OverlayState? overlay, Object error) {
  if (overlay == null) return false;
  final text = switch (error) {
    ApiException(status: 401) => null,
    ApiException(:final message) => message,
    ClientException() => "Can't reach the server",
    _ => 'Something went wrong',
  };
  if (text != null) showToastOn(overlay, text, error: true);
  return true;
}

/// The screen for the session (v2-B6): login, the password change a user
/// must make first, or the shell.
class TaskoApp extends StatefulWidget {
  const TaskoApp({super.key, this.session});

  /// Tests pass one built on a fake; the app builds its own on Tasko-API.
  final SessionCubit? session;

  @override
  State<TaskoApp> createState() => _TaskoAppState();
}

class _TaskoAppState extends State<TaskoApp> {
  late final SessionCubit _session =
      widget.session ??
      (SessionCubit(
        apiFor: (token, session) => HttpTasksApi(
          token,
          onUnauthorized: session.unauthorized,
          onPasswordChangeRequired: session.passwordChangeRequired,
        ),
      )..start());

  @override
  void dispose() {
    if (widget.session == null) _session.close();
    super.dispose();
  }

  Future<void> _logOut() async {
    final api = _session.state.api;
    await _session.forget();
    // The token is gone here anyway.
    if (api is HttpTasksApi) await api.logout().catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _session,
      child: BlocConsumer<SessionCubit, SessionState>(
        // Leaving the shell closes whatever is open over it, sheets too.
        listenWhen: (a, b) =>
            a.status == SessionStatus.loggedIn &&
            b.status != SessionStatus.loggedIn,
        listener: (_, _) => _navigator.currentState?.popUntil((r) => r.isFirst),
        builder: (context, session) => MaterialApp(
          title: 'Tasko',
          debugShowCheckedModeBanner: false,
          // System follows the phone, live: MaterialApp picks darkTheme or
          // lightTheme from the platform brightness and rebuilds on change.
          theme: lightTheme,
          darkTheme: darkTheme,
          themeMode: context.watch<AppearanceCubit>().state,
          // v2 is the base theme for every screen (v2-B4); the v1 screens
          // that are left wrap themselves in V1Screen until restyled.
          navigatorKey: _navigator,
          home: switch (session.status) {
            SessionStatus.reading => const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            ),
            SessionStatus.loggedOut => SignInScreen(onLogin: _session.loggedIn),
            SessionStatus.mustChangePassword => ChangePasswordPage(
              forced: true,
              onChange: _session.changePassword,
              onLogOut: _logOut,
            ),
            SessionStatus.loggedIn => RepositoryProvider<TasksApi>.value(
              key: ValueKey(_session.token),
              value: session.api!,
              child: BlocProvider(
                create: (_) => HomeCubit(session.api!)..load(),
                child: AppShell(onLogOut: _logOut),
              ),
            ),
          },
        ),
      ),
    );
  }
}
