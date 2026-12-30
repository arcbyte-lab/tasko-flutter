import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tasko/tasks/http_tasks_api.dart';
import 'package:tasko/tasks/models.dart';

/// v2-B49: an extension as `/api/v2` sends it, and the decision going back
/// (v2-A69 in tasko-app).
void main() {
  const task = Task(id: 9, name: 'x', status: TaskStatus.inProgress);
  final sent = <(String, Map<String, dynamic>)>[];

  HttpTasksApi server(Map<String, dynamic>? extension) => HttpTasksApi(
    't',
    baseUrl: 'http://api',
    client: MockClient((req) async {
      if (req.method == 'POST') {
        sent.add((req.url.path, jsonDecode(req.body) as Map<String, dynamic>));
        return http.Response(
          jsonEncode({
            'id': 9,
            'name': 'x',
            'status': 'inProgress',
            'priority': 2,
            'personal': false,
          }),
          200,
        );
      }
      return http.Response(
        jsonEncode({
          'tab': {'kind': 'project', 'id': 1, 'name': 'tasko-web'},
          'subtasks': <Object>[],
          'comments': <Object>[],
          'canReview': false,
          'canArchive': false,
          'canRequestExtension': false,
          'canDecideExtension': extension?['state'] == 'pending',
          'extension': extension,
        }),
        200,
      );
    }),
  );

  final asked = {
    'id': 7,
    'state': 'pending',
    'by': {'id': 3, 'name': 'Budi'},
    'newDue': '2026-10-10T10:00:00Z',
    'reason': 'Waiting on QA',
    'decidedBy': null,
    'decisionReason': null,
  };

  test('waiting: who, until when, and why', () async {
    final d = await server(asked).detail(task);
    expect(d.canDecideExtension, isTrue);
    expect(d.extension!.by.name, 'Budi');
    expect(d.extension!.reason, 'Waiting on QA');
    expect(d.pendingExtension, DateTime.utc(2026, 10, 10, 10).toLocal());
  });

  test('rejected: by whom and why; nothing pends', () async {
    final d = await server({
      ...asked,
      'state': 'rejected',
      'decidedBy': {'id': 1, 'name': 'Mira'},
      'decisionReason': 'The date is fixed',
    }).detail(task);
    expect(d.extension!.rejected, isTrue);
    expect(d.extension!.decidedBy!.name, 'Mira');
    expect(d.extension!.decisionReason, 'The date is fixed');
    expect(d.pendingExtension, isNull);
  });

  test('none', () async {
    expect((await server(null).detail(task)).extension, isNull);
  });

  test('the decision names the request', () async {
    final api = server(asked);
    final request = (await api.detail(task)).extension!;
    await api.decideExtension(task, request, approve: false, reason: 'No');
    await api.decideExtension(task, request, approve: true);
    expect(sent.map((s) => s.$1).toSet(), {
      '/tasks/9/deadline-requests/7/decision',
    });
    expect(sent[0].$2, {'approve': false, 'reason': 'No'});
    expect(sent[1].$2, {'approve': true});
  });
}
