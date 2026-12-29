import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tasko/tasks/discussion_cubit.dart';
import 'package:tasko/tasks/fixture_tasks_api.dart';
import 'package:tasko/tasks/home_cubit.dart';
import 'package:tasko/tasks/http_tasks_api.dart';
import 'package:tasko/tasks/models.dart';

import '../fixture.dart';

/// v2-B28: Discussion on the fixture's F6 cases (v2-A19, A20), as Mira.
void main() {
  final today = DateTime(2026, 10, 7, 10);
  late FixtureTasksApi api;
  setUp(() => api = fixtureApi(today: today));

  Future<List<String>> names([String q = '']) async => [
    for (final d in (await api.discussions(query: q)).discussions) d.name,
  ];

  test('her threads, newest first; two have something unread', () async {
    final l = await api.discussions();
    expect(l.discussions.map((d) => d.name).take(3), [
      'Publish the changelog',
      'Reply to the design review',
      'Fix the broken sign-up link',
    ]);
    expect(l.discussions, hasLength(7));
    expect(l.unread, 2);
    final today = l.discussions.firstWhere(
      (d) => d.name == 'Reply to the design review',
    );
    expect(today.unread, 2);
    expect(l.discussions.first.lastAuthor.name, 'Mira'); // "You: …"
  });

  test('search by name or code', () async {
    expect(await names('sign-up'), ['Fix the broken sign-up link']);
    final code = api.taskOf('web-today').code!;
    expect(await names(code.toLowerCase()), ['Reply to the design review']);
    expect(await names('nothing like this'), isEmpty);
  });

  test('the cancelled project’s thread is kept, and read-only', () async {
    final rows = (await api.discussions()).discussions;
    final cms = rows.firstWhere((d) => d.name == 'Migrate CMS users');
    expect(cms.readOnly, isTrue);
    expect(rows.where((d) => d.readOnly), hasLength(1));
  });

  test('opening a conversation reads it; the list shows that', () async {
    final c = ConversationCubit(api, api.taskOf('web-overdue'));
    await c.load();
    expect(c.state.comments, hasLength(3));
    expect(c.state.readOnly, isFalse);
    final l = await api.discussions();
    expect(
      l.discussions.firstWhere((d) => d.name.startsWith('Fix the')).unread,
      0,
    );
    expect(l.unread, 1);
  });

  test('a reply moves the thread to the top, as hers', () async {
    final c = ConversationCubit(api, api.taskOf('web-long'));
    await c.load();
    await c.send('  Thanks, I will ask the analytics owner. ');
    expect(
      c.state.comments.last.body,
      'Thanks, I will ask the analytics owner.',
    );
    final top = (await api.discussions()).discussions.first;
    expect(top.name, startsWith('Reconcile'));
    expect(top.lastAuthor.name, 'Mira');
  });

  test('a read-only thread takes no reply', () async {
    final c = ConversationCubit(api, api.taskOf('cms-frozen'));
    await c.load();
    expect(c.state.readOnly, isTrue);
    await c.send('hello');
    expect(c.state.comments, hasLength(1));
    expect(
      () => api.addComment(api.taskOf('cms-frozen'), 'hello'),
      throwsA(isA<ApiException>().having((e) => e.status, 'status', 409)),
    );
  });

  test('the seeded comments carry their files (v2-A39)', () async {
    final comments = (await api.detail(api.taskOf('web-extension'))).comments;
    expect(
      [
        for (final c in comments)
          (
            c.author.name,
            c.files.where((f) => f.type == MediaType.image).length,
            c.files.where((f) => f.type == MediaType.document).length,
          ),
      ],
      [('Ana', 1, 1), ('Mira', 5, 0), ('Budi', 0, 1), ('Mira', 1, 0)],
    );
    expect(comments.last.body, isEmpty);
    final row = (await api.discussions(query: 'pricing')).discussions.single;
    expect((row.lastBody, row.lastAuthor.name), ('', 'Mira'));
  });

  test('a comment of files only goes out, and Media lists them', () async {
    final task = api.taskOf('web-long');
    final c = ConversationCubit(api, task);
    await c.load();
    await c.send('', const [
      FileUpload(name: 'new shot.png', bytes: [1, 2]),
      FileUpload(name: 'list.csv', bytes: [3]),
    ]);
    final files = c.state.comments.last.files;
    expect(files.map((f) => f.name), ['new shot', 'list.csv']);
    expect(files.map((f) => f.type), [MediaType.image, MediaType.document]);
    expect(
      (await api.mediaFiles(task.id)).map((f) => f.name),
      containsAll(['new shot', 'list.csv']),
    );
  });

  test('HTTP sends files as a form, text alone as JSON', () async {
    final requests = <http.Request>[];
    final api = HttpTasksApi(
      'tok',
      baseUrl: 'https://api.test',
      client: MockClient((r) async {
        requests.add(r);
        return http.Response(
          jsonEncode({
            'author': {'id': 1, 'name': 'Mira'},
            'body': '',
            'createdAt': '2026-12-14T10:00:00Z',
            'files': [
              {
                'id': 'attachment-9',
                'source': 'attachment',
                'name': 'shot',
                'type': 'image',
                'size': 12,
                'mime': 'image/jpeg',
                'width': 60,
                'height': 40,
                'url': 'https://api.test/media/files/attachment-9?sig=x',
                'uploadedAt': '2026-12-14T10:00:00Z',
                'uploader': {'id': 1, 'name': 'Mira'},
              },
            ],
          }),
          201,
        );
      }),
    );
    const task = Task(id: 5, name: 'x', status: TaskStatus.waiting);
    final c = await api.addComment(
      task,
      'Hello',
      files: const [
        FileUpload(name: 'shot.png', bytes: [1, 2]),
        FileUpload(name: 'a.txt', bytes: [65]),
      ],
    );
    expect((c.files.single.name, c.files.single.width), ('shot', 60));
    final form = requests.single;
    expect(form.url.path, '/tasks/5/comments');
    expect(form.headers['authorization'], 'Bearer tok');
    expect(form.headers['content-type'], startsWith('multipart/form-data'));
    final raw = latin1.decode(form.bodyBytes);
    expect(raw, contains('name="body"'));
    expect(raw, contains('name="files[]"; filename="shot.png"'));
    expect(raw, contains('name="files[]"; filename="a.txt"'));

    await api.addComment(task, 'Hello');
    expect(jsonDecode(requests.last.body), {'body': 'Hello'});
  });

  test('the list cubit searches and keeps the search', () async {
    final c = DiscussionListCubit(api);
    await c.load();
    expect(c.state.list!.discussions, hasLength(7));
    expect(c.query, isEmpty);
    await c.load('sign-up');
    expect(c.state.list!.discussions, hasLength(1));
    await c.load();
    expect(c.query, 'sign-up', reason: 'a reload keeps the search');
  });

  test('Home counts unread threads for the nav bar’s dot', () async {
    final home = HomeCubit(api, now: () => today);
    await home.load();
    expect(home.state.chatsUnread, 2);
    home.chatsChanged(0);
    expect(home.state.chatsUnread, 0);
  });

  test('HTTP reads readOnly on a Discussion row', () async {
    final api = HttpTasksApi(
      'tok',
      baseUrl: 'https://api.test',
      onUnauthorized: () {},
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({
            'unread': 0,
            'discussions': [
              {
                'taskId': 1,
                'code': 'TECH-0001',
                'name': 'x',
                'tab': {'kind': 'project', 'id': 4, 'name': 'legacy-cms'},
                'last': {
                  'author': {'id': 1, 'name': 'Ana'},
                  'body': 'b',
                  'createdAt': '2026-10-07T10:00:00Z',
                },
                'unread': 0,
                'readOnly': true,
              },
            ],
          }),
          200,
        ),
      ),
    );
    expect((await api.discussions()).discussions.single.readOnly, isTrue);
  });
}
