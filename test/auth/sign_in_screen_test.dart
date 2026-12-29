import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/auth/auth_api.dart';
import 'package:tasko/auth/sign_in_screen.dart';
import 'package:tasko/core/theme/app_colors.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/tasks/http_tasks_api.dart' show ApiException;
import 'package:tasko/tasks/models.dart';

/// Answers each call with [next]: null is yes, an exception a refusal.
class _Api extends AuthApi {
  ApiException? next;

  Future<void> _answer() async {
    if (next case final e?) throw e;
  }

  @override
  Future<(String, User)> logIn(String nik, String password) async {
    await _answer();
    return ('tok', const User(id: 1, name: 'Mira'));
  }

  @override
  Future<void> sendCode(String nik) => _answer();

  @override
  Future<String> checkCode(String nik, String code) async {
    await _answer();
    return 'once';
  }

  @override
  Future<void> savePassword(String nik, String token, String password) =>
      _answer();
}

/// v2-B43 and v2-B44: every frame `sign-in ! …` for mobile, in dark and light.
void main() {
  late _Api api;
  bool? remembered;

  Future<void> open(WidgetTester tester, [ThemeData? theme]) async {
    api = _Api();
    remembered = null;
    tester.view
      ..physicalSize = const Size(426, 930)
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? darkTheme,
        home: SignInScreen(
          api: api,
          onLogin: (_, _, {required remember}) => remembered = remember,
        ),
      ),
    );
  }

  Finder field(String key) => find.byKey(Key(key));
  Future<void> type(WidgetTester tester, String key, String text) async {
    await tester.enterText(field(key), text);
    await tester.pump();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pump();
    await tester.pump();
  }

  bool ready(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byType(FilledButton)).enabled;

  Color border(WidgetTester tester, String key) =>
      (tester.widget<TextField>(field(key)).decoration!.enabledBorder!
              as OutlineInputBorder)
          .borderSide
          .color;

  Future<void> toVerify(WidgetTester tester) async {
    await tap(tester, 'Forgot password?');
    await type(tester, 'nik', 'SI-000128');
    await tap(tester, 'Send code');
    expect(find.text('Enter code'), findsOneWidget);
  }

  Future<void> toNewPassword(WidgetTester tester) async {
    await toVerify(tester);
    await type(tester, 'code', '481923');
    await tap(tester, 'Verify');
    expect(find.text('Set new password'), findsOneWidget);
  }

  testWidgets('login: the frame’s places, and "Remember me"', (tester) async {
    await open(tester);
    expect(tester.getTopLeft(find.text('Tasko')), const Offset(15, 240));
    expect(tester.getSize(field('nik')).width, 396);
    expect(tester.getSize(find.byType(FilledButton)), const Size(396, 44));
    expect(find.text('Log in with your NIK and password.'), findsOneWidget);

    await type(tester, 'nik', 'SI-000128');
    await type(tester, 'password', 'secret');
    await tap(tester, 'Remember me');
    await tap(tester, 'Log in');
    expect(remembered, isFalse);
  });

  testWidgets('"Remember me" is on at first', (tester) async {
    await open(tester);
    await tap(tester, 'Log in');
    expect(remembered, isTrue);
  });

  testWidgets('a wrong login: both fields red, until typing', (tester) async {
    await open(tester);
    api.next = const ApiException(
      401,
      'These credentials do not match our records.',
    );
    await type(tester, 'nik', 'SI-000128');
    await tap(tester, 'Log in');
    expect(find.text('Credentials invalid'), findsOneWidget);
    expect(border(tester, 'nik'), AppColors.dark.actionDanger);
    expect(border(tester, 'password'), AppColors.dark.actionDanger);

    await type(tester, 'password', 'again');
    expect(find.text('Credentials invalid'), findsNothing);
    expect(border(tester, 'nik'), AppColors.dark.borderDefault);
  });

  testWidgets('locked, and on to a reset with the NIK filled in', (
    tester,
  ) async {
    await open(tester);
    api.next = const ApiException(
      423,
      'Too many attempts. Try again in 15 minutes.',
    );
    await type(tester, 'nik', 'SI-000128');
    await tap(tester, 'Log in');
    expect(find.text('Account locked'), findsOneWidget);
    expect(
      find.text('Too many attempts. Try again in 15 minutes.'),
      findsOneWidget,
    );
    await tap(tester, 'Reset password');
    expect(find.text('Forgot password'), findsOneWidget);
    expect(find.text('SI-000128'), findsOneWidget);
  });

  testWidgets('forgot: a NIK in the wrong shape', (tester) async {
    await open(tester);
    await tap(tester, 'Forgot password?');
    await type(tester, 'nik', '128');
    await tap(tester, 'Send code');
    expect(find.text('Enter a valid NIK (e.g. SI-000128)'), findsOneWidget);
    expect(border(tester, 'nik'), AppColors.dark.actionDanger);
  });

  testWidgets('code: Verify waits for a code, Resend for a minute', (
    tester,
  ) async {
    await open(tester);
    await toVerify(tester);
    expect(find.textContaining('If SI-000128 is registered'), findsOneWidget);
    expect(find.text('6 digits'), findsOneWidget);
    expect(find.text('Resend code in 60 s'), findsOneWidget);
    expect(ready(tester), isFalse);

    api.next = const ApiException(422, 'Incorrect code.');
    await type(tester, 'code', '000000');
    expect(ready(tester), isTrue);
    await tap(tester, 'Verify');
    expect(find.text('Incorrect code'), findsOneWidget);

    // The seconds run on under the error, which stays.
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Resend code in 59 s'), findsOneWidget);
    expect(find.text('Incorrect code'), findsOneWidget);
    await tester.pump(const Duration(seconds: 59));

    api.next = null;
    await tap(tester, 'Resend code');
    expect(find.text('Resend code in 60 s'), findsOneWidget);
    expect(find.text('Incorrect code'), findsNothing);
  });

  testWidgets('"No code? Contact HR" is plain text', (tester) async {
    await open(tester);
    await toVerify(tester);
    expect(
      find.ancestor(
        of: find.text('No code? Contact HR'),
        matching: find.byType(InkWell),
      ),
      findsNothing,
    );
  });

  testWidgets('expired: a new code once the minute is over', (tester) async {
    await open(tester);
    await toVerify(tester);
    api.next = const ApiException(410, 'That code has expired.');
    await type(tester, 'code', '000000');
    await tap(tester, 'Verify');
    expect(find.text('Code expired'), findsOneWidget);
    expect(find.text('Request a new code to continue.'), findsOneWidget);
    expect(ready(tester), isFalse);

    await tester.pump(const Duration(seconds: 60));
    expect(find.textContaining('Resend code'), findsNothing);
    expect(ready(tester), isTrue);
    api.next = null;
    await tap(tester, 'Send new code');
    expect(find.text('Enter code'), findsOneWidget);
  });

  testWidgets('new password: both the same, a leak, and changed', (
    tester,
  ) async {
    await open(tester);
    await toNewPassword(tester);
    expect(find.text('At least 12 characters.'), findsOneWidget);
    expect(ready(tester), isFalse);

    await type(tester, 'new-password', 'password1234');
    await type(tester, 'confirm-password', 'password123');
    expect(find.text('Passwords do not match'), findsOneWidget);
    expect(border(tester, 'confirm-password'), AppColors.dark.actionDanger);
    expect(border(tester, 'new-password'), AppColors.dark.borderDefault);
    expect(ready(tester), isFalse);

    api.next = const ApiException(
      422,
      'The given password has appeared in a data leak. '
      'Please choose a different password.',
    );
    await type(tester, 'confirm-password', 'password1234');
    await tap(tester, 'Save password');
    expect(
      find.text('This password was found in a data leak. Choose another one.'),
      findsOneWidget,
    );
    expect(border(tester, 'new-password'), AppColors.dark.actionDanger);

    api.next = null;
    await type(tester, 'new-password', 'a-brand-new-password');
    await type(tester, 'confirm-password', 'a-brand-new-password');
    await tap(tester, 'Save password');
    expect(find.text('Password changed'), findsOneWidget);
    await tap(tester, 'Back to sign in');
    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('SI-000128'), findsOneWidget);
  });

  testWidgets('back on the phone goes one form back, not out', (tester) async {
    await open(tester);
    await toVerify(tester);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump();
    expect(find.text('Forgot password'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump();
    expect(find.text('Log in'), findsOneWidget);
  });

  testWidgets('fits a small phone with the keyboard open and large text', (
    tester,
  ) async {
    await open(tester);
    tester.view
      ..physicalSize = const Size(320, 568)
      ..viewInsets = const FakeViewPadding(bottom: 260);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  for (final (name, theme, colors) in [
    ('dark', darkTheme, AppColors.dark),
    ('light', lightTheme, AppColors.light),
  ]) {
    testWidgets('$name: drawn from the $name tokens', (tester) async {
      await open(tester, theme);
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, colors.surfaceBase);
      expect(
        tester.widget<Text>(find.text('Tasko')).style?.color,
        colors.textStrong,
      );
    });
  }
}
