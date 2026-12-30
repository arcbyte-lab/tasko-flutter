import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/notifications/notifications_cubit.dart';
import 'package:tasko/notifications/notifications_sheet.dart';
import 'package:tasko/tasks/fixture_tasks_api.dart';
import 'package:tasko/tasks/home_cubit.dart';
import 'package:tasko/tasks/http_tasks_api.dart' show ApiException;
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/screens/home_panel.dart';
import 'package:tasko/tasks/screens/task_detail_page.dart';
import 'package:tasko/tasks/tasks_api.dart';

import '../fixture.dart';

/// The notifications sheet (v2-B11, 0038, frame `home ! notifications-sheet`)
/// on the variants, and what a row opens (v2-B9).
void main() {
  final now = DateTime(2026, 10, 7, 10); // a Wednesday

  group('cubit', () {
    late NotificationsCubit cubit;
    final api = fixtureApi(today: now);
    setUp(() async {
      cubit = NotificationsCubit(fixtureApi(today: now));
      await cubit.load();
    });

    AppNotification row(String id) =>
        cubit.state.items!.firstWhere((n) => n.id == id);

    test('closed before the answer: nothing is thrown', () async {
      final marking = cubit.markAllRead();
      await cubit.close();
      await expectLater(marking, completes);
    });

    test('Mira’s five, newest first, two unread (v2-A6, v2-B11)', () {
      final list = cubit.state.items!;
      expect(list.map((n) => n.text), [
        'Ana assigned you Prepare the sprint demo',
        'Budi sent Check the onboarding screenshots for review',
        'Ana rejected Fix navbar on mobile',
        'Ana approved Set up analytics',
        'Ana added you to tasko-app',
      ]);
      expect(list.where((n) => n.unread), hasLength(2));
    });

    test('each row carries what it points at (v2-A8)', () {
      expect(cubit.state.items!.map((n) => (n.taskId, n.projectId)), [
        (api.idOf('tasks', 'web-tomorrow'), null),
        (api.idOf('tasks', 'web-to-review'), null),
        (api.idOf('tasks', 'web-in-progress'), null),
        (api.idOf('tasks', 'web-done'), null),
        (null, api.idOf('projects', 'tasko-app')),
      ]);
    });

    test('a task row gives its task, fetched fresh, and is marked read '
        '(0038)', () async {
      final target = await cubit.open(row('n-assigned'));
      expect(target.task?.id, api.idOf('tasks', 'web-tomorrow'));
      expect(target.projectId, isNull);
      expect(row('n-assigned').unread, isFalse);
    });

    test('a project row gives its project', () async {
      final target = await cubit.open(row('n-added'));
      expect(target.task, isNull);
      expect(target.projectId, api.idOf('projects', 'tasko-app'));
    });

    test('a task the viewer can’t open throws 403, as the server', () async {
      final ops = AppNotification(
        id: 'lost',
        text: 'Lost',
        createdAt: now,
        taskId: api.idOf('tasks', 'ops-waiting'), // Mira isn't in ops
      );
      await expectLater(
        cubit.open(ops),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)),
      );
    });

    test('mark one, then all, read', () async {
      await cubit.markRead(cubit.state.items!.first);
      expect(cubit.state.items!.where((n) => n.unread), hasLength(1));
      await cubit.markAllRead();
      expect(cubit.state.items!.where((n) => n.unread), isEmpty);
    });
  });

  late HomeCubit home;

  /// Home as Mira, with the sheet open from the bell.
  Future<void> openBell(WidgetTester tester, {FixtureTasksApi? api}) async {
    tester.view.physicalSize = const Size(393 * 3, 1400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final fixture = api ?? fixtureApi(today: now);
    home = HomeCubit(fixture, now: () => now);
    await tester.pumpWidget(
      MaterialApp(
        theme: darkTheme,
        home: RepositoryProvider<TasksApi>.value(
          value: fixture,
          child: BlocProvider.value(
            value: home..load().ignore(),
            child: const HomePanel(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Notifications, unread'));
    await tester.pumpAndSettle();
  }

  /// The sheet alone, given `now`, so its day groups don't follow the clock.
  Future<void> pumpSheet(
    WidgetTester tester,
    ThemeData theme, {
    String viewer = 'mira',
  }) async {
    tester.view.physicalSize = const Size(393 * 3, 1400 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final api = fixtureApi(today: now, viewer: viewer);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: BlocProvider(
              create: (_) => NotificationsCubit(api)..load(),
              child: NotificationsSheet(api: api, now: now),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  bool enabled(WidgetTester tester, String label) =>
      tester
          .widget<Semantics>(
            find
                .ancestor(
                  of: find.text(label),
                  matching: find.byWidgetPredicate(
                    (w) => w is Semantics && (w.properties.button ?? false),
                  ),
                )
                .first,
          )
          .properties
          .enabled ??
      false;

  for (final (mode, theme) in [('dark', darkTheme), ('light', lightTheme)]) {
    group(mode, () {
      testWidgets('rows under TODAY, YESTERDAY and their dates, with times; '
          'unread ones marked', (tester) async {
        await pumpSheet(tester, theme);
        expect(find.text('Notifications'), findsOneWidget);
        for (final day in ['TODAY', 'YESTERDAY', 'MON, OCT 5', 'FRI, OCT 2']) {
          expect(find.text(day), findsOneWidget, reason: day);
        }
        expect(find.text('09:00'), findsOneWidget); // an hour ago
        expect(find.text('Ana rejected Fix navbar on mobile'), findsOneWidget);
        expect(find.byKey(const Key('unread')), findsNWidgets(2));
        expect(enabled(tester, 'Mark all read'), isTrue);
        expect(find.text('Load more'), findsNothing, reason: 'five rows');
      });

      testWidgets('Mark all read clears every mark and greys itself', (
        tester,
      ) async {
        await pumpSheet(tester, theme);
        await tester.tap(find.text('Mark all read'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('unread')), findsNothing);
        expect(enabled(tester, 'Mark all read'), isFalse);
      });

      testWidgets('empty: says so, nothing to mark', (tester) async {
        await pumpSheet(tester, theme, viewer: 'indra');
        expect(find.text('No notifications'), findsOneWidget);
        expect(enabled(tester, 'Mark all read'), isFalse);
      });

      testWidgets('Load more shows the next page, then goes', (tester) async {
        await pumpSheet(tester, theme, viewer: 'ana');
        final list = find.byType(Scrollable).last;
        // Ana's 11th and 12th (web-overdue, web-in-progress) are page two.
        final eleventh = find.textContaining('Fix the broken sign-up link');
        final twelfth = find.textContaining('Fix navbar on mobile');
        await tester.scrollUntilVisible(
          find.text('Load more'),
          200,
          scrollable: list,
        );
        expect(eleventh, findsNothing);
        await tester.tap(find.text('Load more'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(twelfth, 200, scrollable: list);
        expect(eleventh, findsOneWidget);
        expect(find.text('Load more'), findsNothing);
      });
    });
  }

  testWidgets('the bell opens the sheet over Home; closing it after Mark '
      'all read clears the dot', (tester) async {
    await openBell(tester);
    expect(find.byType(NotificationsSheet), findsOneWidget);
    await tester.tap(find.text('Mark all read'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10)); // the scrim
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsSheet), findsNothing);
    expect(find.byTooltip('Notifications'), findsOneWidget);
    expect(find.byTooltip('Notifications, unread'), findsNothing);
  });

  testWidgets('a failed load offers Retry, with nothing to mark (v2-B47)', (
    tester,
  ) async {
    await openBell(tester, api: _Down(fixtureJson(), today: now));
    expect(find.text("Couldn't load notifications"), findsOneWidget);
    expect(find.text('Mark all read'), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't load notifications"), findsNothing);
    expect(
      find.text('Ana assigned you Prepare the sprint demo'),
      findsOneWidget,
    );
  });

  testWidgets('a task row opens the task’s detail (0038)', (tester) async {
    await openBell(tester);
    await tester.tap(find.text('Ana assigned you Prepare the sprint demo'));
    await tester.pumpAndSettle();
    expect(find.byType(TaskDetailPage), findsOneWidget);
    expect(find.text('NOTIFICATIONS'), findsOneWidget); // the back pill
  });

  testWidgets('a project row returns to Home on its chip (0038)', (
    tester,
  ) async {
    await openBell(tester);
    await tester.tap(find.text('Ana added you to tasko-app'));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsSheet), findsNothing);
    expect(home.state.activeTab?.name, 'tasko-app');
  });

  testWidgets('a task the viewer lost says so and stays on the list', (
    tester,
  ) async {
    await openBell(tester, api: _Lost(fixtureJson(), today: now));
    await tester.tap(find.text('Ana assigned you Prepare the sprint demo'));
    await tester.pumpAndSettle();
    expect(find.text('You can no longer open this task'), findsOneWidget);
    expect(find.byType(TaskDetailPage), findsNothing);
    expect(find.byType(NotificationsSheet), findsOneWidget);
    await tester.pump(const Duration(seconds: 3)); // the toast leaves
  });
}

/// The bell's first load fails; Home's own, before it, and Retry work.
class _Down extends FixtureTasksApi {
  _Down(super.json, {required super.today}) : super.fromJson();

  var _calls = 0;

  @override
  Future<List<AppNotification>> notifications() async =>
      ++_calls == 2 ? throw Exception('offline') : super.notifications();
}

/// Every task answers 403, as for one the viewer was removed from.
class _Lost extends FixtureTasksApi {
  _Lost(super.json, {required super.today}) : super.fromJson();

  @override
  Future<Task> task(int id) async => throw const ApiException(403, 'Forbidden');
}
