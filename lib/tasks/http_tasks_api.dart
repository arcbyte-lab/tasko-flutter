import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'tasks_api.dart';

/// The API's address. Point a debug build at a local tasko-go with
/// `adb reverse tcp:9000 tcp:9000` and
/// `--dart-define=API_URL=http://localhost:9000`.
const apiUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'https://tasko-api.vidtandjung.workers.dev',
);

/// A non-2xx answer. The server's message is plain text, meant for the user.
class ApiException implements Exception {
  const ApiException(this.status, this.message, {this.code});

  final int status;
  final String message;

  /// The server's machine-readable `error`, when it sends one
  /// (`password_change_required`, v2-A4).
  final String? code;

  @override
  String toString() => message;
}

/// Why the server turned down what was sent, in its own words (400, 422);
/// null for anything else, such as no network.
String? refusalOf(Object error) => switch (error) {
  ApiException(status: 400 || 422, :final message) when message.isNotEmpty =>
    message,
  _ => null,
};

/// `POST /auth/login`: a 30-day bearer token and the user.
Future<(String, User)> login(
  String nik,
  String password, {
  http.Client? client,
  String baseUrl = apiUrl,
}) async {
  final c = client ?? http.Client();
  final res = await c.post(
    Uri.parse('$baseUrl/auth/login'),
    headers: {'content-type': 'application/json'},
    body: jsonEncode({'nik': nik, 'password': password}),
  );
  if (client == null) c.close();
  if (res.statusCode != 200) throw ApiException(res.statusCode, res.body);
  final json = jsonDecode(res.body) as Map<String, dynamic>;
  return (json['token'] as String, _user(json['user']));
}

/// [TasksApi] over Tasko-API's routes. Every call carries [token]; a 401
/// (expired or logged out elsewhere) calls [onUnauthorized] before throwing.
class HttpTasksApi implements TasksApi {
  HttpTasksApi(
    this.token, {
    http.Client? client,
    this.baseUrl = apiUrl,
    this.onUnauthorized,
    this.onPasswordChangeRequired,
  }) : _client = client ?? http.Client();

  final String token;
  final String baseUrl;
  final void Function()? onUnauthorized;

  /// A 403 `password_change_required` (v2-A4): the user must change their
  /// password before anything else answers.
  final void Function()? onPasswordChangeRequired;
  final http.Client _client;

  /// [logOutOn401] is false where a 401 means a wrong password, not an
  /// expired login.
  Future<dynamic> _send(
    String method,
    String path, [
    Object? body,
    bool logOutOn401 = true,
  ]) async {
    final req = http.Request(method, Uri.parse('$baseUrl$path'));
    if (body is List<int>) {
      // An upload: the file itself is the body (v2-A18).
      req.headers['content-type'] = 'application/octet-stream';
      req.bodyBytes = body;
    } else if (body != null) {
      req.headers['content-type'] = 'application/json';
      req.body = jsonEncode(body);
    }
    return _run(req, logOutOn401);
  }

  /// Sends [req] as the viewer and reads the answer.
  Future<dynamic> _run(http.BaseRequest req, [bool logOutOn401 = true]) async {
    req.headers['authorization'] = 'Bearer $token';
    final res = await http.Response.fromStream(await _client.send(req));
    if (res.statusCode == 401 && logOutOn401) onUnauthorized?.call();
    final code = _errorCode(res.body);
    if (res.statusCode == 403 && code == 'password_change_required') {
      onPasswordChangeRequired?.call();
    }
    if (res.statusCode >= 300) {
      throw ApiException(res.statusCode, res.body, code: code);
    }
    return res.body.isEmpty ? null : jsonDecode(res.body);
  }

  Future<dynamic> _get(String path) => _send('GET', path);

  String _tabPath(TaskTab tab) => '/tabs/${tab.kind.name}/${tab.id}';

  /// `/tasks/:id` or `/personal-tasks/:id`.
  String _taskPath(Task t) =>
      '/${t.personal ? 'personal-tasks' : 'tasks'}/${t.id}';

  /// `POST /auth/logout`: ends this token on the server.
  Future<void> logout() => _send('POST', '/auth/logout');

  @override
  Future<void> changePassword(String current, String newPassword) => _send(
    'POST',
    '/me/password',
    {'current': current, 'new': newPassword},
    false,
  );

  @override
  Future<User> me() async => _user(await _get('/me'));

  @override
  Future<User> rename(String name) async =>
      _user(await _send('PATCH', '/me', {'name': name}));

