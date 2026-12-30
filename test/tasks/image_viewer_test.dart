import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/screens/image_viewer.dart';
import 'package:tasko/tasks/screens/media_screen.dart';
import 'package:tasko/tasks/screens/task_detail_page.dart';
import 'package:tasko/tasks/tasks_api.dart';

import '../fixture.dart';

void main() {
  final now = DateTime(2026, 11, 3, 10);
  late List<String> saved;
  late bool saveFails;

  /// Media → Tasko Web → Fix login redirect → the tapped image.
  Future<void> openViewer(WidgetTester tester, {String chip = 'All'}) async {
    tester.view.physicalSize = const Size(393 * 3, 852 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    saved = [];
    saveFails = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: darkTheme,
        home: Scaffold(
          body: inShell(
            FakeTasksApi(today: now),
            now,
            MediaTab(
              onHome: () {},
              now: now,
              download: (f) async {
                if (saveFails) throw Exception('denied');
                saved.add(f.id);
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tasko Web'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fix login redirect'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(chip));
    await tester.pumpAndSettle();
    await tester.tap(find.text('notif-types-mobile.png'));
    await tester.pumpAndSettle();
  }

  Future<void> swipeUp(WidgetTester tester) async {
    await tester.fling(
      find.byKey(const Key('viewer-swipe')),
      const Offset(0, -300),
      1000,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a tapped image opens over the images only, and swipes', (
    tester,
  ) async {
    await openViewer(tester);
    expect(find.byType(ImageViewer), findsOneWidget);
    expect(find.text('1 / 2'), findsOneWidget); // the pdf and link are skipped
    expect(find.text('142 KB · Nov 2 · Ana'), findsOneWidget);

    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('2 / 2'), findsOneWidget);
    expect(find.text('notif-types-web.png'), findsWidgets);
  });

  testWidgets('a failed image shows a retry tile', (tester) async {
    // Tests answer every network request with 400.
    await openViewer(tester, chip: 'Images');
    expect(find.text("Couldn't load the image"), findsWidgets);
    await tester.tap(find.text('Retry').first);
    await tester.pumpAndSettle();
    expect(find.text("Couldn't load the image"), findsWidgets);
  });

  testWidgets('download saves the image and says so, or says it failed', (
    tester,
  ) async {
    await openViewer(tester);
    await tester.tap(find.byTooltip('Download'));
    await tester.pump();
    expect(saved, ['attachment-1']);
    expect(find.text('Saved to your photos'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));

    saveFails = true;
    await tester.tap(find.byTooltip('Download'));
    await tester.pump();
    expect(find.text("Couldn't save notif-types-mobile.png"), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('swipe up opens the info sheet; back returns to the image', (
    tester,
  ) async {
    await openViewer(tester);
    await swipeUp(tester);
    expect(find.text('TASK'), findsOneWidget);
    expect(find.text('142 KB · PNG image'), findsOneWidget);
    expect(find.text('TW-0041 · Tasko Web'), findsOneWidget);
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('Nov 2, 2026 · 00:00'), findsOneWidget);
    expect(find.text('1080 × 720'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('TASK'), findsNothing);
    expect(find.text('1 / 2'), findsOneWidget);
  });

  testWidgets('Open task opens the detail; back returns to the viewer', (
    tester,
  ) async {
    await openViewer(tester);
    await swipeUp(tester);
    await tester.tap(find.text('Open task'));
    await tester.pumpAndSettle();
    expect(find.byType(TaskDetailPage), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TaskDetailPage), findsNothing);
    expect(find.text('1 / 2'), findsOneWidget);
  });

  testWidgets('swipe down and the back button close the viewer', (
    tester,
  ) async {
    await openViewer(tester);
    await tester.fling(
      find.byKey(const Key('viewer-swipe')),
      const Offset(0, 300),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.byType(ImageViewer), findsNothing);
    expect(find.text('4 FILES'), findsOneWidget);

    await tester.tap(find.text('notif-types-mobile.png'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.byType(ImageViewer), findsNothing);
  });

  test('the info sheet names the image type', () {
    MediaFile f(String name, [String? mime]) => MediaFile(
      id: 'x',
      name: name,
      type: MediaType.image,
      mime: mime,
      url: '',
      uploader: const User(id: 1, name: 'A'),
    );
    expect(imageKind(f('a.png', 'image/png')), 'PNG image');
    expect(imageKind(f('a.JPG')), 'JPEG image');
    expect(imageKind(f('photo')), 'Image');
  });
}
