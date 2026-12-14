import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/core/theme/app_theme.dart';
import 'package:tasko/tasks/fixture_tasks_api.dart';
import 'package:tasko/tasks/http_tasks_api.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/screens/task_detail_page.dart';
import 'package:tasko/tasks/screens/task_detail_parts.dart';
import 'package:tasko/tasks/task_detail_cubit.dart';
import 'package:tasko/tasks/upload_rules.dart';
import 'package:tasko/tasks/widgets/comment_composer.dart';

import '../fixture.dart';

/// v2-B35: what is on screen while a comment or a proof is on its way.
void main() {
  final today = DateTime(2026, 10, 7, 10);

  testWidgets('the text stays until it is sent; a failure keeps it', (
    tester,
  ) async {
    var answer = Completer<void>();
    final sent = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: darkTheme,
        home: Scaffold(
          body: CommentComposer(
            onSend: (text, _) {
              sent.add(text);
              return answer.future;
            },
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Shipping it');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    expect(find.byTooltip('Sending'), findsOneWidget);
    expect(find.text('Shipping it'), findsOneWidget);
    await tester.tap(find.byTooltip('Sending')); // off while sending
    expect(sent, hasLength(1));

    answer.completeError(const ApiException(503, 'Try again'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Shipping it'), findsOneWidget);

    answer = Completer()..complete();
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    await tester.pump();
    expect(sent, ['Shipping it', 'Shipping it']);
    expect(find.text('Shipping it'), findsNothing);
    await tester.pump(const Duration(seconds: 10)); // the toast goes
  });

  for (final (mode, theme) in [('dark', darkTheme), ('light', lightTheme)]) {
    testWidgets('$mode: picked files wait above the field, can be taken off, '
        'and go with the comment', (tester) async {
      var answer = Completer<void>();
      final sent = <List<String>>[];
      PickedFile picked(String name, List<int> bytes) => (
        name: name,
        size: bytes.length,
        read: () async => Uint8List.fromList(bytes),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: CommentComposer(
              pickFiles: () async => [
                picked('shot.png', _pixel),
                picked('a very long name for a document.pdf', [1]),
                picked('run.exe', [1]),
                picked('broken.jpg', [1]),
              ],
              onSend: (_, files) {
                sent.add([for (final f in files) f.name]);
                return answer.future;
              },
            ),
          ),
        ),
      );
      await tester.tap(find.byTooltip('Attach files'));
      await tester.pump();
      await tester.pump();
      expect(
        find.text("run.exe: this type of file can't be sent"),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 10));
      expect(find.text('a very long name for a document.pdf'), findsOneWidget);
      expect(find.bySemanticsLabel('Remove shot.png'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const ValueKey('remove-broken.jpg')));
      await tester.pump();
      await tester.tap(find.byTooltip('Send')); // files only
      await tester.pump();
      await tester.pump();
      expect(sent.single, ['shot.png', 'a very long name for a document.pdf']);
      // Nothing can be changed while it is on its way.
      expect(find.byKey(const ValueKey('remove-shot.png')), findsNothing);
      await tester.tap(find.byTooltip('Attach files'));
      await tester.pump();
      expect(find.byKey(const ValueKey('remove-broken.jpg')), findsNothing);

      answer.completeError(const ApiException(503, 'Try again'));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('remove-shot.png')), findsOneWidget);
      answer = Completer()..complete();
      await tester.tap(find.byTooltip('Send'));
      await tester.pump();
      await tester.pump();
      expect(sent, hasLength(2));
      expect(find.byKey(const ValueKey('remove-shot.png')), findsNothing);
      await tester.pump(const Duration(seconds: 10));
    });
  }

  testWidgets('a failure is told even after leaving the page', (tester) async {
    final answer = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        theme: darkTheme,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  body: CommentComposer(onSend: (_, _) => answer.future),
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Late');
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    answer.completeError(const ApiException(503, 'Try again'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Try again'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('the task’s own thread sends the same way', (tester) async {
    final api = fixtureApi(today: today);
    final cubit = TaskDetailCubit(api, api.taskOf('web-today'));
    await cubit.load();
    await tester.pumpWidget(
      MaterialApp(
        theme: darkTheme,
        home: Scaffold(
          body: BlocProvider.value(
            value: cubit,
            child: TaskDiscussion(now: today, onOpenImage: (_, _) {}),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Bringing it');
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(cubit.state.detail!.comments.last.body, 'Bringing it');
    expect(find.text('DISCUSSION · 3'), findsOneWidget);
  });

  group('a proof from the phone', () {
    late _Picker picker;
    late _SlowUpload api;

    /// The real detail page, on [viewer]'s [task], with a stand-in picker.
    Future<void> open(WidgetTester tester, String viewer, String task) async {
      tester.view.physicalSize = const Size(393 * 3, 852 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      FilePickerPlatform.instance = picker = _Picker();
      api = _SlowUpload(fixtureJson(), today: today, viewer: viewer);
      await tester.pumpWidget(
        MaterialApp(
          theme: darkTheme,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => openTaskDetail(
                context,
                api: api,
                task: api.taskOf(task),
                today: today,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('"Sending proof…" until it is over; a failure can be retried', (
      tester,
    ) async {
      await open(tester, 'budi', 'web-needs-proof');
      picker.file = _Picked('shot.png', [1]);
      await tester.tap(find.text('Submit proof'));
      await tester.pump();
      await tester.pump();
      expect(picker.type, FileType.image);
      expect(find.text('Sending proof…'), findsOneWidget);
      await tester.tap(find.text('Sending proof…')); // off meanwhile
      await tester.pump();
      expect((picker.asked, api.uploads), (1, 1));

      api.answer.completeError(
        const ApiException(503, 'The file could not be saved. Try again'),
      );
      await tester.pump();
      await tester.pump();
      expect(
        find.text('The file could not be saved. Try again'),
        findsOneWidget,
      );
      expect(find.text('Submit proof'), findsOneWidget);

      api.answer = Completer()..complete();
      await tester.tap(find.text('Submit proof'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(find.text('Waiting for review'), findsOneWidget);
    });

    testWidgets('a File task asks for documents, and refuses the rest', (
      tester,
    ) async {
      await open(tester, 'ana', 'web-self-review');
      picker.file = _Picked('site.zip', [1]);
      await tester.tap(find.text('Submit proof'));
      await tester.pump();
      await tester.pump();
      expect(picker.type, FileType.custom);
      expect(picker.extensions, containsAll(['pdf', 'docx', 'csv']));
      expect(
        find.textContaining('site.zip: the proof must be a PDF'),
        findsOneWidget,
      );
      expect(api.uploads, 0);
      await tester.pump(const Duration(seconds: 10));
    });
  });
}

/// A 1 x 1 PNG.
final _pixel = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9'
  'awAAAABJRU5ErkJggg==',
);

/// Stands in for the phone's picker.
class _Picker extends FilePickerPlatform {
  PlatformFile? file;
  FileType? type;
  List<String>? extensions;
  int asked = 0;

  @override
  Future<PlatformFile?> pickFile({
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
  }) async {
    asked++;
    this.type = type;
    extensions = allowedExtensions;
    return file;
  }
}

final class _Picked extends PlatformFile {
  _Picked(this.name, this.bytes);

  final List<int> bytes;

  @override
  final String name;

  @override
  Uri get uri => Uri.file('/tmp/$name');

  @override
  Never get xFile => throw UnimplementedError();

  @override
  int lengthSync() => bytes.length;

  @override
  Future<int?> length() async => bytes.length;

  @override
  Future<Uint8List> readAsBytes() async => Uint8List.fromList(bytes);

  @override
  Stream<Uint8List> readAsByteStream() => Stream.fromFuture(readAsBytes());
}

class _SlowUpload extends FixtureTasksApi {
  _SlowUpload(super.json, {required super.today, super.viewer})
    : super.fromJson();

  var answer = Completer<void>();
  int uploads = 0;

  @override
  Future<Task> uploadProof(Task task, FileUpload file) async {
    uploads++;
    await answer.future;
    return super.uploadProof(task, file);
  }
}
