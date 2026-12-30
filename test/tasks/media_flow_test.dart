import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/screens/media_screen.dart';
import 'package:tasko/tasks/tasks_api.dart';

import '../fixture.dart';

/// Fails the first folder load, to show the error state.
class _FlakyApi extends FakeTasksApi {
  _FlakyApi({required super.today});

  var failures = 1;

  @override
  Future<({List<MediaFolder> projects, List<MediaFolder> divisions})>
  mediaFolders() async {
    if (failures-- > 0) throw Exception('offline');
    return super.mediaFolders();
  }
}

void main() {
  final now = DateTime(2026, 11, 3, 10);

  Future<void> open(WidgetTester tester, TasksApi api) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: darkTheme,
        home: Scaffold(
          body: inShell(api, now, MediaTab(onHome: () {}, now: now)),
        ),
      ),
    );
  }

  testWidgets('loading shows skeleton rows, then the project folders', (
    tester,
  ) async {
    await open(tester, FakeTasksApi(today: now));
    expect(find.byKey(const Key('media-skeleton')), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('2 PROJECT FOLDERS'), findsOneWidget);
    expect(find.text('Tasko Web'), findsOneWidget);
    expect(find.text('tech · 4 files'), findsOneWidget);
    expect(find.text('Nov 2'), findsOneWidget);
    expect(find.text('tech · 0 files'), findsOneWidget);
  });

  testWidgets('the Divisions chip and search filter the folders', (
    tester,
  ) async {
    await open(tester, FakeTasksApi(today: now));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Divisions'));
    await tester.pumpAndSettle();
    expect(find.text('1 DIVISION FOLDER'), findsOneWidget);
    expect(find.text('Tasko Web'), findsNothing);

    await tester.tap(find.text('Projects'));
    await tester.enterText(find.byType(TextField), 'web');
    await tester.pumpAndSettle();
    expect(find.text('Tasko Web'), findsOneWidget);
    expect(find.text('Tasko App'), findsNothing);
  });

  testWidgets('an error offers Retry, which loads again', (tester) async {
    await open(tester, _FlakyApi(today: now));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't load media"), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Tasko Web'), findsOneWidget);
  });

  testWidgets('an empty folder says so, and back returns to Media', (
    tester,
  ) async {
    await open(tester, FakeTasksApi(today: now));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tasko App'));
    await tester.pumpAndSettle();
    expect(find.text('No task folders yet'), findsOneWidget);
    await tester.tap(find.text('MEDIA'));
    await tester.pumpAndSettle();
    expect(find.text('2 PROJECT FOLDERS'), findsOneWidget);
  });

  testWidgets('a task folder shows its files, filtered by the chips', (
    tester,
  ) async {
    await open(tester, FakeTasksApi(today: now));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tasko Web'));
    await tester.pumpAndSettle();
    expect(find.text('2 TASK FOLDERS'), findsOneWidget);
    expect(find.text('TW-0041 · 4 files'), findsOneWidget);
    await tester.tap(find.text('Fix login redirect'));
    await tester.pumpAndSettle();

    expect(find.text('TASKO WEB'), findsOneWidget);
    expect(find.text('4 FILES'), findsOneWidget);
    expect(find.text('142 KB · Nov 2'), findsOneWidget);
    expect(find.text('8.3 KB · Oct 30'), findsOneWidget);
    expect(find.text('figma.com'), findsOneWidget);

    await tester.tap(find.text('Images'));
    await tester.pumpAndSettle();
    expect(find.text('2 FILES'), findsOneWidget);
    expect(find.text('figma.com'), findsNothing);

    await tester.tap(find.text('Documents'));
    await tester.pumpAndSettle();
    expect(find.text('1 FILE'), findsOneWidget);
    expect(find.text('Spec notification types.pdf'), findsOneWidget);

    await tester.tap(find.text('TASKO WEB'));
    await tester.pumpAndSettle();
    expect(find.text('2 TASK FOLDERS'), findsOneWidget);
  });

  test('the viewer gets the images in grid order', () async {
    final api = FakeTasksApi(today: now);
    final folder = (await api.mediaFolders()).projects.first;
    final task = (await api.taskFolders(folder)).first;
    final files = await api.mediaFiles(task.taskId);
    expect(
      [for (final f in imagesIn(files)) f.id],
      ['attachment-1', 'attachment-3'],
    );
  });

  test('file sizes read like the frames', () {
    expect(fileSize(512), '512 B');
    expect(fileSize(8499), '8.3 KB');
    expect(fileSize(145408), '142 KB');
    expect(fileSize(1258291), '1.2 MB');
  });
}