  @override
  Future<void> sendEmailCode(String email) =>
      _send('POST', '/me/email', {'email': email});

  @override
  Future<User> confirmEmail(String code) async =>
      _user(await _send('POST', '/me/email/confirm', {'code': code}));

  @override
  Future<List<TaskTab>> myTabs() async => [
    for (final t in await _get('/tabs')) _tab(t),
  ];

  @override
  Future<List<Task>> tasksFor(TaskTab tab) async => [
    for (final t in await _get('${_tabPath(tab)}/tasks')) _task(t),
  ];

  @override
  Future<Task> setStatus(
    Task task,
    TaskStatus status, {
    String? proofUrl,
  }) async => _task(
    await _send('PATCH', '${_taskPath(task)}/status', {
      'status': status.name,
      'proofUrl': ?proofUrl,
    }),
  );

  @override
  Future<User> uploadAvatar(List<int> bytes) async =>
      _user(await _send('PUT', '/me/avatar', bytes));

  @override
  Future<Task> uploadProof(Task task, FileUpload file) async => _task(
    await _send(
      'POST',
      '${_taskPath(task)}/proof?name=${Uri.encodeQueryComponent(file.name)}',
      file.bytes,
    ),
  );

  @override
  Future<List<Member>> membersOf(TaskTab tab) async => [
    for (final m in await _get('${_tabPath(tab)}/members')) _member(m),
  ];

  @override
  Future<Task> createTask(
    TaskTab tab, {
    required String name,
    String? description,
    required Priority priority,
    DateTime? dueDate,
    int? assigneeId,
    ProofKind? proofRule,
  }) async => _task(
    await _send('POST', '${_tabPath(tab)}/tasks', {
      'name': name,
      'description': description,
      'priority': priority.level,
      'dueDate': _date(dueDate),
      'assigneeId': ?assigneeId,
      'proofRule': ?proofRule?.name,
    }),
  );

  @override
  Future<Task> updateTask(Task task) async => _task(
    await _send('PATCH', _taskPath(task), {
      'name': task.name,
      'description': task.description,
      'priority': task.priority.level,
      'dueDate': _date(task.dueDate),
      if (!task.personal) 'assigneeId': task.assigneeId,
      if (!task.personal) 'proofRule': task.proofRule?.name,
    }),
  );

  @override
  Future<TaskDetail> detail(Task task) async {
    final json = await _get('${_taskPath(task)}/detail');
    final proof = json['proof'];
    // v2-A17: `review` is {state: pending | approved | declined, note, by}.
    Proof toProof(Map<String, dynamic> p) {
      final r = p['review'] as Map<String, dynamic>? ?? const {};
      return Proof(
        url: p['url'] as String,
        author: _user(p['author']),
        createdAt: _time(p['createdAt'])!,
        kind: ProofKind.fromName(p['kind']) ?? ProofKind.link,
        review: switch (r['state']) {
          'approved' => ProofReview.approved,
          'declined' => ProofReview.rejected,
          _ => ProofReview.waiting,
        },
        note: r['note'] as String?,
        reviewer: r['by'] == null ? null : _user(r['by']),
        fileName: p['fileName'] as String?,
        size: p['size'] as int?,
      );
    }

    return TaskDetail(
      tab: _tab(json['tab']),
      subtasks: [for (final t in json['subtasks']) _task(t)],
      comments: [for (final c in json['comments']) _comment(c)],
      assignee: json['assignee'] == null ? null : _user(json['assignee']),
      proof: proof == null ? null : toProof(proof),
      proofs: [for (final p in json['proofs'] ?? const []) toProof(p)],
      extension: switch (json['extension']) {
        null => null,
        final x => ExtensionRequest(
          id: x['id'] as int,
          by: _user(x['by']),
          newDue: _time(x['newDue'])!,
          reason: x['reason'] as String? ?? '',
          rejected: x['state'] == 'rejected',
          decidedBy: x['decidedBy'] == null ? null : _user(x['decidedBy']),
          decisionReason: x['decisionReason'] as String?,
        ),
      },
      canDecideExtension: json['canDecideExtension'] as bool? ?? false,
      reviewers: [for (final u in json['reviewers'] ?? const []) _user(u)],
      canReview: json['canReview'] as bool,
      canArchive: json['canArchive'] as bool,
      canRequestExtension: json['canRequestExtension'] as bool,
      recurring: json['recurring'] == null
          ? null
          : _schedule(json['recurring']),
      canViewLog: json['canViewLog'] as bool? ?? false,
      readOnly: json['readOnly'] as bool? ?? false,
    );
  }

