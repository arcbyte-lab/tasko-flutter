import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/account/account_tab.dart';
import 'package:tasko/account/change_password_page.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/core/theme/appearance_cubit.dart';
import 'package:tasko/tasks/http_tasks_api.dart' show ApiException;
import 'package:tasko/tasks/tasks_api.dart';
import 'package:tasko/widgets/back_pill.dart';
import 'package:tasko/widgets/labeled_field.dart';

import '../fixture.dart';

/// v2-B7: change password, frame `account ! change-password-page`, from
/// Account and forced by the login gate.
void main() {
  final today = DateTime(2026, 10, 7, 10);

  for (final (mode, theme) in [('dark', darkTheme), ('light', lightTheme)]) {
    group(mode, () {
      late int backs, logOuts;

      Future<void> show(WidgetTester tester, {bool forced = false}) async {
        backs = 0;
        logOuts = 0;
        tester.view.physicalSize = const Size(393 * 3, 852 * 3);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final api = fixtureApi(today: today, viewer: 'hana');
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: ChangePasswordPage(
              forced: forced,
              onChange: api.changePassword,
              onBack: forced ? null : () => backs++,
              onLogOut: forced ? () => logOuts++ : null,
            ),
          ),
        );
      }

      Future<void> fill(
        WidgetTester tester,
        String current,
        String next,
        String confirm,
      ) async {
        await tester.enterText(
          find.byKey(const Key('current-password')),
          current,
        );
        await tester.enterText(find.byKey(const Key('new-password')), next);
        await tester.enterText(
          find.byKey(const Key('confirm-password')),
          confirm,
        );
        await tester.pump();
      }

      bool updateOn(WidgetTester tester) =>
          tester
              .widget<FilledButton>(
                find.ancestor(
                  of: find.text('Update password'),
                  matching: find.byType(FilledButton),
                ),
              )
              .onPressed !=
          null;

      testWidgets('the three fields, the hint, and Update off until valid', (
        tester,
      ) async {
        await show(tester);
        for (final label in [
          'CURRENT PASSWORD',
          'NEW PASSWORD',
          'CONFIRM NEW PASSWORD',
        ]) {
          expect(find.text(label), findsOneWidget);
        }
        expect(find.text('At least 12 characters.'), findsOneWidget);
        expect(updateOn(tester), isFalse); // empty

        await fill(tester, 'password', 'short', 'short');
        expect(updateOn(tester), isFalse); // too short
        await fill(tester, 'password', 'new-password', 'new-passw0rd');
        expect(updateOn(tester), isFalse);
        expect(find.text("The new passwords don't match."), findsOneWidget);
        await fill(tester, 'password', 'new-password', 'new-password');
        expect(updateOn(tester), isTrue);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a wrong current password shows the server’s message', (
        tester,
      ) async {
        await show(tester);
        await fill(tester, 'not-it', 'new-password', 'new-password');
        await tester.tap(find.text('Update password'));
        await tester.pump();
        expect(find.text('The current password is wrong'), findsOneWidget);
        expect(backs, 0);
      });

      testWidgets('each refusal stands under the field it is about', (
        tester,
      ) async {
        await show(tester);
        ApiException? refusal;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: ChangePasswordPage(
              onChange: (_, _) async => throw refusal!,
              onBack: () {},
            ),
          ),
        );
        String? under(String key) => tester
            .widget<LabeledField>(
              find.ancestor(
                of: find.byKey(Key(key)),
                matching: find.byType(LabeledField),
              ),
            )
            .error;
        Future<void> refuse(ApiException e) async {
          refusal = e;
          await fill(tester, 'password', 'password12345', 'password12345');
          await tester.tap(find.text('Update password'));
          await tester.pump();
        }

        await refuse(const ApiException(401, 'The current password is wrong'));
        expect(under('current-password'), 'The current password is wrong');
        expect(under('new-password'), isNull);

        await refuse(
          const ApiException(
            400,
            'The given new password has appeared in a data leak. Please choose '
            'a different new password.',
          ),
        );
        expect(under('current-password'), isNull);
        expect(
          under('new-password'),
          'This password was found in a data leak. Choose another one.',
        );

        await refuse(const ApiException(500, 'Internal Server Error'));
        expect(under('new-password'), isNull);
        expect(find.text('Internal Server Error'), findsOneWidget);
      });

      testWidgets('from Account: Cancel and a change both go back', (
        tester,
      ) async {
        await show(tester);
        expect(find.byType(BackPill), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        expect(backs, 1);

        await fill(tester, 'password', 'new-password', 'new-password');
        await tester.tap(find.text('Update password'));
        await tester.pump();
        expect(backs, 2);
      });

      testWidgets('forced: no way back, only Log out', (tester) async {
        await show(tester, forced: true);
        expect(find.byType(BackPill), findsNothing);
        expect(find.text('Cancel'), findsNothing);
        expect(
          find.text('Choose a new password before you go on.'),
          findsOneWidget,
        );
        await tester.tap(find.text('Log out'));
        expect(logOuts, 1);
      });
    });
  }

  testWidgets('Account’s Change password row opens it, and back returns', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      BlocProvider(
        create: (_) => AppearanceCubit(),
        child: MaterialApp(
          theme: darkTheme,
          home: RepositoryProvider<TasksApi>.value(
            value: fixtureApi(today: today),
            child: Scaffold(body: AccountTab(onLogOut: () {})),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Change password'));
    await tester.pumpAndSettle();
    expect(find.byType(ChangePasswordPage), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(ChangePasswordPage), findsNothing);
    expect(find.text('Change password'), findsOneWidget);
  });
}
