import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart'
    show FlutterSecureStorage;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:tasko/core/file_access.dart';
import 'package:tasko/main.dart' as app;
import 'package:tasko/tasks/screens/media_screen.dart' show FileCell;
import 'package:tasko/tasks/widgets/home_calendar.dart';
import 'package:tasko/tasks/widgets/task_row.dart';

/// The phone check (v2-B41): drives the real app on a phone or emulator
/// against a real tasko-app server, with the test data they share. CI does
/// not run it (`flutter test` reads only test/).
///
/// In tasko-app, on a database that may be emptied:
///
///   php artisan tasko:seed-variants --fresh
///   php artisan serve
///
/// Then, from here:
///
///   adb reverse tcp:8000 tcp:8000
///   flutter test integration_test/live_test.dart -d DEVICE_ID \
///     --dart-define=API_URL=http://localhost:8000/api/v2
///
/// It creates, sends and reviews tasks, so seed again before every run. The
/// server needs Google Drive, or a folder in its place, for the step with
/// files. Each step prints PASS or FAIL, and one failure doesn't stop the
/// rest.
///
/// A refused change (409, 422) can't be checked here: the harness fails the
/// test on the unhandled error before the app's toast handler sees it.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // `tasko:seed-variants`: one password, and a NIK for each id.
  const password = 'tasko-test-data';
  const mira = 'UJI-0001'; // owner of tasko-web, plain member of tech
  const ana = 'UJI-0002'; // admin of tech
  const budi = 'UJI-0003'; // plain member of both

  final failed = <String>[];

  testWidgets('phone check', (tester) async {
    /// Pumps until [finder] shows (or, with [gone], stops showing), for real
    /// network round trips.
    Future<void> waitFor(
      Finder finder, {
      int seconds = 20,
      bool gone = false,
    }) async {
      final end = DateTime.now().add(Duration(seconds: seconds));
      while (DateTime.now().isBefore(end)) {
        await tester.pump(const Duration(milliseconds: 200));
        if (finder.evaluate().isNotEmpty != gone) return;
      }
      throw TestFailure('timed out waiting for $finder${gone ? ' to go' : ''}');
    }

    /// Lets a sheet or page finish moving, so the next tap lands.
    Future<void> settle() async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 125));
      }
    }

    Future<void> tap(Finder finder) async {
      await waitFor(finder);
      await settle();
      await tester.tap(finder.last);
      await settle();
    }

    /// Back to Home, from any page or sheet.
    Future<void> home() async {
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .popUntil((r) => r.isFirst);
      await settle();
      await tap(find.byTooltip('Home'));
    }

    Future<void> step(String name, Future<void> Function() body) async {
      final watch = Stopwatch()..start();
      try {
        await body();
        debugPrint('PASS $name (${watch.elapsed.inSeconds} s)');
      } catch (e) {
        failed.add(name);
        debugPrint('FAIL $name: ${e.toString().split('\n').first}');
        final shown = find.byType(Text).hitTestable().evaluate();
        debugPrint(
          '  on screen: ${shown.map((t) => (t.widget as Text).data).nonNulls.join(' | ')}',
        );
        await home().catchError((_) {});
      }
    }

    Finder field(String hint) => find.widgetWithText(TextField, hint);

    Future<void> signIn(String nik, [String secret = password]) async {
      await waitFor(find.text('Log in'));
      await tester.enterText(find.byType(TextField).at(0), nik);
      await tester.enterText(find.byType(TextField).at(1), secret);
      await tap(find.text('Log in'));
    }

    Future<void> signOut() async {
      await home();
      await tap(find.byTooltip('Account'));
      await tap(find.text('Log out'));
      await waitFor(find.text('Log in'));
    }

    Future<void> switchTo(String nik) async {
      await signOut();
      await signIn(nik);
      await waitFor(find.text('Home'));
    }

    /// Opens a task from Home's search.
    Future<void> openTask(String name) async {
      await home();
      await waitFor(find.byType(HomeCalendar)); // Home is loading before
      // As the keyboard hands it over. `enterText` reaches this box only the
      // first time on a real device.
      tester
          .state<EditableTextState>(
            find.descendant(
              of: field('Search tasks'),
              matching: find.byType(EditableText),
            ),
          )
          .userUpdateTextEditingValue(
            TextEditingValue(text: name),
            SelectionChangedCause.keyboard,
          );
      await waitFor(find.widgetWithText(TaskRow, name));
      await tap(find.widgetWithText(TaskRow, name));
      await waitFor(find.byTooltip('Discussion'));
    }

    // Start signed out: a token left from before a reseed is a 401, which
    // the harness would count as a failure.
    await const FlutterSecureStorage().deleteAll();
    app.main();
    await waitFor(find.text('Log in'), seconds: 40);

    await step('a wrong password is refused', () async {
      await signIn(mira, 'nope');
      await waitFor(find.text('Credentials invalid'));
    });

    await step('Mira signs in and sees her projects', () async {
      await signIn(mira);
      await waitFor(find.text('Home'));
      await waitFor(find.text('tasko-web'));
      expect(find.text('tasko-app'), findsWidgets);
      // She isn't in it; and a cancelled project leaves Home (0029).
      expect(find.text('brand-refresh'), findsNothing);
      expect(find.text('legacy-cms'), findsNothing);
    });

    await step('a chip shows only its own tasks', () async {
      await tap(find.text('tasko-web'));
      await waitFor(find.byType(TaskRow));
      expect(find.textContaining('tasko-web · '), findsWidgets);
      expect(find.textContaining('tech · '), findsNothing);
      await tap(find.text('All Tasks'));
    });

    await step('a task with no proof rule: start it, then done', () async {
      await openTask('Write onboarding copy');
      await tap(find.text('Start Working'));
      await tap(find.text('Mark done'));
      await waitFor(find.text('Mark done'), gone: true);
      await home();
    });

    const link = 'https://example.com/phone-check';
    const made = 'Phone check task';

    await step('Mira gives Budi a task that needs a link', () async {
      await home();
      await tap(find.text('tasko-web'));
      await tap(find.byTooltip('Create'));
      await tap(find.text('New Task'));
      await tester.enterText(field('New task'), made);
      await tap(find.byTooltip('Assignee'));
      await tap(find.text('Budi'));
      await tap(find.text('Done'));
      await tap(find.byTooltip('Proof'));
      await tap(find.text('URL link'));
      await tap(find.text('Done')); // the picker's
      await tap(find.text('Done')); // the sheet's
      await waitFor(field('New task'), gone: true);
      await openTask(made);
      await waitFor(find.text('Budi'));
    });

    Future<void> sendLink() async {
      await tap(find.text('Submit proof'));
      await tester.enterText(find.byType(TextField).last, link);
      await tap(find.text('Send for review'));
      await waitFor(find.text('Waiting for review'));
    }

    await step('Budi starts it and sends the link', () async {
      await switchTo(budi);
      await openTask(made);
      await tap(find.text('Start Working'));
      await sendLink();
    });

    await step('Mira rejects it with a reason', () async {
      await switchTo(mira);
      await openTask(made);
      await tap(find.text('Reject'));
      await tester.enterText(find.byType(TextField).last, 'Wrong page');
      await tap(find.widgetWithText(FilledButton, 'Reject'));
      await waitFor(find.text('Approve'), gone: true);
    });

    await step('Budi sees why, and sends it again', () async {
      await switchTo(budi);
      await openTask(made);
      await tap(find.byTooltip('Submitted proofs'));
      await waitFor(find.textContaining('Wrong page'));
      await openTask(made);
      await sendLink();
    });

    await step('Mira approves it', () async {
      await switchTo(mira);
      await openTask(made);
      await tap(find.text('Approve'));
      await waitFor(find.text('Approve'), gone: true);
    });

    // After every step that taps this chip: the harness's long press leaves it
    // deaf to the harness's next tap. A real finger's doesn't.
    await step('Mira shares a project, and turns the link off', () async {
      await home();
      await waitFor(find.text('tasko-web'));
      await tester.longPress(find.text('tasko-web').first);
      await tap(find.text('Share'));
      await waitFor(find.text('Share “tasko-web”'));
      await tap(find.byType(Switch));
      await waitFor(find.textContaining('/s/tasko-web-'));
      await tap(find.byType(Switch));
      await tap(find.text('Turn off'));
      await waitFor(find.textContaining('/s/tasko-web-'), gone: true);
      await tap(find.text('Done'));
    });

    await step('a comment keeps both of its files', () async {
      FilePickerPlatform.instance = _Picker([
        _Picked('first note.txt', utf8.encode('The first file.')),
        _Picked('second note.txt', utf8.encode('The second file.')),
      ]);
      await openTask('Prepare the sprint demo'); // no comments yet
      await tap(find.byTooltip('Discussion'));
      await tap(find.byTooltip('Attach files'));
      await tester.enterText(field('Write a comment…'), 'Two notes');
      await tap(find.byTooltip('Send'));
      await waitFor(find.text('DISCUSSION · 1'), seconds: 60);
      await waitFor(find.text('first note.txt'));
      expect(find.text('second note.txt'), findsOneWidget);
    });

    await step('a file opens for her, not for whoever has its link', () async {
      final note = tester.widget<FileCell>(find.byType(FileCell).first).file;
      expect((await http.get(Uri.parse(note.url))).statusCode, 401);
      final lent = await http.get(await addressForOtherApps(note.url));
      expect(lent.body, contains('file.'));

      FilePickerPlatform.instance = _Picker([
        _Picked('blue.png', base64Decode(_bluePng)),
      ]);
      await tap(find.byTooltip('Attach files'));
      await tester.enterText(field('Write a comment…'), 'A picture');
      await tap(find.byTooltip('Send'));
      await waitFor(find.text('DISCUSSION · 2'), seconds: 60);
      await waitFor(
        find.descendant(
          of: find.byWidgetPredicate(
            (w) => '${w.key}'.contains('comment-image-'),
          ),
          matching: find.byWidgetPredicate(
            (w) => w is RawImage && w.image != null,
          ),
        ),
        seconds: 40,
      );
      expect(find.byIcon(Icons.broken_image_outlined), findsNothing);
    });

    await step('her notifications open, and are marked read', () async {
      await home();
      await tap(find.byTooltip('Notifications, unread'));
      await waitFor(find.text('Notifications'));
      await tap(find.text('Mark all read'));
      await home();
      await waitFor(find.byTooltip('Notifications'));
    });

    await step('a plain member can’t make a recurring task', () async {
      await tap(find.byTooltip('Recurring'));
      await waitFor(find.text('Standup notes'));
      await tap(find.byTooltip('Create'));
      await waitFor(find.text('New Task'));
      expect(find.text('New Recurring Task'), findsNothing);
      await tester.tapAt(const Offset(10, 600)); // closes the menu
      await waitFor(find.text('New Task'), gone: true);
    });

    await step('Ana makes one, and it is listed', () async {
      await switchTo(ana);
      await waitFor(find.byType(HomeCalendar)); // who may create what
      await tap(find.byTooltip('Recurring'));
      await tap(find.byTooltip('Create'));
      await tap(find.text('New Recurring Task'));
      await tester.enterText(field('New recurring task'), 'Phone check weekly');
      await tap(find.text('Done'));
      await waitFor(field('New recurring task'), gone: true);
      await tester.scrollUntilVisible(
        find.text('Phone check weekly'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(ListView).hitTestable(),
              matching: find.byType(Scrollable),
            )
            .first,
      );
    });

    await step('signing out returns to the sign-in screen', signOut);

    expect(failed, isEmpty);
  });
}

/// Stands in for the phone's own file picker, which a test can't tap.
class _Picker extends FilePickerPlatform {
  _Picker(this.files);

  final List<PlatformFile> files;

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => files;
}

/// A blue square.
const _bluePng =
    'iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAIAAAD8GO2jAAAAO0lEQVR4nO3RQREAMAjEwKNeqqzyMVEJ4cMvK+CYCXVfZ9NZXY8HBvwBMhEyETIRMhEyETIRMhEyUcgHH/EBs6e/rHUAAAAASUVORK5CYII=';

/// A small file, held in memory. Only what the composer reads is here.
final class _Picked extends PlatformFile {
  _Picked(this.name, this._bytes);

  @override
  final String name;
  final Uint8List _bytes;

  @override
  Uri get uri => Uri(scheme: 'memory', path: name);

  @override
  int lengthSync() => _bytes.length;

  @override
  Future<int> length() async => _bytes.length;

  @override
  Future<Uint8List> readAsBytes() async => _bytes;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
