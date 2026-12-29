import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tasko/auth/auth_api.dart';
import 'package:tasko/auth/sign_in_cubit.dart';

/// v2-B42: signing in by NIK and resetting a password, against the answers
/// of tasko-app's `/api/v2`.
void main() {
  final calls = <(String, Map<String, dynamic>)>[];
  late (int, String) answer;
  bool? remembered;

  SignInCubit cubit() {
    calls.clear();
    remembered = null;
    final c = SignInCubit(
      onLogin: (_, _, {required remember}) => remembered = remember,
      api: AuthApi(
        baseUrl: 'http://x',
        client: MockClient((r) async {
          calls.add((r.url.path, jsonDecode(r.body) as Map<String, dynamic>));
          return http.Response(answer.$2, answer.$1);
        }),
      ),
    );
    addTearDown(c.close);
    return c;
  }

  Future<SignInCubit> atVerify() async {
    final c = cubit();
    answer = (204, '');
    await c.sendCode('SI-000128');
    expect(c.state.step, SignInStep.verify);
    return c;
  }

  Future<SignInCubit> atNewPassword() async {
    final c = await atVerify();
    answer = (200, '{"token":"once"}');
    await c.verify('481923');
    expect(c.state.step, SignInStep.newPassword);
    return c;
  }

  const user = '{"id":1,"name":"Mira","email":"m@x.y","avatar":null}';

  test('log in sends the NIK, and passes on "Remember me"', () async {
    final c = cubit();
    answer = (200, '{"token":"tok","user":$user}');
    await c.logIn(' SI-000128 ', 'secret', remember: false);
    expect(calls.single.$1, '/auth/login');
    expect(calls.single.$2, {'nik': 'SI-000128', 'password': 'secret'});
    expect(remembered, isFalse);
    expect(c.state.busy, isFalse);
  });

  test('a wrong login says so without saying which field', () async {
    final c = cubit();
    answer = (401, 'These credentials do not match our records.');
    await c.logIn('SI-000128', 'nope', remember: true);
    expect(c.state.step, SignInStep.login);
    expect(c.state.error, 'Credentials invalid');
    expect(c.state.wrong, isTrue);

    c.edited();
    expect(c.state.error, isNull);
    expect(c.state.wrong, isFalse);
  });

  test('other refusals keep the server’s words', () async {
    final c = cubit();
    answer = (403, 'Super admins use the web version of Tasko.');
    await c.logIn('SI-000001', 'secret', remember: true);
    expect(c.state.error, 'Super admins use the web version of Tasko.');
    expect(c.state.wrong, isFalse);
  });

  test('no server', () async {
    final c = SignInCubit(
      onLogin: (_, _, {required remember}) {},
      api: AuthApi(
        client: MockClient((_) async => throw http.ClientException('offline')),
      ),
    );
    addTearDown(c.close);
    await c.logIn('SI-000128', 'secret', remember: true);
    expect(c.state.error, "Can't reach the server");
    expect(c.state.wrong, isFalse);
    expect(c.state.busy, isFalse);
  });

  test('locked: how long, then reset with the same NIK, or back', () async {
    final c = cubit();
    answer = (423, 'Too many attempts. Try again in 15 minutes.');
    await c.logIn('SI-000128', 'nope', remember: true);
    expect(c.state.step, SignInStep.locked);
    expect(c.state.lockedFor, 'Too many attempts. Try again in 15 minutes.');

    c.forgot();
    expect(c.state.step, SignInStep.forgot);
    expect(c.state.nik, 'SI-000128');
    c.back();
    expect(c.state.step, SignInStep.login);
  });

  test('a NIK in the wrong shape is not sent', () async {
    final c = cubit()..forgot();
    for (final nik in ['128', 'si-000128', 'ana@x.y', '']) {
      await c.sendCode(nik);
      expect(c.state.error, 'Enter a valid NIK (e.g. SI-000128)');
    }
    expect(calls, isEmpty);
  });

  test('the whole reset: code, check, new password, back to login', () async {
    final c = await atNewPassword();
    answer = (204, '');
    await c.savePassword('a-brand-new-password');
    expect(c.state.step, SignInStep.changed);
    c.back();
    expect(c.state.step, SignInStep.login);
    expect(c.state.nik, 'SI-000128');
    expect(calls.map((c) => c.$1), [
      '/auth/password/code',
      '/auth/password/check',
      '/auth/password/reset',
    ]);
    expect(calls.map((c) => c.$2), [
      {'nik': 'SI-000128'},
      {'nik': 'SI-000128', 'code': '481923'},
      {'nik': 'SI-000128', 'token': 'once', 'password': 'a-brand-new-password'},
    ]);
  });

  test('asked again too soon: on to the code already sent', () async {
    final c = cubit()..forgot();
    answer = (429, 'You can ask for a new code in 42 seconds.');
    await c.sendCode('SI-000128');
    expect(c.state.step, SignInStep.verify);
    expect(c.state.resendIn, 42);
  });

  test('too many codes today, or too many calls: stays and says so', () async {
    final c = cubit()..forgot();
    for (final said in [
      'Too many codes today. Try again tomorrow.',
      'Too Many Attempts.',
    ]) {
      answer = (429, said);
      await c.sendCode('SI-000128');
      expect(c.state.step, SignInStep.forgot);
      expect(c.state.error, said);
    }
  });

  test('a wrong code stays; one that no longer works asks for a new', () async {
    final c = await atVerify();
    answer = (422, 'Incorrect code.');
    await c.verify('000000');
    expect(c.state.step, SignInStep.verify);
    expect(c.state.error, 'Incorrect code');

    answer = (410, 'That code has expired. Ask for a new one.');
    await c.verify('000000');
    expect(c.state.step, SignInStep.expired);

    // Still within the minute: waiting is all that helps.
    answer = (429, 'You can ask for a new code in 42 seconds.');
    await c.sendCode();
    expect(c.state.step, SignInStep.expired);
    expect(c.state.resendIn, 42);

    answer = (204, '');
    await c.sendCode();
    expect(c.state.step, SignInStep.verify);
  });

  test('a leaked password, in the hi-fi’s words, and corrected', () async {
    final c = await atNewPassword();
    answer = (
      422,
      'The given password has appeared in a data leak. '
          'Please choose a different password.',
    );
    await c.savePassword('password1234');
    expect(
      c.state.error,
      'This password was found in a data leak. Choose another one.',
    );
    answer = (204, '');
    await c.savePassword('a-brand-new-password');
    expect(c.state.step, SignInStep.changed);
  });

  test('waited too long with the new password: a new code', () async {
    final c = await atNewPassword();
    answer = (410, 'That code has expired. Ask for a new one.');
    await c.savePassword('a-brand-new-password');
    expect(c.state.step, SignInStep.expired);
  });
}