  @override
  Future<Task> createSubtask(
    Task parent,
    String name, {
    int? assigneeId,
  }) async => _task(
    await _send('POST', '${_taskPath(parent)}/subtasks', {
      'name': name,
      'assigneeId': ?assigneeId,
    }),
  );

  @override
  Future<Task> updateSubtask(
    Task parent,
    Task sub,
    String name, {
    int? assigneeId,
  }) async => _task(
    await _send('PATCH', '${_taskPath(parent)}/subtasks/${sub.id}', {
      'name': name,
      'assigneeId': ?assigneeId,
    }),
  );

  @override
  Future<void> deleteSubtask(Task parent, Task sub) =>
      _send('DELETE', '${_taskPath(parent)}/subtasks/${sub.id}', null);

  @override
  Future<Comment> addComment(
    Task task,
    String body, {
    List<FileUpload> files = const [],
  }) async {
    final path = '${_taskPath(task)}/comments';
    if (files.isEmpty) {
      return _comment(await _send('POST', path, {'body': body}));
    }
    final form = http.MultipartRequest('POST', Uri.parse('$baseUrl$path'));
    if (body.isNotEmpty) form.fields['body'] = body;
    for (final f in files) {
      form.files.add(
        // With brackets: PHP keeps only the last of several plain `files`.
        http.MultipartFile.fromBytes('files[]', f.bytes, filename: f.name),
      );
    }
    return _comment(await _run(form));
  }

  @override
  Future<Task> review(
    Task task, {
    required bool approve,
    String? reason,
  }) async => _task(
    await _send('POST', '/tasks/${task.id}/reviews', {
      'approve': approve,
      'reason': ?reason,
    }),
  );

  @override
  Future<void> archiveTask(Task task) =>
      _send('POST', '/tasks/${task.id}/archive', {});

  @override
  Future<void> requestExtension(Task task, DateTime newDue, String reason) =>
      _send('POST', '/tasks/${task.id}/deadline-requests', {
        'newDue': _date(newDue),
        'reason': reason,
      });

  @override
  Future<Task> decideExtension(
    Task task,
    ExtensionRequest request, {
    required bool approve,
    String? reason,
  }) async => _task(
    await _send(
      'POST',
      '/tasks/${task.id}/deadline-requests/${request.id}/decision',
      {'approve': approve, 'reason': ?reason},
    ),
  );

  @override
  Future<DiscussionList> discussions({String query = ''}) async {
    final json = await _get(
      '/discussions?q=${Uri.encodeQueryComponent(query)}',
    );
    return DiscussionList([
      for (final d in json['discussions'])
        Discussion(
          taskId: d['taskId'] as int,
          code: d['code'] as String?,
          name: d['name'] as String,
          tabName: d['tab']['name'] as String,
          lastAuthor: _user(d['last']['author']),
          lastBody: d['last']['body'] as String,
          lastFiles: d['lastFiles'] as int? ?? 0,
          lastAt: _time(d['last']['createdAt'])!,
          unread: d['unread'] as int,
          readOnly: d['readOnly'] as bool? ?? false,
        ),
    ], json['unread'] as int);
  }

  @override
  Future<void> markDiscussionRead(Task task) =>
      _send('POST', '/discussions/${task.id}/read', {});

  @override
  Future<List<AppNotification>> notifications() async => [
    for (final n in await _get('/notifications'))
      AppNotification(
        id: n['id'] as String,
        text: n['text'] as String,
        createdAt: _time(n['createdAt'])!,
        actor: n['actor'] == null ? null : _user(n['actor']),
        readAt: _time(n['readAt']),
        taskId: n['taskId'] as int?,
        projectId: n['projectId'] as int?,
      ),
  ];

  @override
  Future<void> markRead(String notificationId) =>
      _send('POST', '/notifications/$notificationId/read');

  @override
  Future<void> markAllRead() => _send('POST', '/notifications/read-all');

  /// `projects.due_date` is a day, so it goes out as the local `YYYY-MM-DD`.
  @override
  Future<TaskTab> createProject(
    int divisionId,
    String name, {
    String? description,
    DateTime? dueDate,
    List<NewMember> members = const [],
  }) async => _tab(
    await _send('POST', '/projects', {
      'divisionId': divisionId,
      'name': name,
      'description': ?description,
      'dueDate': ?dueDate?.toIso8601String().substring(0, 10),
      if (members.isNotEmpty)
        'members': [
          for (final m in members) {'userId': m.userId, 'role': m.role},
        ],
    }),
  );

