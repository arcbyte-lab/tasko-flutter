import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_colors.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/core/theme/appearance_cubit.dart';
import 'package:tasko/notifications/bell_button.dart';
import 'package:tasko/shell/app_shell.dart';
import 'package:tasko/shell/nav_bar.dart';
import 'package:tasko/tasks/home_cubit.dart';
import 'package:tasko/tasks/screens/discussion_screen.dart';
import 'package:tasko/tasks/screens/home_panel.dart';
import 'package:tasko/tasks/screens/home_view.dart';
import 'package:tasko/tasks/screens/media_screen.dart';
import 'package:tasko/tasks/screens/recurring_screen.dart';
import 'package:tasko/tasks/tasks_api.dart';
import 'package:tasko/tasks/widgets/home_calendar.dart';

import '../fixture.dart';

void main() {
  final now = DateTime(2026, 10, 7, 10);

  Future<void> pump(WidgetTester tester, {TasksApi? tasks}) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final api = tasks ?? FakeTasksApi(today: now);
    await tester.pumpWidget(
      // As main.dart: Appearance's choice is read app-wide.
      BlocProvider(
        create: (_) => AppearanceCubit(),
        child: MaterialApp(
          theme: darkTheme,
          home: RepositoryProvider<TasksApi>.value(
            value: api,
            child: BlocProvider(
              create: (_) => HomeCubit(api, now: () => now)..load(),
              child: AppShell(onLogOut: () {}),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Color iconColor(WidgetTester tester, IconData icon) => tester
      .widget<Icon>(
        find.descendant(of: find.byType(NavBar), matching: find.byIcon(icon)),
      )
      .color!;

  testWidgets('home opens first, its icon in action/primary', (tester) async {
    await pump(tester);
    expect(find.byType(HomePanel), findsOneWidget);
    expect(
      iconColor(tester, Icons.home_outlined),
      AppColors.dark.actionPrimary,
    );
    expect(iconColor(tester, Icons.repeat), AppColors.dark.iconDefault);
  });

  testWidgets('each item opens its tab', (tester) async {
    await pump(tester);
    for (final (tip, shows) in [
      ('Recurring', find.byType(RecurringTab)),
      ('Media', find.byType(MediaTab)),
      ('Discussion', find.byType(DiscussionListView)),
      ('Account', find.text('Appearance')),
      ('Home', find.byType(HomePanel)),
    ]) {
      // the nav bar's; home's top bar has an Account menu too
      await tester.tap(find.byTooltip(tip).last);
      await tester.pumpAndSettle();
      expect(shows, findsOneWidget, reason: tip);
    }
  });

  testWidgets('home search with the keyboard open: the results get the '
      "calendar's and the workbench card's space (v2-B37)", (tester) async {
    await pump(tester, tasks: fixtureApi(today: now));
    // The emulator the overflow was seen on: 411 x 846, a 314 high keyboard.
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.625;
    tester.view.viewPadding = const FakeViewPadding(top: 66, bottom: 63);
    tester.view.padding = const FakeViewPadding(top: 66, bottom: 63);
    await tester.pumpAndSettle();
    final field = find.descendant(
      of: find.byType(SearchPill),
      matching: find.byType(TextField),
    );
    await tester.tap(field);
    tester.view.viewInsets = const FakeViewPadding(bottom: 824);
    tester.view.padding = const FakeViewPadding(top: 66);
    await tester.pumpAndSettle();
    await tester.enterText(field, 'demo');
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull, reason: 'no overflow');
    expect(find.byType(HomeCalendar), findsNothing);
    expect(find.byType(WorkbenchCard), findsNothing);
    final result = find.text('Prepare the sprint demo').hitTestable();
    expect(result, findsOneWidget);
    expect(tester.getBottomLeft(result).dy, lessThan((2220 - 824) / 2.625));
    expect(
      tester
          .state<EditableTextState>(find.byType(EditableText))
          .widget
          .focusNode
          .hasFocus,
      isTrue,
      reason: 'typing goes on',
    );

    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(find.byType(HomeCalendar), findsOneWidget);
    expect(find.byType(WorkbenchCard), findsOneWidget);
    expect(find.text('demo'), findsOneWidget, reason: 'the search stays');
  });

  testWidgets('a search kept while another tab was open is still in its box', (
    tester,
  ) async {
    await pump(tester, tasks: fixtureApi(today: now));
    final field = find.widgetWithText(TextField, 'Search tasks');
    await tester.enterText(field, 'demo');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Media'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Home'));
    await tester.pumpAndSettle();

    // The list is still filtered, so the box has to say by what.
    expect(find.text('Fix the broken sign-up link'), findsNothing);
    expect(find.text('demo'), findsOneWidget);

    await tester.enterText(field, '');
    await tester.pumpAndSettle();
    expect(find.text('demo'), findsNothing);
    expect(
      find.text('Fix the broken sign-up link', skipOffstage: false),
      findsOneWidget,
    );
  });

  testWidgets('a project made from another tab opens on Home (v2-B54)', (
    tester,
  ) async {
    await pump(tester);
    for (final (tip, tab) in [
      ('Recurring', RecurringTab),
      ('Discussion', DiscussionTab),
      ('Media', MediaTab),
    ]) {
      await tester.tap(find.byTooltip(tip));
      await tester.pumpAndSettle();
      expect(find.byType(BellButton), findsOneWidget, reason: tip);
      await tester.tap(find.byTooltip('Create'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New Project'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('project-name')), 'By $tip');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      expect(find.byType(tab), findsNothing, reason: tip);
      expect(find.text('By $tip'), findsOneWidget, reason: 'its chip');
    }
  });

  testWidgets('the avatar fills blue while Account is open', (tester) async {
    await pump(tester);
    CircleAvatar avatar() => tester.widget<CircleAvatar>(
      find.descendant(
        of: find.byTooltip('Account').last,
        matching: find.byType(CircleAvatar),
      ),
    );
    expect(avatar().backgroundColor, AppColors.dark.iconDefault);
    await tester.tap(find.byTooltip('Account').last);
    await tester.pumpAndSettle();
    expect(avatar().backgroundColor, AppColors.dark.actionPrimary);
  });
}
