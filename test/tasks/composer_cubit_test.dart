import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tasko/tasks/composer_cubit.dart';
import 'package:tasko/tasks/http_tasks_api.dart';
import 'package:tasko/tasks/models.dart';
import 'package:tasko/tasks/upload_rules.dart';

PickedFile file(String name, {int? size = 3, int bytes = 3}) =>
    (name: name, size: size, read: () async => Uint8List(bytes));

/// v2-B35: a comment being written, with its files.
void main() {
  late List<(String, List<String>)> sent;
  Object? failure;
  late ComposerCubit c;
  setUp(() {
    sent = [];
    failure = null;
    c = ComposerCubit((text, files) async {
      if (failure != null) throw failure!;
      sent.add((text, [for (final f in files) f.name]));
    });
  });
  List<String> names() => [for (final f in c.state.files) f.name];

  test('picks, removes one, and sends the rest with the text', () async {
    final b = file('b.pdf');
    expect(c.add([file('a.png'), b]), isNull);
    expect(c.add([file('c.zip')]), isNull);
    c.remove(b);
    expect(names(), ['a.png', 'c.zip']);
    expect(await c.send('  Two files '), isNull);
    expect(sent.single.$1, 'Two files');
    expect(sent.single.$2, ['a.png', 'c.zip']);
    expect(c.state, (files: const <PickedFile>[], sending: false));
  });

  test('sends text alone or files alone, and nothing when empty', () async {
    expect(c.canSend('  '), isFalse);
    await c.send('  ');
    expect(sent, isEmpty);
    await c.send('hi');
    c.add([file('a.png')]);
    expect(c.canSend(''), isTrue);
    await c.send('');
    expect([for (final s in sent) s.$1], ['hi', '']);
  });

  test('two picks of the same file are two files', () {
    final a = file('a.png');
    c.add([a, file('a.png')]);
    c.remove(a);
    expect(names(), ['a.png']);
  });

  test('a file that can’t be sent is named; the others are kept', () {
    for (final (f, why) in [
      (file('run.EXE'), "run.EXE: this type of file can't be sent"),
      (
        file('photo.heic'),
        'photo.heic: an image must be a JPG, PNG, WebP or GIF',
      ),
      (file('none.txt', size: 0), 'none.txt: the file is empty'),
      (
        file('big.zip', size: fileMaxBytes + 1),
        'big.zip: the file must be 10 MB or less',
      ),
    ]) {
      expect(c.add([f]), why);
    }
    expect(c.add([file('x.js'), file('ok.txt')]), startsWith('x.js'));
    expect(names(), ['ok.txt']);
    expect(c.add([file('just.zip', size: fileMaxBytes)]), isNull);
  });

  test('ten files at most', () {
    expect(c.add([for (var i = 0; i < 9; i++) file('$i.txt')]), isNull);
    expect(
      c.add([file('9.txt'), file('10.txt')]),
      'A comment takes 10 files at most',
    );
    expect(names(), hasLength(10));
    expect(names().last, '9.txt');
  });

  test('a failure keeps the files, and a retry sends them', () async {
    c.add([file('a.png')]);
    failure = const ApiException(503, 'The file could not be saved. Try again');
    expect(await c.send('hi'), 'The file could not be saved. Try again');
    expect(names(), ['a.png']);
    expect(c.state.sending, isFalse);
    failure = TimeoutException('no network');
    expect(
      await c.send('hi'),
      "Couldn't send. Check your connection and try again",
    );
    failure = null;
    expect(await c.send('hi'), isNull);
    expect(sent.single.$2, ['a.png']);
    expect(names(), isEmpty);
  });

  test('a file of unknown size is checked once read', () async {
    c.add([file('big.zip', size: null, bytes: fileMaxBytes + 1)]);
    expect(await c.send(''), 'big.zip: the file must be 10 MB or less');
    expect(sent, isEmpty);
  });

  test('a file that is gone from the phone is named', () async {
    c.add([
      (name: 'gone.pdf', size: 3, read: () async => throw Exception('gone')),
    ]);
    expect(await c.send('hi'), "Couldn't read gone.pdf");
    expect(sent, isEmpty);
  });

  test('while sending, nothing is added, removed or sent twice', () async {
    final answer = Completer<void>();
    var calls = 0;
    final a = file('a.png');
    c = ComposerCubit((_, _) {
      calls++;
      return answer.future;
    })..add([a]);
    final first = c.send('hi');
    await pumpEventQueue();
    expect(c.state.sending, isTrue);
    c.add([file('b.png')]);
    c.remove(a);
    expect(c.canSend('hi'), isFalse);
    await c.send('hi');
    expect(names(), ['a.png']);
    await c.close(); // leaving the page is fine too
    answer.complete();
    expect(await first, isNull);
    expect(calls, 1);
  });

  test('a File proof is a document', () {
    expect(proofFileError('Report.PDF'), isNull);
    expect(proofFileError('a.csv'), isNull);
    for (final name in ['a.zip', 'a.png', 'proof', 'pdf']) {
      expect(proofFileError(name), startsWith('$name: the proof must be'));
    }
  });
}
