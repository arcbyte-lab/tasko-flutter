import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/tasks/fixture_tasks_api.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/screens/media_screen.dart';
import 'package:tasko/tasks/screens/task_detail_page.dart';
import 'package:tasko/tasks/tasks_api.dart';

import '../fixture.dart';

/// Fails the first folder load: the error state, then Retry.
class _Flaky extends FixtureTasksApi {
  _Flaky(super.json, {required super.today}) : super.fromJson();

  var failures = 1;

  @override
  Future<({List<MediaFolder> projects, List<MediaFolder> divisions})>
  mediaFolders() async {
    if (failures-- > 0) throw Exception('offline');
    return super.mediaFolders();
  }
}

/// v2-B31: Media and the viewer against their frames, on the fixture's F7
/// cases (v2-A21), in dark and light.
void main() {
  final today = DateTime(2026, 10, 7, 10);
  late List<String> downloads;

  Future<void> open(
    WidgetTester tester,
    ThemeData theme, {
    TasksApi? api,
    String viewer = 'mira',
    bool downloadFails = false,
  }) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    downloads = [];
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Scaffold(
          body: inShell(
            api ?? fixtureApi(today: today, viewer: viewer),
            today,
            MediaTab(
              onHome: () {},
              now: today,
              download: (f) async {
                if (downloadFails) throw Exception('no space');
                downloads.add(f.name);
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapThrough(WidgetTester tester, List<String> names) async {
    for (final n in names) {
      await tester.tap(find.text(n));
      await tester.pumpAndSettle();
    }
  }

  for (final (mode, theme) in [('dark', darkTheme), ('light', lightTheme)]) {
    group(mode, () {
      testWidgets('folders: Projects, then Divisions', (tester) async {
        await open(tester, theme);
        expect(find.text('4 PROJECT FOLDERS'), findsOneWidget);
        expect(find.text('legacy-cms'), findsOneWidget); // cancelled, kept
        expect(find.text('tech · 1 file'), findsWidgets);
        await tester.tap(find.text('Divisions'));
        await tester.pumpAndSettle();
        expect(find.text('1 DIVISION FOLDER'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('an empty tab says so', (tester) async {
        await open(tester, theme, viewer: 'indra'); // design: no projects
        expect(find.text('No project folders yet'), findsOneWidget);
      });

      testWidgets('a folder’s tasks, then a task’s files by chip', (
        tester,
      ) async {
        await open(tester, theme);
        await tapThrough(tester, ['tasko-web']);
        expect(find.textContaining('TASK FOLDER'), findsOneWidget);
        await tapThrough(tester, ['Fix navbar on mobile']);
        expect(find.text('3 FILES'), findsOneWidget);
        await tapThrough(tester, ['Images']);
        expect(find.text('2 FILES'), findsOneWidget);
        await tapThrough(tester, ['Documents']);
        expect(find.text('1 FILE'), findsOneWidget);
        expect(find.text('Navbar spec.pdf'), findsOneWidget);
      });

      testWidgets('a long file name, a link, and an empty chip', (
        tester,
      ) async {
        await open(tester, theme);
        await tapThrough(tester, ['tasko-web', 'Reply to the design review']);
        expect(
          find.textContaining('Onboarding analytics events'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tapThrough(tester, ['TASKO-WEB']); // back to the folder
        await tapThrough(tester, ['Review PR #42']);
        expect(find.text('example.com'), findsOneWidget); // the link proof
        await tapThrough(tester, ['Images']);
        expect(find.text('No images here'), findsOneWidget);
      });

      testWidgets('the viewer: "1 / 2", swiping, the caption, download', (
        tester,
      ) async {
        await open(tester, theme);
        await tapThrough(tester, [
          'tasko-web',
          'Fix navbar on mobile',
          'Screenshot 2026-10-06 at 11.51.39.png',
        ]);
        expect(find.text('1 / 2'), findsOneWidget);
        expect(find.text('8.3 KB · Oct 6 · Mira'), findsOneWidget);
        await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
        await tester.pumpAndSettle();
        expect(find.text('2 / 2'), findsOneWidget);
        expect(find.text('139 KB · Oct 6 · Ana'), findsOneWidget);
        await tester.tap(find.byTooltip('Download'));
        await tester.pumpAndSettle();
        expect(downloads, ['navbar-mobile.png']);
        expect(find.text('Saved to your photos'), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
      });

      testWidgets('a failed download says so', (tester) async {
        await open(tester, theme, downloadFails: true);
        await tapThrough(tester, [
          'tasko-web',
          'Fix navbar on mobile',
          'navbar-mobile.png',
        ]);
        await tester.tap(find.byTooltip('Download'));
        await tester.pumpAndSettle();
        expect(find.text("Couldn't save navbar-mobile.png"), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
      });

      testWidgets('the info sheet: dimensions, then Open task', (tester) async {
        await open(tester, theme);
        await tapThrough(tester, [
          'tasko-web',
          'Fix navbar on mobile',
          'navbar-mobile.png',
        ]);
        await tester.fling(
          find.byKey(const Key('viewer-swipe')),
          const Offset(0, -300),
          1000,
        );
        await tester.pumpAndSettle();
        expect(find.text('720 × 1280'), findsOneWidget);
        expect(find.text('Ana'), findsWidgets);
        await tester.tap(find.text('Open task'));
        await tester.pumpAndSettle();
        expect(find.byType(TaskDetailPage), findsOneWidget);
      });

      testWidgets('an image with no dimensions leaves the row out', (
        tester,
      ) async {
        await open(tester, theme);
        await tapThrough(tester, [
          'tasko-web',
          'Check the onboarding screenshots',
        ]);
        await tester.tap(find.byType(GestureDetector).last);
        await tester.pumpAndSettle();
        await tester.fling(
          find.byKey(const Key('viewer-swipe')),
          const Offset(0, -300),
          1000,
        );
        await tester.pumpAndSettle();
        expect(find.text('Dimensions'), findsNothing);
        expect(find.text('Open task'), findsOneWidget);
      });

      testWidgets('an error offers Retry, which loads', (tester) async {
        await open(tester, theme, api: _Flaky(fixtureJson(), today: today));
        expect(find.text("Couldn't load media"), findsOneWidget);
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('4 PROJECT FOLDERS'), findsOneWidget);
      });
    });
  }
}
