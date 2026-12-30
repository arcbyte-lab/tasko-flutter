import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/tasks/fixture_tasks_api.dart';
import 'package:tasko/tasks/http_tasks_api.dart' show ApiException;
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/screens/image_viewer.dart';
import 'package:tasko/tasks/screens/media_screen.dart';

import '../fixture.dart';

/// v2-B30: Media on the fixture's F7 cases (v2-A21), as Mira.
void main() {
  final today = DateTime(2026, 10, 7, 10);
  late FixtureTasksApi api;
  setUp(() => api = fixtureApi(today: today));

  MediaFolder project(
    ({List<MediaFolder> projects, List<MediaFolder> divisions}) f,
    String name,
  ) => f.projects.firstWhere((p) => p.name == name);

  group('the fixture answers as the server does', () {
    test('folders: every project by name, the cancelled one kept', () async {
      final f = await api.mediaFolders();
      expect(f.projects.map((p) => p.name), [
        'legacy-cms',
        'old-site',
        'tasko-app',
        'tasko-web',
      ]);
      expect(project(f, 'legacy-cms').files, 1);
      expect(project(f, 'tasko-app').division, 'tech');
      // two images and a PDF, a CSV, and the seeded proofs
      expect(project(f, 'tasko-web').files, greaterThan(4));
      expect(f.divisions.single.name, 'tech');
      expect(f.divisions.single.files, greaterThan(0));
    });

    test('a folder’s tasks with files, newest first', () async {
      final f = await api.mediaFolders();
      final tasks = await api.taskFolders(project(f, 'tasko-web'));
      final nav = tasks.firstWhere((t) => t.name == 'Fix navbar on mobile');
      expect(nav.files, 3);
      for (var i = 1; i < tasks.length; i++) {
        expect(
          tasks[i - 1].lastUpdated!.isBefore(tasks[i].lastUpdated!),
          isFalse,
        );
      }
    });

    test('a task’s files: newest first, typed, with dimensions', () async {
      final files = await api.mediaFiles(api.taskOf('web-in-progress').id);
      expect(files.map((f) => (f.name, f.type)), [
        ('Screenshot 2026-10-06 at 11.51.39.png', MediaType.image),
        ('navbar-mobile.png', MediaType.image),
        ('Navbar spec.pdf', MediaType.document),
      ]);
      expect((files[1].width, files[1].height), (720, 1280));
      expect(files[2].width, isNull);
      expect(files[1].uploader.name, 'Ana');
    });

    test('a link proof is a link; an image proof is an image', () async {
      final link = await api.mediaFiles(api.taskOf('web-review').id);
      expect(link.single.type, MediaType.link);
      expect(link.single.url, startsWith('https://example.com/proof/'));
      final image = await api.mediaFiles(api.taskOf('web-to-review').id);
      expect(image.single.type, MediaType.image);
    });

    test('a task outside her tabs is refused', () async {
      expect(
        () => api.mediaFiles(api.idOf('tasks', 'ops-waiting')),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 403)),
      );
    });
  });

  group('the Media tab on the fixture', () {
    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(393 * 3, 852 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: darkTheme,
          home: Scaffold(
            body: inShell(api, today, MediaTab(onHome: () {}, now: today)),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('folder, task, chips, then the viewer pages images only', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('4 PROJECT FOLDERS'), findsOneWidget);
      await tester.tap(find.text('tasko-web'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fix navbar on mobile'));
      await tester.pumpAndSettle();
      expect(find.text('3 FILES'), findsOneWidget);

      await tester.tap(find.text('Documents'));
      await tester.pumpAndSettle();
      expect(find.text('Navbar spec.pdf'), findsOneWidget);
      expect(find.text('navbar-mobile.png'), findsNothing);

      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('navbar-mobile.png'));
      await tester.pumpAndSettle();
      expect(find.byType(ImageViewer), findsOneWidget);
      expect(find.text('2 / 2'), findsOneWidget, reason: 'the PDF is no page');
    });

    testWidgets('the Divisions tab shows the division’s own folder', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.text('Divisions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('tech'));
      await tester.pumpAndSettle();
      expect(find.text('Renew SSL certificate'), findsOneWidget);
    });
  });
}