  @override
  Future<ProjectInfo> projectInfo(TaskTab project) async =>
      _projectInfo(await _get('/projects/${project.id}'));

  @override
  Future<ProjectInfo> updateProject(
    TaskTab project, {
    String? name,
    String? description,
    DateTime? dueDate,
    bool clearDueDate = false,
  }) async {
    await _send('PATCH', '/projects/${project.id}', {
      'name': ?name,
      'description': ?description,
      if (clearDueDate)
        'dueDate': null
      else
        'dueDate': ?dueDate?.toIso8601String().substring(0, 10),
    });
    return projectInfo(project);
  }

  @override
  Future<TaskTab> duplicateProject(
    TaskTab project, {
    required String name,
    String? description,
    DateTime? dueDate,
    required CopyMode copy,
  }) async => _tab(
    await _send('POST', '/projects/${project.id}/clone', {
      'name': name,
      'description': ?description,
      'dueDate': ?dueDate?.toIso8601String().substring(0, 10),
      'copy': copy.name,
    }),
  );

  @override
  Future<void> cancelProject(TaskTab project) =>
      _send('POST', '/projects/${project.id}/cancel');

  @override
  Future<List<User>> searchUsers(String q) async => [
    for (final u in await _get('/users?q=${Uri.encodeQueryComponent(q)}'))
      _user(u),
  ];

  @override
  Future<Member> addMember(
    TaskTab project,
    int userId, {
    String role = 'member',
  }) async => _member(
    await _send('POST', '/projects/${project.id}/members', {
      'userId': userId,
      'role': role,
    }),
  );

  @override
  Future<Member> setMemberRole(
    TaskTab project,
    int userId,
    String role,
  ) async => _member(
    await _send('PATCH', '/projects/${project.id}/members/$userId', {
      'role': role,
    }),
  );

  @override
  Future<void> removeMember(TaskTab project, int userId) =>
      _send('DELETE', '/projects/${project.id}/members/$userId');

  @override
  Future<String?> shareLink(TaskTab tab) async =>
      (await _get('${_tabPath(tab)}/link'))['link']?['url'] as String?;

  @override
  Future<String> turnOnLink(TaskTab tab) async =>
      (await _send('POST', '${_tabPath(tab)}/link'))['link']['url'] as String;

  @override
  Future<void> turnOffLink(TaskTab tab) =>
      _send('DELETE', '${_tabPath(tab)}/link');

  String _linkPath(String code) => '/links/${Uri.encodeComponent(code)}';

  @override
  Future<SharedPlace> openLink(String code) async {
    final json = await _get(_linkPath(code));
    return (
      tab: _tab(json['tab']),
      sharedBy: _user(json['sharedBy']),
      tasks: [for (final t in json['tasks']) _task(t)],
      people: [for (final u in json['people']) _user(u)],
    );
  }

  @override
  Future<SharedTask> sharedTask(String code, int id) async {
    final json = await _get('${_linkPath(code)}/tasks/$id');
    final task = _task(json['task']);
    final people = [for (final u in json['people']) _user(u)];
    return (
      task: task,
      detail: TaskDetail(
        tab: _tab(json['tab']),
        subtasks: [for (final t in json['subtasks']) _task(t)],
        assignee: people.where((u) => u.id == task.assigneeId).firstOrNull,
        reviewers: [for (final u in json['reviewers']) _user(u)],
        readOnly: true,
        sharedBy: json['sharedBy']['name'] as String,
      ),
      people: people,
    );
  }

  @override
  Future<RecurringList> recurringFor(TaskTab division) async {
    final json = await _get('/divisions/${division.id}/recurring');
    return (
      canManage: json['canManage'] as bool,
      schedules: [for (final s in json['schedules']) _schedule(s)],
    );
  }

  @override
  Future<RecurringDetail> recurringTask(int id) async {
    final json = await _get('/recurring/$id');
    return (
      schedule: _schedule(json),
      canManage: json['canManage'] as bool,
      occurrences: [for (final t in json['occurrences']) _task(t)],
    );
  }

