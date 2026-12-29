import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/account/change_password_page.dart';
import 'package:tasko/auth/sign_in_screen.dart';
import 'package:tasko/auth/session_cubit.dart';
import 'package:tasko/core/theme/appearance_cubit.dart';
import 'package:tasko/main.dart';
import 'package:tasko/shell/app_shell.dart';
import 'package:tasko/tasks/fixture_tasks_api.dart';
import 'package:tasko/tasks/http_tasks_api.dart' show ApiException;
import 'package:tasko/tasks/models.dart';

import '../fixture.dart';

/// A login that expired: `/me` answers 401.
class _Expired extends FixtureTasksApi {
  _Expired(DateTime today) : super.fromJson(fixtureJson(), today: today);

  @override
  Future<User> me() async => throw const ApiException(401, 'Unauthorized');
}

/// v2-B6: the login gate, with must-change-password (v2-A4).
void main() {
  final today = DateTime(2026, 10, 7, 10);
  const storage = FlutterSecureStorage();

  /// The stored token names the viewer: `mira`, `hana`; `expired` is a 401.
  SessionCubit session() => SessionCubit(
    apiFor: (token, _) => token == 'expired'
        ? _Expired(today)
        : fixtureApi(today: today, viewer: token),
  );

  Future<String?> stored() => storage.read(key: 'token');

  group('the profile (v2-B12)', () {
    test('a saved name replaces the user, still logged in', () async {
      FlutterSecureStorage.setMockInitialValues({'token': 'mira'});
      final s = session();
      await s.start();
      s.userChanged(const User(id: 1, name: 'Mira L'));
      expect(s.state.status, SessionStatus.loggedIn);
      expect(s.state.user?.name, 'Mira L');
    });
  });

  group('start', () {
    test('no token: logged out', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final s = session();
      await s.start();
      expect(s.state.status, SessionStatus.loggedOut);
    });

    test('Mira’s token: logged in, with her user', () async {
      FlutterSecureStorage.setMockInitialValues({'token': 'mira'});
      final s = session();
      await s.start();
      expect(s.state.status, SessionStatus.loggedIn);
      expect(s.state.user?.name, 'Mira');
    });

    test('Hana’s token: she must change her password first', () async {
      FlutterSecureStorage.setMockInitialValues({'token': 'hana'});
      final s = session();
      await s.start();
      expect(s.state.status, SessionStatus.mustChangePassword);
    });

    test('an expired token: logged out, and the token is forgotten', () async {
      FlutterSecureStorage.setMockInitialValues({'token': 'expired'});
      final s = session();
      await s.start();
      expect(s.state.status, SessionStatus.loggedOut);
      expect(await stored(), isNull);
    });
  });

  group('after start', () {
    setUp(() => FlutterSecureStorage.setMockInitialValues({}));

    test('Hana logs in, must change, changes, and is in', () async {
      final s = session();
      await s.start();
      final hana = await fixtureApi(today: today, viewer: 'hana').me();
      await s.loggedIn('hana', hana);
      expect(s.state.status, SessionStatus.mustChangePassword);
      expect(await stored(), 'hana');

      await expectLater(
        s.changePassword('wrong', 'new-password'),
        throwsA(isA<ApiException>()),
      );
      expect(s.state.status, SessionStatus.mustChangePassword);

      await s.changePassword('password', 'new-password');
      expect(s.state.status, SessionStatus.loggedIn);
    });

    test('without "Remember me", the login is not stored', () async {
      FlutterSecureStorage.setMockInitialValues({'token': 'old'});
      final s = session();
      final mira = await fixtureApi(today: today).me();
      await s.loggedIn('mira', mira, remember: false);
      expect(s.state.status, SessionStatus.loggedIn);
      expect(await stored(), isNull);
    });

    test('the server’s must-change signal leaves the shell', () async {
      final s = session();
      await s.loggedIn('mira', await fixtureApi(today: today).me());
      expect(s.state.status, SessionStatus.loggedIn);
      s.passwordChangeRequired();
      expect(s.state.status, SessionStatus.mustChangePassword);
    });

    test('a 401 logs out', () async {
      final s = session();
      await s.loggedIn('mira', await fixtureApi(today: today).me());
      await s.unauthorized();
      expect(s.state.status, SessionStatus.loggedOut);
      expect(await stored(), isNull);
    });

    test('log out works from each state', () async {
      for (final viewer in ['mira', 'hana']) {
        final s = session();
        final user = await fixtureApi(today: today, viewer: viewer).me();
        await s.loggedIn(viewer, user);
        await s.forget();
        expect(s.state.status, SessionStatus.loggedOut, reason: viewer);
      }
    });
  });

  testWidgets('Hana never sees the shell until she changes her password', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({'token': 'hana'});
    final s = session();
    await s.start();
    await tester.pumpWidget(
      BlocProvider(
        create: (_) => AppearanceCubit(),
        child: TaskoApp(session: s),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ChangePasswordPage), findsOneWidget);
    expect(find.byType(AppShell), findsNothing);
    expect(find.byType(SignInScreen), findsNothing);

    await tester.enterText(
      find.byKey(const Key('current-password')),
      'password',
    );
    await tester.enterText(
      find.byKey(const Key('new-password')),
      'new-password',
    );
    await tester.enterText(
      find.byKey(const Key('confirm-password')),
      'new-password',
    );
    await tester.pump(); // Update turns on once the fields are valid
    await tester.tap(find.text('Update password'));
    await tester.pumpAndSettle();
    expect(find.byType(AppShell), findsOneWidget);
    expect(find.byType(ChangePasswordPage), findsNothing);
  });
}
