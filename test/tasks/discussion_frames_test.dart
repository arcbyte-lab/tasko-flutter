import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/shell/app_shell.dart';
import 'package:tasko/shell/nav_bar.dart';
import 'package:tasko/tasks/discussion_cubit.dart';
import 'package:tasko/tasks/fixture_tasks_api.dart';
import 'package:tasko/tasks/home_cubit.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/screens/discussion_screen.dart';
import 'package:tasko/tasks/tasks_api.dart';

import '../fixture.dart';

/// v2-B29: Discussion's list, conversation and the nav bar's dot against
/// their frames, on the fixture's F6 cases (v2-A19), in dark and light.
void main() {
  final today = DateTime(2026, 10, 7, 10);
  late FixtureTasksApi api;

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  /// The app as Mira, on Discussion.
  Future<void> openList(WidgetTester tester, ThemeData theme) async {
    phone(tester);
    api = fixtureApi(today: today);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: RepositoryProvider<TasksApi>.value(
          value: api,
          child: BlocProvider(
            create: (_) => HomeCubit(api, now: () => today)..load(),
            child: AppShell(onLogOut: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Discussion'));
    await tester.pumpAndSettle();
  }

  bool navDot(WidgetTester tester) => tester
      .widget<Badge>(find.byKey(const Key('nav-unread-dot')))
      .isLabelVisible;

  Future<void> pumpView(
    WidgetTester tester,
    ThemeData theme,
    Widget child,
  ) async {
    phone(tester);
    await tester.pumpWidget(MaterialApp(theme: theme, home: child));
    await tester.pump();
  }

  for (final (mode, theme) in [('dark', darkTheme), ('light', lightTheme)]) {
    group(mode, () {
      testWidgets('the list: 2 UNREAD, the dots, "You: …", a long row', (
        tester,
      ) async {
        await openList(tester, theme);
        expect(find.text('2 UNREAD'), findsOneWidget);
        expect(find.byKey(const Key('unread-dot')), findsNWidgets(2));
        expect(find.text('You: Looks good from my side.'), findsOneWidget);
        expect(find.textContaining('Reconcile the onboarding'), findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(navDot(tester), isTrue);
      });

      testWidgets('a thread over days: pills, "You", then read on return', (
        tester,
      ) async {
        await openList(tester, theme);
        await tester.tap(find.text('Fix the broken sign-up link'));
        await tester.pumpAndSettle();
        expect(find.text('Start of conversation'), findsOneWidget);
        expect(find.text('You'), findsOneWidget);
        expect(find.text('Write a comment…'), findsOneWidget);
        expect(find.text('No discussions yet'), findsNothing);
        // Its two days, each under a pill.
        expect(find.text('Oct 4'), findsOneWidget);
        expect(find.text('Today'), findsOneWidget);

        await tester.tap(find.text('DISCUSSION'));
        await tester.pumpAndSettle();
        expect(find.text('1 UNREAD'), findsOneWidget);
        expect(navDot(tester), isTrue);

        await tester.tap(find.text('Reply to the design review'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('DISCUSSION'));
        await tester.pumpAndSettle();
        expect(find.text('7 DISCUSSIONS'), findsOneWidget);
        expect(navDot(tester), isFalse, reason: 'nothing unread');
      });

      testWidgets('a long comment wraps; a reply lands at the bottom', (
        tester,
      ) async {
        await openList(tester, theme);
        await tester.tap(find.textContaining('Reconcile the onboarding'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.enterText(
          find.widgetWithText(TextField, 'Write a comment…'),
          'Thanks, I will ask.',
        );
        await tester.tap(find.byTooltip('Send'));
        await tester.pumpAndSettle();
        expect(find.text('Thanks, I will ask.'), findsOneWidget);
      });

      testWidgets('the cancelled project’s thread reads, with no composer', (
        tester,
      ) async {
        await openList(tester, theme);
        await tester.scrollUntilVisible(
          find.text('Migrate CMS users'),
          100,
          scrollable: find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await tester.tap(find.text('Migrate CMS users'));
        await tester.pumpAndSettle();
        expect(
          find.text('Stopping this: the CMS is being retired.'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('read-only-note')), findsOneWidget);
        expect(find.text('Write a comment…'), findsNothing);
      });

      testWidgets('no search hits say so', (tester) async {
        await openList(tester, theme);
        await tester.enterText(find.byType(TextField), 'nothing like this');
        await tester.pumpAndSettle();
        expect(
          find.text('No discussions match “nothing like this”.'),
          findsOneWidget,
        );
      });

      testWidgets('empty, loading and a failed load', (tester) async {
        Widget view(DiscussionList? list, {bool failed = false}) => Scaffold(
          body: DiscussionListView(
            list: list,
            failed: failed,
            me: const User(id: 1, name: 'Mira'),
            now: today,
            onSearch: (_) {},
            onOpen: (_) {},
            onRetry: () {},
          ),
        );
        await pumpView(tester, theme, view(const DiscussionList([], 0)));
        expect(find.textContaining('No discussions yet'), findsOneWidget);
        await pumpView(tester, theme, view(null));
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        await pumpView(tester, theme, view(null, failed: true));
        expect(find.text('Retry'), findsOneWidget);
      });

      testWidgets('a conversation that failed to load offers Retry', (
        tester,
      ) async {
        var retried = 0;
        await pumpView(
          tester,
          theme,
          ConversationView(
            task: const Task(id: 1, name: 'x', status: TaskStatus.waiting),
            place: 'tasko-web',
            state: const ConversationState(loading: false, failed: true),
            now: today,
            onSend: (_, _) async {},
            onOpenTask: () {},
            onRetry: () => retried++,
          ),
        );
        expect(find.text('Write a comment…'), findsNothing);
        await tester.tap(find.text('Retry'));
        expect(retried, 1);
      });

      testWidgets('the nav bar: a dot only with something unread', (
        tester,
      ) async {
        for (final unread in [true, false]) {
          await pumpView(
            tester,
            theme,
            Scaffold(
              bottomNavigationBar: NavBar(
                active: NavTab.home,
                initial: 'M',
                onSelect: (_) {},
                unreadChats: unread,
              ),
            ),
          );
          expect(navDot(tester), unread);
        }
      });
    });
  }
}