  @override
  Future<RecurringTask> createRecurring(
    TaskTab division, {
    required String name,
    String? note,
    required Priority priority,
    ProofKind? proofRule,
    int? assigneeId,
    required Repeat rule,
    required String dueTime,
    DateTime? startsOn,
  }) async => _schedule(
    await _send('POST', '/divisions/${division.id}/recurring', {
      'name': name,
      'note': note,
      'priority': priority.level,
      'proofRule': proofRule?.name,
      'assigneeId': assigneeId,
      'rule': {
        ..._ruleJson(rule, dueTime),
        'startsOn': ?(startsOn == null ? null : _day(startsOn)),
      },
    }),
  );

  @override
  Future<RecurringTask> updateRecurring(RecurringTask s) async => _schedule(
    await _send('PATCH', '/recurring/${s.id}', {
      'name': s.name,
      'note': s.description,
      'priority': s.priority.level,
      'proofRule': s.proofRule?.name,
      'assigneeId': s.assigneeId,
      'rule': _ruleJson(s.rule, s.dueTime),
    }),
  );

  @override
  Future<RecurringTask> pauseRecurring(int id) async =>
      _schedule(await _send('POST', '/recurring/$id/pause'));

  @override
  Future<RecurringTask> startRecurring(int id) async =>
      _schedule(await _send('POST', '/recurring/$id/start'));

  @override
  Future<RecurringTask> stopRecurring(int id) async =>
      _schedule(await _send('POST', '/recurring/$id/stop'));

  @override
  Future<void> deleteRecurring(int id) => _send('DELETE', '/recurring/$id');

  @override
  Future<Task> task(int id) async => _task(await _get('/tasks/$id'));

  @override
  Future<({List<MediaFolder> projects, List<MediaFolder> divisions})>
  mediaFolders() async {
    final json = await _get('/media/folders');
    return (
      projects: [for (final f in json['projects']) _folder(f)],
      divisions: [for (final f in json['divisions']) _folder(f)],
    );
  }

  @override
  Future<List<TaskFolder>> taskFolders(MediaFolder folder) async {
    final json = await _get('/media/folders/${folder.kind.name}/${folder.id}');
    return [
      for (final t in json['tasks'])
        TaskFolder(
          taskId: t['taskId'] as int,
          code: t['code'] as String?,
          name: t['name'] as String,
          files: t['files'] as int,
          lastUpdated: _time(t['lastUpdated']),
        ),
    ];
  }

  @override
  Future<List<MediaFile>> mediaFiles(int taskId) async {
    final json = await _get('/media/tasks/$taskId/files');
    return [for (final f in json['files']) _file(f)];
  }
}

/// The server speaks UTC ISO 8601; the app works in local time.
DateTime? _time(Object? s) =>
    s == null ? null : DateTime.parse(s as String).toLocal();

String? _date(DateTime? d) => d?.toUtc().toIso8601String();

User _user(dynamic j) => User(
  id: j['id'] as int,
  name: j['name'] as String,
  email: j['email'] as String?,
  avatar: j['avatar'] as String?,
  mustChangePassword: j['mustChangePassword'] as bool? ?? false,
);

MediaFolder _folder(dynamic j) => MediaFolder(
  kind: TabKind.values.byName(j['kind'] as String),
  id: j['id'] as int,
  name: j['name'] as String,
  division: j['division'] as String?,
  files: j['files'] as int,
  lastUpdated: _time(j['lastUpdated']),
);

TaskTab _tab(dynamic j) => TaskTab(
  TabKind.values.byName(j['kind'] as String),
  j['id'] as int,
  j['name'] as String,
  role: j['role'] as String?,
  divisionId: j['divisionId'] as int?,
  status: _projectStatus(j['status']),
);

/// `in_progress` → [ProjectStatus.inProgress]; null when absent or unknown.
ProjectStatus? _projectStatus(Object? s) => s is String
    ? ProjectStatus.values.asNameMap()[s.replaceAllMapped(
        RegExp(r'_(\w)'),
        (m) => m[1]!.toUpperCase(),
      )]
    : null;

ProjectInfo _projectInfo(dynamic j) {
  User? person(dynamic p) => p == null ? null : _user(p);
  final counts = j['counts'] as Map<String, dynamic>;
  return ProjectInfo(
    id: j['id'] as int,
    name: j['name'] as String,
    status: _projectStatus(j['status']) ?? ProjectStatus.inProgress,
    description: j['description'] as String?,
    dueDate: j['dueDate'] == null
        ? null
        : DateTime.parse(j['dueDate'] as String),
    divisionName: j['division']['name'] as String,
    owner: person(j['owner']),
    personInCharge: person(j['personInCharge']),
    memberCount: j['memberCount'] as int,
    counts: {
      TaskStatus.waiting: counts['waiting'] as int? ?? 0,
      TaskStatus.inProgress: counts['in_progress'] as int? ?? 0,
      TaskStatus.review: counts['review'] as int? ?? 0,
      TaskStatus.done: counts['done'] as int? ?? 0,
    },
  );
}

