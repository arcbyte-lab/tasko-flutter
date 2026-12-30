import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/account/account_tab.dart';
import 'package:tasko/account/edit_profile_page.dart';
import 'package:tasko/auth/session_cubit.dart';
import 'package:tasko/core/theme/app_colors.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/core/theme/appearance_cubit.dart';
import 'package:tasko/tasks/fixture_tasks_api.dart';
import 'package:tasko/tasks/home_cubit.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/tasks_api.dart';

import '../fixture.dart';

/// A server that answers `PATCH /me` when [answer] completes.
class _Slow extends FixtureTasksApi {
  _Slow() : super.fromJson(fixtureJson(), today: DateTime(2026, 10, 7));

  final answer = Completer<void>();

  @override
  Future<User> rename(String name) async {
    await answer.future;
    return super.rename(name);
  }
}

/// v2-B15: Edit profile (`account ! edit-profile-page`) from My Account, on
/// ProfileCubit (v2-B12), every variant in dark and light.
void main() {
  final today = DateTime(2026, 10, 7);

  for (final (mode, theme, colors) in [
    ('dark', darkTheme, AppColors.dark),
    ('light', lightTheme, AppColors.light),
  ]) {
    group(mode, () {
      late SessionCubit session;

      /// My Account as the shell hosts it, then Edit profile opened.
      Future<FixtureTasksApi> open(
        WidgetTester tester, {
        String viewer = 'mira',
        FixtureTasksApi? api,
      }) async {
        tester.view.physicalSize = const Size(426 * 3, 930 * 3);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        FlutterSecureStorage.setMockInitialValues({'token': viewer});
        final a = api ?? fixtureApi(today: today, viewer: viewer);
        session = SessionCubit(apiFor: (_, _) => a);
        await session.start();
        await tester.pumpWidget(
          MultiBlocProvider(
            providers: [
              BlocProvider(create: (_) => AppearanceCubit()),
              BlocProvider.value(value: session),
              BlocProvider(
                create: (_) => HomeCubit(a, now: () => today)..load(),
              ),
            ],
            child: MaterialApp(
              theme: theme,
              home: RepositoryProvider<TasksApi>.value(
                value: a,
                child: Scaffold(
                  body: BlocBuilder<HomeCubit, HomeState>(
                    builder: (_, s) =>
                        AccountTab(onLogOut: () {}, user: s.user, tabs: s.tabs),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Edit profile'));
        await tester.pumpAndSettle();
        return a;
      }

      Finder field(String key) => find.byKey(Key(key));
      String text(WidgetTester tester, String key) =>
          tester.widget<TextField>(field(key)).controller!.text;
      FilledButton save(WidgetTester tester) => tester.widget<FilledButton>(
        find.ancestor(
          of: find.textContaining(RegExp('Save changes|Saving')),
          matching: find.byType(FilledButton),
        ),
      );

      testWidgets('as loaded: the photo row, the fields, the role read-only', (
        tester,
      ) async {
        await open(tester);
        expect(find.byType(EditProfilePage), findsOneWidget);
        expect(find.text('Edit profile'), findsOneWidget);
        expect(find.text('Change photo'), findsOneWidget);
        expect(find.text('JPG or PNG, up to 5 MB'), findsOneWidget);
        expect(text(tester, 'profile-name'), 'Mira');
        expect(text(tester, 'profile-email'), 'mira@arcbyte.dev');
        expect(find.text('ROLE AND DIVISION'), findsOneWidget);
        expect(find.text('Member @tech'), findsOneWidget);
        expect(find.text('Set by your admin.'), findsOneWidget);
        expect(
          tester.widget<Text>(find.text('Member @tech')).style!.color,
          colors.textMuted,
        );
        expect(find.text('M'), findsOneWidget, reason: 'the initial');
        expect(save(tester).onPressed, isNull, reason: 'nothing changed');
      });

      testWidgets('edited: Save turns on, and off for an empty name', (
        tester,
      ) async {
        await open(tester);
        await tester.enterText(field('profile-name'), 'Mira Lestari');
        await tester.pump();
        expect(save(tester).onPressed, isNotNull);
        await tester.enterText(field('profile-name'), '  ');
        await tester.pump();
        expect(save(tester).onPressed, isNull);
      });

      testWidgets('a saved name reaches My Account, with a toast', (
        tester,
      ) async {
        await open(tester);
        await tester.enterText(field('profile-name'), 'Mira Lestari');
        await tester.pump();
        await tester.tap(find.text('Save changes'));
        await tester.pumpAndSettle();
        expect(find.byType(EditProfilePage), findsNothing);
        expect(find.text('My Account'), findsOneWidget);
        expect(find.text('Mira Lestari'), findsOneWidget);
        expect(find.text('Profile updated'), findsOneWidget);
        expect(session.state.user?.name, 'Mira Lestari');
        await tester.pump(const Duration(seconds: 5)); // the toast leaves
      });

      testWidgets('saving: the button says so and waits', (tester) async {
        final api = _Slow();
        await open(tester, api: api);
        await tester.enterText(field('profile-name'), 'Mira L');
        await tester.pump();
        await tester.tap(find.text('Save changes'));
        await tester.pump();
        expect(find.text('Saving…'), findsOneWidget);
        expect(save(tester).onPressed, isNull);
        api.answer.complete();
        await tester.pumpAndSettle();
        expect(find.byType(EditProfilePage), findsNothing);
        await tester.pump(const Duration(seconds: 5));
      });

      testWidgets('email taken: shown under the field, gone on the next edit', (
        tester,
      ) async {
        await open(tester);
        await tester.enterText(field('profile-email'), 'ana@arcbyte.dev');
        await tester.pump();
        await tester.tap(find.text('Save changes'));
        await tester.pumpAndSettle();
        expect(find.byType(EditProfilePage), findsOneWidget);
        expect(find.text('That email is already in use'), findsOneWidget);
        expect(
          tester
              .widget<Text>(find.text('That email is already in use'))
              .style!
              .color,
          colors.tintRedText,
        );
        await tester.enterText(field('profile-email'), 'ana2@arcbyte.dev');
        await tester.pump();
        expect(find.text('That email is already in use'), findsNothing);
      });

      Future<void> askCode(WidgetTester tester) async {
        await tester.enterText(field('profile-email'), 'mira.l@arcbyte.dev');
        await tester.pump();
        await tester.tap(find.text('Save changes'));
        await tester.pumpAndSettle(const Duration(milliseconds: 100));
        expect(find.text('CHECK YOUR NEW EMAIL'), findsOneWidget);
      }

      bool verifyOn(WidgetTester tester) => tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Verify'))
          .enabled;

      testWidgets('a new email: its code, then both are saved', (tester) async {
        await open(tester);
        await tester.enterText(field('profile-name'), 'Mira L');
        await askCode(tester);
        expect(
          find.text(
            'Enter the 6-digit code sent to mira.l@arcbyte.dev. '
            'It expires in 10 minutes.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('Resend code in'), findsOneWidget);
        expect(verifyOn(tester), isFalse);
        expect(session.state.user?.email, 'mira@arcbyte.dev');

        await tester.enterText(field('email-code'), '000000');
        await tester.pump();
        await tester.tap(find.text('Verify'));
        await tester.pump();
        expect(find.text('Incorrect code'), findsOneWidget);

        await tester.enterText(field('email-code'), '481923');
        await tester.pump();
        expect(find.text('Incorrect code'), findsNothing);
        await tester.tap(find.text('Verify'));
        await tester.pumpAndSettle();
        expect(find.text('CHECK YOUR NEW EMAIL'), findsNothing);
        expect(find.text('My Account'), findsOneWidget);
        expect(find.text('Profile updated'), findsOneWidget);
        expect(session.state.status, SessionStatus.loggedIn);
        expect(session.state.user?.email, 'mira.l@arcbyte.dev');
        expect(session.state.user?.name, 'Mira L');
        await tester.pump(const Duration(seconds: 5));
      });

      testWidgets('Cancel on the code: back to the form, nothing saved', (
        tester,
      ) async {
        final api = await open(tester);
        await tester.enterText(field('profile-name'), 'Mira L');
        await askCode(tester);
        await tester.tap(find.text('Cancel').last);
        await tester.pumpAndSettle();
        expect(find.byType(EditProfilePage), findsOneWidget);
        expect(text(tester, 'profile-email'), 'mira.l@arcbyte.dev');
        expect((await api.me()).name, 'Mira');
      });

      testWidgets('pulled down or tapped away, only the sheet closes', (
        tester,
      ) async {
        await open(tester);
        await askCode(tester);
        await tester.tapAt(const Offset(200, 60));
        await tester.pumpAndSettle();
        expect(find.text('CHECK YOUR NEW EMAIL'), findsNothing);
        expect(find.byType(EditProfilePage), findsOneWidget);
        expect(save(tester).onPressed, isNotNull);
      });

      testWidgets('Cancel drops the changes and goes back', (tester) async {
        await open(tester);
        await tester.enterText(field('profile-name'), 'Someone else');
        await tester.pump();
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.text('My Account'), findsOneWidget);
        expect(find.text('Mira'), findsOneWidget);
        expect(find.text('Someone else'), findsNothing);
      });

      testWidgets('a long name and email fit their fields', (tester) async {
        await open(tester, viewer: 'rangga');
        expect(
          text(tester, 'profile-name'),
          'Rangga Aditya Pratama Wijayakusuma',
        );
        expect(
          text(tester, 'profile-email'),
          'rangga.aditya.pratama.wijayakusuma@arcbyte.dev',
        );
        expect(tester.takeException(), isNull, reason: 'no overflow');
      });
    });
  }
}
