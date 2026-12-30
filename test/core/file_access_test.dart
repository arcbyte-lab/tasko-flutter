import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tasko/core/file_access.dart';

void main() {
  const file = 'https://tasko.test/api/v2/media/files/proof-3';
  setUp(
    () => fileAccess = (baseUrl: 'https://tasko.test/api/v2', token: 'secret'),
  );
  tearDown(() => fileAccess = null);

  test('the token goes to Tasko\'s own files, and nowhere else', () {
    expect(fileHeaders(file), {'authorization': 'Bearer secret'});
    for (final other in [
      'https://example.com/media/files/proof-3',
      'https://tasko.test/api/v2.evil.com/media/files/proof-3',
      'https://tasko.test/api/v2/media/avatars/3?signature=x',
    ]) {
      expect(fileHeaders(other), isEmpty, reason: other);
    }
    fileAccess = null;
    expect(fileHeaders(file), isEmpty);
  });

  test('another app gets a link asked for with the token', () async {
    final asked = <http.Request>[];
    final client = MockClient((request) async {
      asked.add(request);
      return http.Response(
        '{"url":"https://tasko.test/open?signature=x"}',
        200,
      );
    });

    expect(
      '${await addressForOtherApps(file, client: client)}',
      'https://tasko.test/open?signature=x',
    );
    expect('${asked.single.method} ${asked.single.url}', 'POST $file/link');
    expect(asked.single.headers['authorization'], 'Bearer secret');
    expect(
      '${await addressForOtherApps('https://example.com/a', client: client)}',
      'https://example.com/a',
    );
    expect(asked, hasLength(1));
    await expectLater(
      addressForOtherApps(
        file,
        client: MockClient((_) async => http.Response('Not a member', 403)),
      ),
      throwsException,
    );
  });
}
