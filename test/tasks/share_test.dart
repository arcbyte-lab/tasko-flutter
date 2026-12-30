import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tasko/core/links.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/core/theme/appearance_cubit.dart';
import 'package:tasko/shell/app_shell.dart';
import 'package:tasko/tasks/fixture_tasks_api.dart';
import 'package:tasko/tasks/home_cubit.dart';
import 'package:tasko/tasks/http_tasks_api.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/screens/home_panel.dart';
import 'package:tasko/tasks/screens/home_view.dart';
import 'package:tasko/tasks/screens/shared_panel.dart';
import 'package:tasko/tasks/screens/task_detail_page.dart';
import 'package:tasko/tasks/tasks_api.dart';
import 'package:tasko/tasks/widgets/task_row.dart';

import '../fixture.dart';

class _Down extends FixtureTasksApi {
  _Down(super.json, {required super.today}) : super.fromJson(viewer: 'ana');

  @override
  Future<String> turnOnLink(TaskTab tab) => throw http.ClientException('down');
}

/// Read-only links (v2-B51, v2-B52): making one from a chip's menu, and what
/// a guest sees. In the fixture Ana leads tech and owns brand-refresh, Mira is
/// a plain member of tech who owns tasko-web, and Indra is in neither.
void main() {
  final today = DateTime(2026, 10, 7, 10);
  final links = ValueNotifier<String?>(null);
  late FixtureTasksApi api;

  Future<void> pump(WidgetTester tester, FixtureTasksApi of) async {
    tester.view.physicalSize = const Size(426 * 3, 930 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    api = of;
    links.value = null;
    await tester.pumpWidget(
      BlocProvider(
        create: (_) => AppearanceCubit(),
        child: MaterialApp(
          theme: darkTheme,
          home: RepositoryProvider<TasksApi>.value(
            value: api,
            child: BlocProvider(
              create: (_) => HomeCubit(api, now: () => today)..load(),
              child: AppShell(onLogOut: () {}, link: links),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  FixtureTasksApi as(String viewer) => fixtureApi(today: today, viewer: viewer);

  Future<void> tap(WidgetTester tester, Finder at) async {
    await tester.tap(at);
    await tester.pumpAndSettle();
  }

  Future<void> hold(WidgetTester tester, String name) async {
    final chip = find.descendant(
      of: find.byType(TabChips),
      matching: find.text(name),
    );
    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    await tester.longPress(chip);
    await tester.pumpAndSettle();
  }

  bool on(WidgetTester tester) =>
      tester.widget<Switch>(find.byType(Switch)).value;

  testWidgets('a lead turns a division\'s link on, copies it, and off', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = call.arguments['text'] as String;
        }
        return null;
      },
    );
    await pump(tester, as('ana'));
    expect(find.byKey(const ValueKey('ring tech')), findsOneWidget);
    await hold(tester, 'tech');
    expect(find.text('Open info'), findsNothing);
    await tap(tester, find.text('Share'));
    expect(find.text('Share “tech”'), findsOneWidget);
    expect(find.textContaining("look at tech's own tasks"), findsOneWidget);
    expect(on(tester), isFalse);

    await tap(tester, find.byType(Switch));
    expect(on(tester), isTrue);
    expect(find.text('tasko.dev/s/tech-1'), findsOneWidget);
    await tap(tester, find.text('Copy'));
    expect(copied, 'https://tasko.dev/s/tech-1');
    expect(find.text('Copied'), findsOneWidget);

    await tap(tester, find.byType(Switch));
    expect(find.text('Turn off this link?'), findsOneWidget);
    await tap(tester, find.text('Keep link'));
    expect(on(tester), isTrue);
    await tap(tester, find.byType(Switch));
    await tap(tester, find.text('Turn off'));
    expect(on(tester), isFalse);
    expect(api.links, isEmpty);
    await tap(tester, find.text('Done'));
    expect(find.byType(Switch), findsNothing);
  });

  testWidgets('a plain member of a division has no menu there', (tester) async {
    await pump(tester, as('mira'));
    expect(find.byKey(const ValueKey('ring tech')), findsNothing);
    await hold(tester, 'tech');
    expect(find.text('Share'), findsNothing);
  });

  testWidgets('a link that can\'t be made says so, and stays off', (
    tester,
  ) async {
    await pump(tester, _Down(fixtureJson(), today: today));
    await hold(tester, 'brand-refresh');
    await tap(tester, find.text('Share'));
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(find.text("Couldn't change the link"), findsOneWidget);
    expect(on(tester), isFalse);
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('a guest looks at a place and its tasks, and changes nothing', (
    tester,
  ) async {
    await pump(tester, as('mira'));
    await api.turnOnLink(
      (await api.myTabs()).firstWhere((t) => t.name == 'tasko-web'),
    );
    links.value = 'tasko-web-1';
    await tester.pumpAndSettle();
    expect(find.byType(HomePanel), findsNothing);
    expect(find.text('tasko-web'), findsOneWidget);
    expect(find.text('Shared by Mira'), findsOneWidget);
    expect(find.text('Read only'), findsOneWidget);
    for (final absent in [TabChips, WorkbenchCard]) {
      expect(find.byType(absent), findsNothing);
    }
    expect(find.byTooltip('Create'), findsNothing);

    await tester.enterText(find.byType(TextField), 'sprint');
    await tester.pumpAndSettle();
    expect(find.byType(TaskRow), findsWidgets);
    await tap(tester, find.byType(TaskRow).first);
    expect(
      find.text('Shared by Mira. You can look, but not change anything.'),
      findsOneWidget,
    );
    for (final absent in ['Discussion', 'Submitted proofs', 'Edit', 'More']) {
      expect(find.byTooltip(absent), findsNothing);
    }
    expect(
      find.descendant(
        of: find.byType(TaskDetailPage),
        matching: find.byType(FilledButton),
      ),
      findsNothing,
    );

    // Turned off meanwhile: the next look says so, and leads back Home.
    await tap(tester, find.text('TASKO-WEB'));
    api.links.clear();
    await tap(tester, find.byType(TaskRow).first);
    expect(find.text('This link is off'), findsOneWidget);
    await tap(tester, find.text('Back to Home'));
    expect(find.byType(HomePanel), findsOneWidget);
    expect(links.value, isNull);
  });

  testWidgets('a link opens over whatever is on screen; a tab leaves it', (
    tester,
  ) async {
    await pump(tester, as('mira'));
    await api.turnOnLink(
      (await api.myTabs()).firstWhere((t) => t.name == 'tasko-web'),
    );
    await tap(tester, find.byTooltip('Media'));
    links.value = 'tasko-web-1';
    await tester.pumpAndSettle();
    expect(find.byType(SharedPanel), findsOneWidget);
    await tap(tester, find.byTooltip('Home'));
    expect(find.byType(HomePanel), findsOneWidget);
  });

  test('only a link\'s own address has a code', () {
    expect(
      linkCode(Uri.parse('https://tasko.dev/s/tasko-web-x1')),
      'tasko-web-x1',
    );
    expect(linkCode(Uri.parse('/s/tasko-web-x1')), 'tasko-web-x1');
    for (final other in ['/', '/s/', '/s', '/tasks/4', '/s/a/b']) {
      expect(linkCode(Uri.parse(other)), isNull, reason: other);
    }
  });

  test('the server\'s answers, over the wire', () async {
    const web = TaskTab(TabKind.project, 1, 'tasko-web');
    final sent = <String>[];
    final task = {
      'id': 5,
      'name': 'Fix login',
      'status': 'inProgress',
      'priority': 3,
      'dueDate': null,
      'description': null,
      'assigneeId': 3,
      'creatorId': 1,
      'requiredProofType': 'link',
      'personal': false,
      'code': 'TECH-0005',
      'parentId': null,
      'completedAt': null,
      'recurringTaskId': null,
    };
    final shared = {
      'tab': {'kind': 'project', 'id': 1, 'name': 'tasko-web'},
      'sharedBy': {'id': 1, 'name': 'Mira'},
      'people': [
        {'id': 3, 'name': 'Budi', 'avatar': null},
      ],
    };
    final wire = HttpTasksApi(
      't',
      baseUrl: 'https://x',
      client: MockClient((req) async {
        sent.add('${req.method} ${req.url.path}');
        return switch (req.url.path) {
          _ when req.method == 'DELETE' => http.Response('', 204),
          '/tabs/project/1/link' => http.Response(
            req.method == 'GET'
                ? '{"link":null}'
                : '{"link":{"code":"c","url":"https://x/s/c"}}',
            200,
          ),
          '/links/c' => http.Response(
            jsonEncode({
              ...shared,
              'tasks': [task],
            }),
            200,
          ),
          _ => http.Response(
            jsonEncode({
              ...shared,
              'task': task,
              'subtasks': [task],
              'reviewers': [
                {'id': 2, 'name': 'Ana'},
              ],
            }),
            200,
          ),
        };
      }),
    );
    expect(await wire.shareLink(web), isNull);
    expect(await wire.turnOnLink(web), 'https://x/s/c');
    await wire.turnOffLink(web);
    final place = await wire.openLink('c');
    expect((place.sharedBy.name, place.tasks.single.id), ('Mira', 5));
    final one = await wire.sharedTask('c', 5);
    expect(one.detail.assignee?.name, 'Budi');
    expect(one.detail.reviewers.single.name, 'Ana');
    expect((one.detail.readOnly, one.detail.sharedBy), (true, 'Mira'));
    expect(sent.last, 'GET /links/c/tasks/5');
  });
}
