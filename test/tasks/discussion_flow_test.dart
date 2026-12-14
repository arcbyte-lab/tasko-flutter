import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/tasks/home_cubit.dart';
import 'package:tasko/tasks/screens/discussion_screen.dart';
import 'package:tasko/shell/app_shell.dart';
import 'package:tasko/tasks/screens/home_panel.dart';
import 'package:tasko/tasks/screens/task_detail_page.dart';
import 'package:tasko/tasks/tasks_api.dart';
import 'package:tasko/tasks/widgets/comment_row.dart';

void main() {
  final now = DateTime(2026, 10, 7, 10);
  late FakeTasksApi api;

  Future<void> home(WidgetTester tester) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    api = FakeTasksApi(today: now);
    await tester.pumpWidget(
      MaterialApp(
        theme: darkTheme,
        home: RepositoryProvider<TasksApi>.value(
          value: api,
          child: BlocProvider(
            create: (_) => HomeCubit(api, now: () => now)..load(),
            child: AppShell(onLogOut: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openList(WidgetTester tester) async {
    await home(tester);
    await tester.tap(find.byTooltip('Discussion'));
    await tester.pumpAndSettle();
  }

  testWidgets('the nav bar opens the list', (tester) async {
    await home(tester);
    await tester.tap(find.byTooltip('Discussion'));
    await tester.pumpAndSettle();
    expect(find.byType(DiscussionListView), findsOneWidget);
    expect(find.text('Fix login redirect'), findsOneWidget);
    expect(find.text('1 UNREAD'), findsOneWidget);
    expect(find.textContaining('TW-0041 · '), findsOneWidget);
    expect(find.textContaining("Budi: Can this ship"), findsOneWidget);
    expect(find.byKey(const Key('unread-dot')), findsOneWidget);
  });

  testWidgets(
    'a conversation shows the thread, hides the nav bar and reads it',
    (tester) async {
      await openList(tester);
      await tester.tap(find.text('Fix login redirect'));
      await tester.pumpAndSettle();
      expect(find.text('Start of conversation'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(
        find.text('Only happens on Safari for me. Chrome is fine.'),
        findsOneWidget,
      );
      expect(find.byTooltip('Discussion'), findsNothing); // no nav bar here

      await tester.tap(find.text('DISCUSSION'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('unread-dot')), findsNothing);
      await tester.tap(find.byTooltip('Home'));
      await tester.pumpAndSettle();
      expect(find.byType(DiscussionListView), findsNothing);
      expect(find.byType(HomePanel), findsOneWidget);
    },
  );

  testWidgets('sending adds your comment row', (tester) async {
    await openList(tester);
    await tester.tap(find.text('Fix login redirect'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Shipping it');
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(find.text('Shipping it'), findsOneWidget);
    expect(find.text('You'), findsOneWidget);
    expect(find.byType(CommentRow), findsNWidgets(3));
    expect(
      api.discussions().then((l) => l.discussions.first.lastBody),
      completion('Shipping it'),
    );
  });

  testWidgets('the header shows code and project; the name opens the task', (
    tester,
  ) async {
    await openList(tester);
    await tester.tap(find.text('Fix login redirect'));
    await tester.pumpAndSettle();
    expect(find.text('TW-0041'), findsOneWidget);
    expect(find.text('tasko-web'), findsOneWidget);
    expect(find.text('Write a comment…'), findsOneWidget);
    expect(find.byTooltip('Attach files'), findsOneWidget); // 0042

    await tester.tap(find.text('Fix login redirect'));
    await tester.pumpAndSettle();
    expect(find.byType(TaskDetailPage), findsOneWidget);
  });

  testWidgets('search narrows by task name or code', (tester) async {
    await openList(tester);
    await tester.enterText(find.byType(TextField), 'nothing');
    await tester.pumpAndSettle();
    expect(find.text('No discussions match “nothing”.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'tw-0041');
    await tester.pumpAndSettle();
    expect(find.text('Fix login redirect'), findsOneWidget);
  });
}
