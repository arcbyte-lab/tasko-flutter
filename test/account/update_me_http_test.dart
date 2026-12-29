import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tasko/tasks/http_tasks_api.dart';

/// v2-B12, v2-B45: the profile's calls to `/api/v2`.
void main() {
  const mira =
      '{"id":1,"name":"Mira L","email":"mira@arcbyte.dev","avatar":null,"mustChangePassword":false}';

  Future<(http.Request, T)> call<T>(
    Future<T> Function(HttpTasksApi api) ask,
    http.Response answer,
  ) async {
    late http.Request sent;
    final api = HttpTasksApi(
      't',
      baseUrl: 'http://api',
      client: MockClient((req) async {
        sent = req;
        return answer;
      }),
    );
    final got = await ask(api);
    return (sent, got);
  }

  test('a new name', () async {
    final (sent, user) = await call(
      (api) => api.rename('Mira L'),
      http.Response(mira, 200),
    );
    expect((sent.method, sent.url.path), ('PATCH', '/me'));
    expect(jsonDecode(sent.body), {'name': 'Mira L'});
    expect(user.name, 'Mira L');
  });

  test('a code for a new email, and the code back', () async {
    final (sent, _) = await call(
      (api) => api.sendEmailCode('mira@arcbyte.dev'),
      http.Response('', 204),
    );
    expect((sent.method, sent.url.path), ('POST', '/me/email'));
    expect(jsonDecode(sent.body), {'email': 'mira@arcbyte.dev'});

    final (back, user) = await call(
      (api) => api.confirmEmail('481923'),
      http.Response(mira, 200),
    );
    expect((back.method, back.url.path), ('POST', '/me/email/confirm'));
    expect(jsonDecode(back.body), {'code': '481923'});
    expect(user.email, 'mira@arcbyte.dev');
  });
}