Member _member(dynamic j) => Member(
  _user(j['user']),
  j['role'] as String,
  joinedAt: _time(j['joinedAt']),
  division: j['division'] as String?,
);

Comment _comment(dynamic j) => Comment(
  author: _user(j['author']),
  body: j['body'] as String,
  createdAt: _time(j['createdAt'])!,
  files: [for (final f in j['files'] ?? const []) _file(f)],
);

MediaFile _file(dynamic j) => MediaFile(
  id: j['id'] as String,
  name: j['name'] as String,
  type: MediaType.values.byName(j['type'] as String),
  size: j['size'] as int?,
  mime: j['mime'] as String?,
  width: j['width'] as int?,
  height: j['height'] as int?,
  url: j['url'] as String,
  uploadedAt: _time(j['uploadedAt']),
  uploader: _user(j['uploader']),
);

Task _task(dynamic j) => Task(
  id: j['id'] as int,
  name: j['name'] as String,
  status: TaskStatus.values.byName(j['status'] as String),
  priority: Priority.fromLevel(j['priority'] as int),
  dueDate: _time(j['dueDate']),
  description: j['description'] as String?,
  assigneeId: j['assigneeId'] as int?,
  creatorId: j['creatorId'] as int?,
  proofRule: ProofKind.fromName(j['requiredProofType']),
  recurringTaskId: j['recurringTaskId'] as int?,
  personal: j['personal'] as bool,
  code: j['code'] as String?,
  parentId: j['parentId'] as int?,
  completedAt: _time(j['completedAt']),
);

const _frequency = {
  RepeatUnit.day: 'daily',
  RepeatUnit.week: 'weekly',
  RepeatUnit.month: 'monthly',
  RepeatUnit.year: 'yearly',
};

/// A day, not an instant: `YYYY-MM-DD`.
String _day(DateTime d) => d.toIso8601String().substring(0, 10);

/// A schedule's rule as v2-A24 reads it: `{frequency, every, weekdays,
/// dueTime, endsOn, endsAfter}`.
Map<String, Object?> _ruleJson(Repeat r, String dueTime) => {
  'frequency': _frequency[r.unit],
  'every': r.every,
  'weekdays': r.weekdays,
  'dueTime': dueTime,
  'endsOn': r.until == null ? null : _day(r.until!),
  'endsAfter': r.count,
};

/// A schedule as v2-A24 writes it; a task's detail sends only id, name and
/// rule.
RecurringTask _schedule(dynamic j) {
  final r = j['rule'] as Map<String, dynamic>;
  final assignee = j['assignee'] as Map<String, dynamic>?;
  return RecurringTask(
    id: j['id'] as int,
    divisionId: j['divisionId'] as int? ?? 0,
    creatorId: j['creatorId'] as int? ?? 0,
    name: j['name'] as String,
    description: j['note'] as String?,
    priority: Priority.fromLevel(j['priority'] as int? ?? 2),
    proofRule: ProofKind.fromName(j['proofRule']),
    assigneeId: assignee?['id'] as int?,
    assigneeName: assignee?['name'] as String?,
    rule: Repeat(
      every: r['every'] as int,
      unit: _frequency.entries.firstWhere((e) => e.value == r['frequency']).key,
      weekdays: [for (final d in r['weekdays']) d as int],
      until: r['endsOn'] == null ? null : DateTime.parse(r['endsOn'] as String),
      count: r['endsAfter'] as int?,
    ),
    dueTime: r['dueTime'] as String,
    runCount: j['runCount'] as int? ?? 0,
    nextRunAt: _time(j['nextRunAt']),
    status: switch (j['status']) {
      'notStarted' => RecurringStatus.notStarted,
      'paused' => RecurringStatus.paused,
      'ended' => RecurringStatus.ended,
      _ => RecurringStatus.active,
    },
    pausedAt: _time(j['pausedAt']),
  );
}

/// `{"error": "..."}` from a JSON error body; null for a text body.
String? _errorCode(String body) {
  if (!body.startsWith('{')) return null;
  try {
    return (jsonDecode(body) as Map<String, dynamic>)['error'] as String?;
  } on FormatException {
    return null;
  }
}
