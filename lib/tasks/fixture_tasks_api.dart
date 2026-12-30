import '../account/profile_cubit.dart' show isValidEmail;
import 'http_tasks_api.dart' show ApiException;
import 'models.dart';
import 'recurring_rules.dart';
import 'task_rules.dart';
import 'tasks_api.dart';
import 'upload_rules.dart';

/// A [TasksApi] whose world is Tasko-API's exported seed variants
/// (`fixtures/variants.json`, v2-B2): the same cases and the same ids as
/// staging. Built for one viewer (Mira by default), answering as the server
/// would for them. Changes live in memory.
///
// ponytail: answers what the foundation reads; each feature fills in the
// routes it needs as it moves its tests here, then the old FakeTasksApi goes.
class FixtureTasksApi with FakeLinks implements TasksApi {
  /// [json] is the parsed fixture; [today] anchors "days from today".
  FixtureTasksApi.fromJson(
    Map<String, dynamic> json, {
    required DateTime today,
    String viewer = 'mira',
  }) : _json = json,
       _now = today,
       _today = DateTime(today.year, today.month, today.day) {
    _meId = idOf('users', viewer);
    for (final t in _list('tasks')) {
      // ponytail: an archived task is left out everywhere, as the server's
      // lists do; its detail isn't modelled until a test needs it.
      if (t['archivedDaysAgo'] != null) continue;
      _tasks[t['id'] as int] = _teamTask(t);
      _place[t['id'] as int] = (
        division: t['division'] as int,
        project: t['project'] as int?,
      );
    }
    for (final t in _list('personalTasks')) {
      if (t['owner'] == _meId) _personal[t['id'] as int] = _personalTask(t);
    }
    for (final n in _list('notifications')) {
      if (n['user'] == _meId) _notifications.add(_notification(n));
    }
    _loadDetailCases();
    for (final s in _list('recurring')) {
      _schedules[s['id'] as int] = _scheduleOf(s);
    }
    // A task in review was sent with its proof, as the seed script writes it,
    // unless `proofs` lists its submissions (v2-A16).
    for (final t in _tasks.values) {
      final kind = t.proofRule;
      if (t.status != TaskStatus.review || kind == null) continue;
      if (_proofs.containsKey(t.id)) continue;
      _proofs[t.id] = [
        Proof(
          url: kind == ProofKind.link
              ? 'https://example.com/proof/${t.id}'
              : 'proofs/${t.id}/proof.${kind == ProofKind.image ? 'png' : 'pdf'}',
          author: _user(t.assigneeId!),
          createdAt: DateTime.now().subtract(const Duration(hours: 1)),
          kind: kind,
        ),
      ];
    }
  }

  /// F5's cases (v2-A16, A17): submissions with their reviews, extension
  /// requests and comments. A submission's review is the first decision
  /// after it and before the next one, as the server pairs them.
  void _loadDetailCases() {
    DateTime ago(Map<String, dynamic> r) =>
        _now.subtract(Duration(hours: r['hoursAgo'] as int? ?? 0));
    List<Map<String, dynamic>> listed(String kind) =>
        _json[kind] == null ? const [] : _list(kind);
    final reviews = listed('reviews');
    final byTask = <int, List<Map<String, dynamic>>>{};
    for (final p in listed('proofs')) {
      (byTask[p['task'] as int] ??= []).add(p);
    }
    for (final MapEntry(key: taskId, value: sent) in byTask.entries) {
      final t = _tasks[taskId];
      if (t == null) continue;
      sent.sort((a, b) => ago(b).compareTo(ago(a))); // newest first
      _proofs[taskId] = [
        for (final (i, p) in sent.indexed)
          () {
            final at = ago(p);
            final next = i == 0 ? null : ago(sent[i - 1]);
            final r = reviews
                .where(
                  (r) =>
                      r['task'] == taskId &&
                      !ago(r).isBefore(at) &&
                      (next == null || ago(r).isBefore(next)),
                )
                .firstOrNull;
            final proof = Proof(
              url: 'https://example.com/proof/$taskId/${sent.length - i}',
              author: _user(p['user'] as int),
              createdAt: at,
              kind: ProofKind.link,
            );
            return r == null
                ? proof
                : proof.decided(
                    r['decision'] == 'approved'
                        ? ProofReview.approved
                        : ProofReview.rejected,
                    _user(r['reviewer'] as int),
                    note: r['reason'] as String?,
                  );
          }(),
      ];
    }
    for (final x in listed('extensionRequests')) {
      _extensions[x['task'] as int] = ExtensionRequest(
        id: x['id'] as int,
        by: _user(x['requester'] as int),
        newDue: _day(x['dueInDays'])!,
        reason: x['reason'] as String,
      );
    }
    for (final c in listed('comments')) {
      (_comments[c['task'] as int] ??= []).add(
        Comment(
          author: _user(c['user'] as int),
          body: c['body'] as String,
          createdAt: ago(c),
          files: [
            for (final a in listed('attachments'))
              if (a['comment'] == c['id']) _attachment(a),
          ],
        ),
      );
    }
    for (final list in _comments.values) {
      list.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    }
  }

  /// Who may decide [t] (0040), by name, whoever is viewing: a project
  /// task's creator, PIC and owner; a division task's creator and leads.
  List<User> _reviewersOf(Task t) {
    final place = _place[t.parentId ?? t.id]!;
    final ids = place.project != null
        ? [
            for (final m in _list('projectMembers'))
              if (m['project'] == place.project &&
                  (m['user'] == t.creatorId ||
                      m['role'] == 'owner' ||
                      m['role'] == 'person-in-charge'))
                m['user'] as int,
          ]
        : [
            for (final m in _list('divisionMembers'))
              if (m['division'] == place.division &&
                  (m['user'] == t.creatorId ||
                      m['role'] == 'admin' ||
                      m['role'] == 'supervisor'))
                m['user'] as int,
          ];
    return [
      for (final id in {...ids}) _user(id),
    ]..sort((a, b) => a.name.compareTo(b.name));
  }

  /// The server's checks for changing team task [t]: its project is open
  /// (0029).
  void _assertTaskOpen(Task t) {
    if (!t.personal && isReadOnly(_tabOf(t))) {
      throw const ApiException(409, 'This project is cancelled');
    }
  }

  /// The parent's creator, assignee or reviewers change its sub-tasks (0028).
  void _assertParentEditor(Task parent) {
    _assertTaskOpen(parent);
    if (parent.personal) return;
    if (parent.creatorId != _meId &&
        parent.assigneeId != _meId &&
        !isReviewer(parent, _tabOf(parent), _meId)) {
      throw const ApiException(
        403,
        "Only the task's creator, assignee or a reviewer can change its sub-tasks",
      );
    }
  }

  final Map<String, dynamic> _json;
  final DateTime _today;

  /// [today] with its time: "hours ago" count back from it.
  final DateTime _now;
  late int _meId;

  /// Tests: act as another seed user on the same data, e.g. to review a task
  /// someone else sent (0040).
  void viewAs(String viewer) => _meId = idOf('users', viewer);
  final _tasks = <int, Task>{};

  /// Where each team task lives.
  final _place = <int, ({int division, int? project})>{};
  final _personal = <int, Task>{};
  final _comments = <int, List<Comment>>{};

  /// Files sent in comments since the fixture was read, for Media.
  final _sentFiles = <int, List<MediaFile>>{};
  final _proofs = <int, List<Proof>>{};
  final _extensions = <int, ExtensionRequest>{};
  final _notifications = <AppNotification>[];
  var _nextId = 1000;

  List<Map<String, dynamic>> _list(String kind) =>
      (_json[kind] as List).cast<Map<String, dynamic>>();

  /// A case's integer id by its readable name: `idOf('tasks', 'web-review')`.
  int idOf(String kind, String slug) =>
      _list(kind).firstWhere((r) => r['slug'] == slug)['id'] as int;

  /// The task a case names, as it is now.
  Task taskOf(String slug) => _tasks[idOf('tasks', slug)]!;

  DateTime? _day(Object? daysFromToday) => daysFromToday == null
      ? null
      : DateTime(
          _today.year,
          _today.month,
          _today.day + (daysFromToday as int),
        );

  static TaskStatus _status(Object? s) => s == 'in_progress'
      ? TaskStatus.inProgress
      : TaskStatus.values.byName(s as String);

  static ProjectStatus _projectStatus(Object? s) => s == 'in_progress'
      ? ProjectStatus.inProgress
      : ProjectStatus.values.byName(s as String);

  User _user(int id) {
    final u = _list('users').firstWhere((u) => u['id'] == id);
    return User(
      id: id,
      name: u['name'] as String,
      email: u['email'] as String?,
      // A seeded photo (v2-A10) at a made-up link; the viewer's upload wins.
      avatar: id == _meId && _avatar != null
          ? _avatar
          : u['photo'] == null
          ? null
          : 'https://files.example/avatars/${u['photo']}',
      mustChangePassword: u['mustChangePassword'] as bool? ?? false,
    );
  }

  Task _teamTask(Map<String, dynamic> t) => Task(
    id: t['id'] as int,
    name: t['name'] as String,
    description: t['description'] as String?,
    status: _status(t['status']),
    priority: Priority.fromLevel(t['priority'] as int? ?? 2),
    // An occurrence falls due at its schedule's time, as the seed writes it.
    dueDate: _at(
      _day(t['dueInDays']),
      _recurringRow(t['recurring'])?['dueTime'],
    ),
    recurringTaskId: t['recurring'] as int?,
    assigneeId: t['assignee'] as int?,
    creatorId: t['creator'] as int,
    proofRule: ProofKind.fromName(t['proofRule']),
    parentId: t['parent'] as int?,
    code: t['code'] as String?,
    completedAt: _day(
      t['completedDaysAgo'] == null ? null : -(t['completedDaysAgo'] as int),
    ),
  );

  Task _personalTask(Map<String, dynamic> t) => Task(
    id: t['id'] as int,
    name: t['title'] as String,
    description: t['note'] as String?,
    status: _status(t['status']),
    priority: Priority.fromLevel(t['priority'] as int? ?? 2),
    dueDate: _day(t['dueInDays']),
    creatorId: t['owner'] as int,
    personal: true,
    completedAt: _day(
      t['completedDaysAgo'] == null ? null : -(t['completedDaysAgo'] as int),
    ),
  );

  TaskTab _divisionTab(Map<String, dynamic> d, String role) => TaskTab(
    TabKind.division,
    d['id'] as int,
    d['name'] as String,
    role: role,
  );

  TaskTab _projectTab(Map<String, dynamic> p, String role) => TaskTab(
    TabKind.project,
    p['id'] as int,
    p['name'] as String,
    role: role,
    divisionId: p['division'] as int,
    status: _projectStatus(p['status']),
  );

  /// The tab a team task lives in, with the viewer's role there. A cancelled
  /// project counts: its tasks still open, read-only (0029).
  TaskTab _tabOf(Task t) {
    if (t.personal) return TaskTab.private;
    return _allTabs().firstWhere((x) => _holds(x, t));
  }

  /// [tab] is where team task [t] lives.
  bool _holds(TaskTab tab, Task t) {
    final place = _place[t.parentId ?? t.id]!;
    return place.project != null
        ? tab.kind == TabKind.project && tab.id == place.project
        : tab.kind == TabKind.division && tab.id == place.division;
  }

  /// Every tab the viewer belongs to, cancelled projects included.
  List<TaskTab> _allTabs() => [
    TaskTab.private,
    for (final m in _list('divisionMembers').where((m) => m['user'] == _meId))
      _divisionTab(
        _list('divisions').firstWhere((d) => d['id'] == m['division']),
        m['role'] as String,
      ),
    for (final m in _list('projectMembers').where((m) => m['user'] == _meId))
      _projectTab(
        _list('projects').firstWhere((p) => p['id'] == m['project']),
        m['role'] as String,
      ),
  ];

  @override
  Future<User> me() async {
    final u = _user(_meId);
    return User(
      id: u.id,
      name: _name ?? u.name,
      email: _email ?? u.email,
      avatar: u.avatar,
      mustChangePassword: !_passwordChanged && u.mustChangePassword,
    );
  }

  String? _name;
  String? _email;

  /// The server's checks (v2-A9). Logins aren't modelled: the app signs out
  /// itself after an email change.
  @override
  Future<User> rename(String name) async {
    if (name.trim().isEmpty) {
      throw const ApiException(400, 'the name must not be empty');
    }
    _name = name.trim();
    return me();
  }

  /// The code that [confirmEmail] takes; the real one is in an email.
  static const emailCode = '481923';
  String? _newEmail;

  @override
  Future<void> sendEmailCode(String email) async {
    if (!isValidEmail(email)) {
      throw const ApiException(422, 'the email is not a valid address');
    }
    final taken = _list('users').any(
      (u) =>
          u['id'] != _meId &&
          (u['email'] as String?)?.toLowerCase() == email.toLowerCase(),
    );
    if (taken) throw const ApiException(409, 'That email is already in use');
    _newEmail = email;
  }

  @override
  Future<User> confirmEmail(String code) async {
    if (_newEmail == null) {
      throw const ApiException(
        410,
        'That code has expired. Ask for a new one.',
      );
    }
    if (code != emailCode) throw const ApiException(422, 'Incorrect code.');
    _email = _newEmail;
    _newEmail = null;
    return me();
  }

  String? _avatar;

  @override
  Future<User> uploadAvatar(List<int> bytes) async {
    _avatar = 'https://files.example/avatars/$_meId-${bytes.length}.png';
    return me();
  }

  var _passwordChanged = false;

  /// Every seeded user's password is "password"; the server's checks (v2-A4).
  @override
  Future<void> changePassword(String current, String newPassword) async {
    if (current != (_passwordChanged ? _password : 'password')) {
      throw const ApiException(401, 'The current password is wrong');
    }
    if (newPassword.length < 12) {
      throw const ApiException(
        400,
        'The new password field must be at least 12 characters.',
      );
    }
    if (newPassword == current) {
      throw const ApiException(
        400,
        'the new password must differ from the current one',
      );
    }
    _password = newPassword;
    _passwordChanged = true;
  }

  String? _password;

  /// As `/tabs` (v2-A7): a cancelled project leaves Home, the calendar and
  /// the counts (0029).
  @override
  Future<List<TaskTab>> myTabs() async =>
      _allTabs().where((t) => !t.cancelled).toList();

  @override
  Future<List<Task>> tasksFor(TaskTab tab) async {
    if (tab.kind == TabKind.private) return _personal.values.toList();
    return [
      for (final MapEntry(key: id, value: t) in _tasks.entries)
        if (t.parentId == null &&
            (tab.kind == TabKind.project
                ? _place[id]!.project == tab.id
                : _place[id]!.division == tab.id &&
                      _place[id]!.project == null))
          t,
    ];
  }

  Task _put(Task t) => (t.personal ? _personal : _tasks)[t.id] = t;

  @override
  Future<Task> setStatus(
    Task task,
    TaskStatus status, {
    String? proofUrl,
  }) async {
    final now = (task.personal ? _personal : _tasks)[task.id]!;
    _assertTaskOpen(now);
    // The parent gate (0028): no review or done while a sub-task is open.
    final finishing = status == TaskStatus.review || status == TaskStatus.done;
    if (finishing &&
        (now.personal ? _personal : _tasks).values.any(
          (s) => s.parentId == now.id && s.status != TaskStatus.done,
        )) {
      throw const ApiException(409, 'Finish its sub-tasks first');
    }
    if (proofUrl != null) {
      (_proofs[task.id] ??= []).insert(
        0,
        Proof(url: proofUrl, author: _user(_meId), createdAt: DateTime.now()),
      );
    }
    return _put(
      now.copyWith(
        status: status,
        completedAt: () => status == TaskStatus.done ? DateTime.now() : null,
      ),
    );
  }

  @override
  Future<Task> uploadProof(Task task, FileUpload file) async {
    final moved = await setStatus(task, TaskStatus.review);
    (_proofs[task.id] ??= []).insert(
      0,
      fakeUploadedProof(task, file, _user(_meId)),
    );
    return moved;
  }

  @override
  Future<List<Member>> membersOf(TaskTab tab) async {
    final List<Member> members = switch (tab.kind) {
      TabKind.project => [
        for (final m in _list(
          'projectMembers',
        ).where((m) => m['project'] == tab.id))
          Member(
            _user(m['user'] as int),
            m['role'] as String,
            division: _divisionOf(m['user'] as int),
          ),
      ],
      TabKind.division => [
        for (final m in _list(
          'divisionMembers',
        ).where((m) => m['division'] == tab.id))
          Member(
            _user(m['user'] as int),
            m['role'] as String,
            division: _divisionOf(m['user'] as int),
            joinedAt: _today.subtract(
              Duration(days: m['joinedDaysAgo'] as int? ?? 0),
            ),
          ),
      ],
      _ => [Member(_user(_meId), 'owner')],
    };
    // The viewer first, as the interface promises.
    return [
      ...members.where((m) => m.user.id == _meId),
      ...members.where((m) => m.user.id != _meId),
    ];
  }

  @override
  Future<Task> createTask(
    TaskTab tab, {
    required String name,
    String? description,
    required Priority priority,
    DateTime? dueDate,
    int? assigneeId,
    ProofKind? proofRule,
    Repeat? repeat,
  }) async {
    final personal = tab.kind == TabKind.private;
    // The server's checks (v2-A15).
    if (name.trim().isEmpty) {
      throw const ApiException(400, 'name must be a non-empty string');
    }
    if (personal && (assigneeId != null || proofRule != null)) {
      throw const ApiException(
        400,
        'A private task takes no assignee or proof',
      );
    }
    final id = ++_nextId;
    final t = Task(
      id: id,
      name: name,
      description: description,
      status: personal ? TaskStatus.todo : TaskStatus.waiting,
      priority: priority,
      dueDate: dueDate,
      assigneeId: personal ? null : assigneeId,
      creatorId: _meId,
      personal: personal,
      proofRule: personal ? null : proofRule,
      code: personal ? null : 'NEW-$id',
    );
    if (!personal) {
      _place[id] = (
        division: tab.kind == TabKind.division ? tab.id : tab.divisionId!,
        project: tab.kind == TabKind.project ? tab.id : null,
      );
    }
    return _put(t);
  }

  /// The server's checks (0018, 0040, v2-A17): the assignee edits the rest;
  /// only the creator or a reviewer changes the due date, the assignee or
  /// the proof rule, and the rule not while in review.
  @override
  Future<Task> updateTask(Task task) async {
    final before = (task.personal ? _personal : _tasks)[task.id]!;
    _assertTaskOpen(before);
    if (!before.personal) {
      final lead =
          before.creatorId == _meId ||
          isReviewer(before, _tabOf(before), _meId);
      if (!lead && before.assigneeId != _meId) {
        throw const ApiException(
          403,
          'Only the assignee, the creator or a reviewer can edit this task',
        );
      }
      if (!lead && task.assigneeId != before.assigneeId) {
        throw const ApiException(
          403,
          'Only the creator or a reviewer can reassign this task',
        );
      }
      if (!lead && task.dueDate != before.dueDate) {
        throw const ApiException(
          403,
          'Only the creator or a reviewer can change the due date; ask for an extension instead',
        );
      }
      if (task.proofRule != before.proofRule) {
        if (!lead) {
          throw const ApiException(
            403,
            'Only the creator or a reviewer can change the proof rule',
          );
        }
        if (before.status == TaskStatus.review) {
          throw const ApiException(
            409,
            'The proof rule cannot change while the task is in review',
          );
        }
      }
    }
    return _put(task);
  }

  @override
  Future<TaskDetail> detail(Task task) async {
    final t = (task.personal ? _personal : _tasks)[task.id] ?? task;
    final tab = _tabOf(t);
    return TaskDetail(
      tab: tab,
      subtasks: [
        for (final x in (t.personal ? _personal : _tasks).values)
          if (x.parentId == t.id) x,
      ],
      comments: [...?_comments[t.id]],
      assignee: t.assigneeId == null ? null : _user(t.assigneeId!),
      proof: _proofs[t.id]?.firstOrNull,
      proofs: [...?_proofs[t.id]],
      extension: _extensions[t.id],
      canDecideExtension:
          _extensions[t.id]?.rejected == false && isReviewer(t, tab, _meId),
      reviewers: t.personal ? const [] : _reviewersOf(t),
      canReview: canDecideReview(t, tab, _meId, readOnly: isReadOnly(tab)),
      canArchive: t.creatorId == _meId,
      canRequestExtension:
          !t.personal && t.assigneeId == _meId && !isReviewer(t, tab, _meId),
      readOnly: isReadOnly(tab),
      recurring: _schedules[t.recurringTaskId],
    );
  }

  /// The server's checks; the assignee picked, else the parent's.
  @override
  Future<Task> createSubtask(
    Task parent,
    String name, {
    int? assigneeId,
  }) async {
    final p = (parent.personal ? _personal : _tasks)[parent.id]!;
    _assertParentEditor(p);
    if (p.parentId != null) {
      throw const ApiException(422, 'A sub-task cannot have sub-tasks');
    }
    return _put(
      Task(
        id: ++_nextId,
        name: name,
        status: p.personal ? TaskStatus.todo : TaskStatus.waiting,
        parentId: p.id,
        creatorId: _meId,
        personal: p.personal,
        assigneeId: p.personal ? null : assigneeId ?? p.assigneeId,
      ),
    );
  }

  @override
  Future<Task> updateSubtask(
    Task parent,
    Task sub,
    String name, {
    int? assigneeId,
  }) async {
    _assertParentEditor((parent.personal ? _personal : _tasks)[parent.id]!);
    final now = (sub.personal ? _personal : _tasks)[sub.id]!;
    return _put(
      now.copyWith(name: name, assigneeId: () => assigneeId ?? now.assigneeId),
    );
  }

  /// Archived, as the server does (0019): it leaves the detail.
  @override
  Future<void> deleteSubtask(Task parent, Task sub) async {
    _assertParentEditor((parent.personal ? _personal : _tasks)[parent.id]!);
    (sub.personal ? _personal : _tasks).remove(sub.id);
  }

  @override
  Future<Comment> addComment(
    Task task,
    String body, {
    List<FileUpload> files = const [],
  }) async {
    if (!task.personal) _assertTaskOpen(_tasks[task.id] ?? task);
    if (body.isEmpty && files.isEmpty) {
      throw const ApiException(400, 'A comment needs text or a file');
    }
    if (files.length > commentMaxFiles) {
      throw const ApiException(400, 'A comment takes 10 files at most');
    }
    final c = Comment(
      author: _user(_meId),
      body: body,
      createdAt: DateTime.now(),
      files: fakeCommentFiles(files, _user(_meId)),
    );
    (_sentFiles[task.id] ??= []).addAll(c.files);
    (_comments[task.id] ??= []).add(c);
    return c;
  }

  @override
  Future<Task> review(
    Task task, {
    required bool approve,
    String? reason,
  }) async {
    // The server's checks (0040): one of its reviewers, while in review.
    final t = _tasks[task.id] ?? task;
    if (!isReviewer(t, _tabOf(t), _meId)) {
      throw const ApiException(403, 'Only a reviewer can decide this task');
    }
    if (t.status != TaskStatus.review) {
      throw const ApiException(409, 'This task is not in review');
    }
    final next = await setStatus(
      t,
      approve ? TaskStatus.done : TaskStatus.inProgress,
    );
    // The decision lands on the newest submission (v2-A17).
    final sent = _proofs[t.id];
    if (sent != null && sent.isNotEmpty) {
      sent[0] = sent[0].decided(
        approve ? ProofReview.approved : ProofReview.rejected,
        _user(_meId),
        note: approve ? null : reason?.trim(),
      );
    }
    return next;
  }

  @override
  Future<void> requestExtension(
    Task task,
    DateTime newDue,
    String reason,
  ) async {
    // The server's checks (0018).
    final t = _tasks[task.id]!;
    _assertTaskOpen(t);
    if (t.assigneeId != _meId || isReviewer(t, _tabOf(t), _meId)) {
      throw const ApiException(
        403,
        'Only the assignee, when not a reviewer, can ask for more time',
      );
    }
    if (reason.trim().isEmpty) {
      throw const ApiException(400, 'reason must be a non-empty string');
    }
    if (!isOpen(t)) {
      throw const ApiException(422, 'Only an open task can get more time');
    }
    if (t.dueDate != null && !newDue.isAfter(t.dueDate!)) {
      throw const ApiException(
        422,
        'newDue must be later than the current due date',
      );
    }
    if (_extensions[t.id]?.rejected == false) {
      throw const ApiException(409, 'A request is already waiting');
    }
    _extensions[t.id] = ExtensionRequest(
      id: (_extensions[t.id]?.id ?? 100) + 1,
      by: _user(_meId),
      newDue: newDue,
      reason: reason.trim(),
    );
  }

  /// The server's checks (v2-A69).
  @override
  Future<Task> decideExtension(
    Task task,
    ExtensionRequest request, {
    required bool approve,
    String? reason,
  }) async {
    final t = _tasks[task.id]!;
    _assertTaskOpen(t);
    if (!isReviewer(t, _tabOf(t), _meId)) {
      throw const ApiException(403, 'Only a reviewer can decide this request');
    }
    if (!approve && (reason ?? '').trim().isEmpty) {
      throw const ApiException(400, 'reason is required to reject a request');
    }
    final now = _extensions[t.id];
    if (now == null || now.rejected || now.id != request.id) {
      throw const ApiException(
        409,
        'This deadline request has already been decided.',
      );
    }
    if (approve) {
      _extensions.remove(t.id);
      return _put(t.copyWith(dueDate: now.newDue));
    }
    _extensions[t.id] = ExtensionRequest(
      id: now.id,
      by: now.by,
      newDue: now.newDue,
      reason: now.reason,
      rejected: true,
      decidedBy: _user(_meId),
      decisionReason: reason!.trim(),
    );
    return t;
  }

  /// Only its creator archives a task (0030); its sub-tasks go with it.
  @override
  Future<void> archiveTask(Task task) async {
    final t = _tasks[task.id]!;
    _assertTaskOpen(t);
    if (t.creatorId != _meId) {
      throw const ApiException(403, 'Only the creator can archive this task');
    }
    _tasks.removeWhere((id, x) => id == t.id || x.parentId == t.id);
  }

  /// As the server: 404 for no such task, 403 outside the viewer's tabs.
  @override
  Future<Task> task(int id) async {
    final t = _tasks[id] ?? (throw const ApiException(404, 'Task not found'));
    if (!_allTabs().any((x) => _holds(x, t))) {
      throw const ApiException(403, 'Forbidden');
    }
    return t;
  }

  @override
  Future<List<User>> searchUsers(String q) async {
    final needle = q.toLowerCase();
    return [
      for (final u in _list('users'))
        if ('${u['name']} ${u['email']}'.toLowerCase().contains(needle))
          _user(u['id'] as int),
    ].take(20).toList();
  }

  /// How far the viewer has read each thread, by task id: the seeded
  /// `reads` (v2-A19), then what [markDiscussionRead] marks.
  late final _reads = <int, DateTime>{
    for (final r in _json['reads'] == null ? const [] : _list('reads'))
      if (r['user'] == _meId)
        r['task'] as int: _now.subtract(
          Duration(hours: r['hoursAgo'] as int? ?? 0),
        ),
  };

  /// As `GET /discussions` (v2-A19, A20): the viewer's threads, newest last
  /// comment first, cancelled projects kept and read-only, searched by name
  /// or code, at most 100.
  @override
  Future<DiscussionList> discussions({String query = ''}) async {
    final q = query.trim().toLowerCase();
    final tabs = _allTabs();
    final rows = <Discussion>[];
    for (final MapEntry(key: id, value: thread) in _comments.entries) {
      final t = _tasks[id];
      if (t == null || thread.isEmpty) continue;
      final tab = tabs.where((x) => _holds(x, t)).firstOrNull;
      if (tab == null) continue;
      if (q.isNotEmpty &&
          !t.name.toLowerCase().contains(q) &&
          !(t.code?.toLowerCase().contains(q) ?? false)) {
        continue;
      }
      final last = thread.last;
      final read = _reads[id];
      rows.add(
        Discussion(
          taskId: id,
          code: t.code,
          name: t.name,
          tabName: tab.name,
          lastAuthor: last.author,
          lastBody: last.body,
          lastFiles: last.files.length,
          lastAt: last.createdAt,
          unread: thread
              .where(
                (c) =>
                    c.author.id != _meId &&
                    (read == null || c.createdAt.isAfter(read)),
              )
              .length,
          readOnly: isReadOnly(tab),
        ),
      );
    }
    rows.sort((a, b) => b.lastAt.compareTo(a.lastAt));
    final shown = rows.take(100).toList();
    return DiscussionList(shown, shown.where((d) => d.unread > 0).length);
  }

  /// Everything in it up to now is read. The newest of now and the last
  /// comment, as a fixture's comment can sit ahead of the clock.
  @override
  Future<void> markDiscussionRead(Task task) async {
    final last = _comments[task.id]?.lastOrNull?.createdAt;
    final now = DateTime.now();
    _reads[task.id] = last != null && last.isAfter(now) ? last : now;
  }

  /// A notification as `GET /notifications` sends it (v2-A8): the server's
  /// sentence for its type, and what it points at.
  AppNotification _notification(Map<String, dynamic> n) {
    final actor = _user(n['actor'] as int);
    final taskId = n['task'] as int?;
    final projectId = n['project'] as int?;
    String name(String kind, int? id) =>
        _list(kind).firstWhere((r) => r['id'] == id)['name'] as String;
    final createdAt = _now.subtract(
      Duration(hours: n['hoursAgo'] as int? ?? 0),
    );
    return AppNotification(
      id: n['id'] as String,
      text: switch (n['type']) {
        'task_assigned' =>
          '${actor.name} assigned you ${name('tasks', taskId)}',
        'task_review_requested' =>
          '${actor.name} sent ${name('tasks', taskId)} for review',
        'task_reviewed' =>
          '${actor.name} ${n['approved'] == true ? 'approved' : 'rejected'} '
              '${name('tasks', taskId)}',
        'project_member_added' =>
          '${actor.name} added you to ${name('projects', projectId)}',
        final type => type as String,
      },
      createdAt: createdAt,
      actor: actor,
      readAt: n['read'] == true ? createdAt : null,
      taskId: taskId,
      projectId: projectId,
    );
  }

  @override
  Future<List<AppNotification>> notifications() async =>
      [..._notifications]..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  @override
  Future<void> markRead(String notificationId) async {
    final i = _notifications.indexWhere((n) => n.id == notificationId);
    if (i != -1) _notifications[i] = _notifications[i].markRead(DateTime.now());
  }

  @override
  Future<void> markAllRead() async {
    final now = DateTime.now();
    _notifications.setAll(0, _notifications.map((n) => n.markRead(now)));
  }

  // Recurring tasks (F8, v2-A24 and A25), as the server answers them.
  final _schedules = <int, RecurringTask>{};

  Map<String, dynamic>? _recurringRow(Object? id) =>
      id == null ? null : _list('recurring').firstWhere((s) => s['id'] == id);

  /// [day] at "HH:MM" [time]; [day] as it is without one.
  static DateTime? _at(DateTime? day, Object? time) {
    if (day == null || time == null) return day;
    final [h, m] = (time as String).split(':').map(int.parse).toList();
    return DateTime(day.year, day.month, day.day, h, m);
  }

  static const _units = {
    'daily': RepeatUnit.day,
    'weekly': RepeatUnit.week,
    'monthly': RepeatUnit.month,
    'yearly': RepeatUnit.year,
  };

  /// A `recurring` case as the server would hold it: its run count is its
  /// tasks, and an active one's next run is its latest task's due date.
  RecurringTask _scheduleOf(Map<String, dynamic> s) {
    final occurrences = [
      for (final t in _list('tasks'))
        if (t['recurring'] == s['id']) t['dueInDays'] as int,
    ]..sort();
    final status = switch (s['status']) {
      'Ended' => RecurringStatus.ended,
      'Paused' => RecurringStatus.paused,
      _ when occurrences.isEmpty => RecurringStatus.notStarted,
      _ => RecurringStatus.active,
    };
    final time = s['dueTime'] as String;
    return RecurringTask(
      id: s['id'] as int,
      divisionId: s['division'] as int,
      creatorId: s['creator'] as int,
      name: s['name'] as String,
      description: s['note'] as String?,
      priority: Priority.fromLevel(s['priority'] as int? ?? 2),
      proofRule: ProofKind.fromName(s['proofRule']),
      assigneeId: s['assignee'] as int?,
      assigneeName: s['assignee'] == null
          ? null
          : _user(s['assignee'] as int).name,
      rule: Repeat(
        every: s['every'] as int? ?? 1,
        unit: _units[s['frequency']]!,
        weekdays: [
          for (final d in s['weekdays'] as List? ?? const []) d as int,
        ],
        until: _day(s['endsOnInDays']),
        count: s['endsAfter'] as int?,
      ),
      dueTime: time,
      runCount: occurrences.length,
      nextRunAt: switch (status) {
        RecurringStatus.active => _at(_day(occurrences.last), time),
        RecurringStatus.notStarted => _at(_day(s['nextRunInDays']), time),
        _ => null,
      },
      status: status,
      pausedAt: s['pausedDaysAgo'] == null
          ? null
          : _day(-(s['pausedDaysAgo'] as int)),
    );
  }

  /// [division] as the viewer sees it: 403 outside it.
  TaskTab _divisionFor(int id) =>
      _allTabs()
          .where((t) => t.kind == TabKind.division && t.id == id)
          .firstOrNull ??
      (throw const ApiException(403, 'Not a member'));

  /// The schedule, for a member of its division; with [write], for a lead.
  RecurringTask _schedule(int id, {bool write = false}) {
    final s = _schedules[id];
    if (s == null) throw const ApiException(404, 'No such recurring task');
    final division = _divisionFor(s.divisionId);
    if (write && !canManageRepeats(division)) _leadsOnly();
    return s;
  }

  static Never _leadsOnly() => throw const ApiException(
    403,
    'Only a division admin or supervisor can change recurring tasks',
  );

  static int _rank(RecurringTask s) => switch (s.status) {
    RecurringStatus.paused => 1,
    RecurringStatus.ended => 2,
    _ => 0,
  };

  @override
  Future<RecurringList> recurringFor(TaskTab division) async {
    final tab = _divisionFor(division.id);
    final list =
        [
          for (final s in _schedules.values)
            if (s.divisionId == division.id) s,
        ]..sort((a, b) {
          final rank = _rank(a).compareTo(_rank(b));
          if (rank != 0) return rank;
          final x = a.nextRunAt, y = b.nextRunAt;
          if (x != null && y != null && x != y) return x.compareTo(y);
          return a.id.compareTo(b.id);
        });
    return (canManage: canManageRepeats(tab), schedules: list);
  }

  @override
  Future<RecurringDetail> recurringTask(int id) async {
    final s = _schedule(id);
    return (
      schedule: s,
      canManage: canManageRepeats(_divisionFor(s.divisionId)),
      occurrences: _occurrencesOf(id),
    );
  }

  /// Newest first.
  List<Task> _occurrencesOf(int id) =>
      [
        for (final t in _tasks.values)
          if (t.recurringTaskId == id) t,
      ]..sort((a, b) {
        final due = b.dueDate!.compareTo(a.dueDate!);
        return due != 0 ? due : b.id.compareTo(a.id);
      });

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
  }) async {
    if (!canManageRepeats(_divisionFor(division.id))) _leadsOnly();
    if (name.trim().isEmpty) {
      throw const ApiException(400, 'name must be a non-empty string');
    }
    if (assigneeId != null &&
        !_list(
          'divisionMembers',
        ).any((m) => m['division'] == division.id && m['user'] == assigneeId)) {
      throw const ApiException(422, 'The assignee is not a member of this tab');
    }
    final later = startsOn != null && startsOn.isAfter(_today);
    final slot = firstSlot(rule, dueTime, later ? startsOn : _now);
    if (pastEnd(rule, slot, 0)) {
      throw const ApiException(422, 'The rule ends before its first task');
    }
    final s = RecurringTask(
      id: ++_nextId,
      divisionId: division.id,
      creatorId: _meId,
      name: name.trim(),
      description: note,
      priority: priority,
      proofRule: proofRule,
      assigneeId: assigneeId,
      assigneeName: assigneeId == null ? null : _user(assigneeId).name,
      rule: rule,
      dueTime: dueTime,
      nextRunAt: slot,
      status: RecurringStatus.notStarted,
    );
    _schedules[s.id] = s;
    if (!later) _occur(s, slot);
    return _schedules[s.id]!;
  }

  /// Creates [s]'s task due at [slot], and moves the schedule on. The task's
  /// creator is the schedule's, so it reviews it with the leads (0040).
  void _occur(RecurringTask s, DateTime slot) {
    final id = ++_nextId;
    _tasks[id] = Task(
      id: id,
      name: s.name,
      description: s.description,
      status: TaskStatus.waiting,
      priority: s.priority,
      dueDate: slot,
      assigneeId: s.assigneeId,
      creatorId: s.creatorId,
      proofRule: s.proofRule,
      code: 'NEW-$id',
      recurringTaskId: s.id,
    );
    _place[id] = (division: s.divisionId, project: null);
    _schedules[s.id] = s.copyWith(
      status: RecurringStatus.active,
      runCount: s.runCount + 1,
      nextRunAt: () => slot,
    );
  }

  @override
  Future<RecurringTask> updateRecurring(RecurringTask schedule) async {
    final before = _schedule(schedule.id, write: true);
    if (before.status == RecurringStatus.ended) {
      throw const ApiException(409, 'This recurring task has ended');
    }
    var next = before.nextRunAt;
    // Before its first task, the first slot moves with the rule.
    if (before.status == RecurringStatus.notStarted && next != null) {
      final day = DateTime(next.year, next.month, next.day);
      next = firstSlot(
        schedule.rule,
        schedule.dueTime,
        day.isAfter(_now) ? day : _now,
      );
    }
    return _schedules[schedule.id] = RecurringTask(
      id: before.id,
      divisionId: before.divisionId,
      creatorId: before.creatorId,
      name: schedule.name,
      description: schedule.description,
      priority: schedule.priority,
      proofRule: schedule.proofRule,
      assigneeId: schedule.assigneeId,
      assigneeName: schedule.assigneeId == null
          ? null
          : _user(schedule.assigneeId!).name,
      rule: schedule.rule,
      dueTime: schedule.dueTime,
      runCount: before.runCount,
      nextRunAt: next,
      status: before.status,
      pausedAt: before.pausedAt,
    );
  }

  @override
  Future<RecurringTask> pauseRecurring(int id) async {
    final s = _schedule(id, write: true);
    if (s.status != RecurringStatus.active &&
        s.status != RecurringStatus.notStarted) {
      throw const ApiException(
        409,
        'Only an active recurring task can be paused',
      );
    }
    return _schedules[id] = s.copyWith(
      status: RecurringStatus.paused,
      nextRunAt: () => null,
      pausedAt: () => _now,
    );
  }

  @override
  Future<RecurringTask> startRecurring(int id) async {
    final s = _schedule(id, write: true);
    if (s.status != RecurringStatus.paused) {
      throw const ApiException(
        409,
        'Only a paused recurring task can be started',
      );
    }
    // Its latest task, still ahead, already is the upcoming one: no second
    // task for its slot (as the API, found in the F8 demo).
    final latest = _occurrencesOf(id).firstOrNull?.dueDate;
    if (latest != null && !latest.isBefore(_now)) {
      return _schedules[id] = s.copyWith(
        status: RecurringStatus.active,
        nextRunAt: () => latest,
        pausedAt: () => null,
      );
    }
    final slot = firstSlot(s.rule, s.dueTime, _now);
    if (pastEnd(s.rule, slot, s.runCount)) {
      return _schedules[id] = s.copyWith(
        status: RecurringStatus.ended,
        pausedAt: () => null,
      );
    }
    _occur(s.copyWith(pausedAt: () => null), slot);
    return _schedules[id]!;
  }

  @override
  Future<RecurringTask> stopRecurring(int id) async {
    final s = _schedule(id, write: true);
    if (s.status == RecurringStatus.ended) {
      throw const ApiException(409, 'This recurring task has already ended');
    }
    return _schedules[id] = s.copyWith(
      status: RecurringStatus.ended,
      nextRunAt: () => null,
      pausedAt: () => null,
    );
  }

  @override
  Future<void> deleteRecurring(int id) async {
    _schedule(id, write: true);
    for (final t in _occurrencesOf(id)) {
      if (t.status == TaskStatus.waiting) {
        _tasks.remove(t.id);
        _tasks.removeWhere((_, x) => x.parentId == t.id);
      } else {
        _tasks[t.id] = Task(
          id: t.id,
          name: t.name,
          status: t.status,
          priority: t.priority,
          dueDate: t.dueDate,
          description: t.description,
          assigneeId: t.assigneeId,
          creatorId: t.creatorId,
          proofRule: t.proofRule,
          code: t.code,
          parentId: t.parentId,
          completedAt: t.completedAt,
        );
      }
    }
    _schedules.remove(id);
  }

  /// The cron's step (v2-A25) at [now]: each active schedule whose next run
  /// has passed gets its next task, or ends once run out. One not started
  /// makes its first task when its start day begins. Returns how many.
  int runDue(DateTime now) {
    var made = 0;
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    for (final s in [..._schedules.values]) {
      final next = s.nextRunAt;
      if (next == null) continue;
      final first = s.status == RecurringStatus.notStarted;
      if (!(first
          ? next.isBefore(tomorrow)
          : s.status == RecurringStatus.active && !next.isAfter(now))) {
        continue;
      }
      final slot = first && !next.isBefore(now)
          ? next
          : nextSlot(s.rule, s.dueTime, next, now);
      if (pastEnd(s.rule, slot, s.runCount)) {
        _schedules[s.id] = s.copyWith(
          status: RecurringStatus.ended,
          nextRunAt: () => null,
        );
      } else {
        _occur(s, slot);
        made++;
      }
    }
    return made;
  }

  @override
  Future<({List<MediaFolder> projects, List<MediaFolder> divisions})>
  mediaFolders() async {
    // A project's tasks, or a division's outside any project, as the server
    // groups them (v2-A21); archived tasks are already out of _tasks.
    MediaFolder folder(TaskTab tab, {String? division}) {
      final files = [
        for (final MapEntry(key: id, value: t) in _tasks.entries)
          if (_inFolder(t, tab.kind, tab.id)) ..._filesOf(id),
      ];
      return MediaFolder(
        kind: tab.kind,
        id: tab.id,
        name: tab.name,
        division: division,
        files: files.length,
        lastUpdated: _newest(files),
      );
    }

    int byName(MediaFolder a, MediaFolder b) => a.name.compareTo(b.name) != 0
        ? a.name.compareTo(b.name)
        : a.id.compareTo(b.id);
    final tabs = _allTabs();
    return (
      projects: [
        for (final t in tabs.where((t) => t.kind == TabKind.project))
          folder(
            t,
            division:
                _list(
                      'divisions',
                    ).firstWhere((d) => d['id'] == t.divisionId)['name']
                    as String,
          ),
      ]..sort(byName),
      divisions: [
        for (final t in tabs.where((t) => t.kind == TabKind.division))
          folder(t),
      ]..sort(byName),
    );
  }

  /// One folder's tasks with files, newest file first.
  @override
  Future<List<TaskFolder>> taskFolders(MediaFolder folder) async {
    if (!_allTabs().any((t) => t.kind == folder.kind && t.id == folder.id)) {
      throw const ApiException(403, 'Forbidden');
    }
    final rows = [
      for (final MapEntry(key: id, value: t) in _tasks.entries)
        if (_inFolder(t, folder.kind, folder.id) && _filesOf(id).isNotEmpty)
          TaskFolder(
            taskId: id,
            code: t.code,
            name: t.name,
            files: _filesOf(id).length,
            lastUpdated: _newest(_filesOf(id)),
          ),
    ];
    return rows..sort(
      (a, b) => b.lastUpdated!.compareTo(a.lastUpdated!) != 0
          ? b.lastUpdated!.compareTo(a.lastUpdated!)
          : b.taskId.compareTo(a.taskId),
    );
  }

  /// As `GET /media/tasks/:id/files` (v2-A21): its attachments and proofs,
  /// newest first; a link proof keeps its link as its url.
  @override
  Future<List<MediaFile>> mediaFiles(int taskId) async {
    await task(taskId); // the server's 404 and 403
    return _filesOf(taskId);
  }

  /// Whether team task [t] is in the folder [kind] [id]: its project's, or
  /// its division's when it has no project.
  bool _inFolder(Task t, TabKind kind, int id) {
    final place = _place[t.id]!;
    return kind == TabKind.project
        ? place.project == id
        : place.project == null && place.division == id;
  }

  static DateTime? _newest(List<MediaFile> files) => files
      .map((f) => f.uploadedAt!)
      .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);

  static final _image = RegExp(
    r'\.(png|jpe?g|gif|webp|heic|heif|bmp|svg)$',
    caseSensitive: false,
  );

  MediaFile _attachment(Map<String, dynamic> a) => MediaFile(
    id: 'attachment-${a['id']}',
    name: a['name'] as String,
    type: (a['mime'] as String?)?.startsWith('image/') ?? false
        ? MediaType.image
        : MediaType.document,
    size: a['size'] as int?,
    mime: a['mime'] as String?,
    width: a['width'] as int?,
    height: a['height'] as int?,
    url: 'https://example.com/media/attachment-${a['id']}',
    uploadedAt: _now.subtract(Duration(hours: a['hoursAgo'] as int? ?? 0)),
    uploader: _user(a['user'] as int),
  );

  List<MediaFile> _filesOf(int taskId) {
    final files = <MediaFile>[
      for (final a
          in _json['attachments'] == null
              ? const <Map<String, dynamic>>[]
              : _list('attachments'))
        if (a['task'] == taskId) _attachment(a),
      ...?_sentFiles[taskId],
      for (final (i, p) in (_proofs[taskId] ?? const <Proof>[]).indexed)
        () {
          final link = RegExp(
            r'^https?://',
            caseSensitive: false,
          ).hasMatch(p.url);
          return MediaFile(
            id: 'proof-$taskId-$i',
            name: link
                ? Uri.parse(p.url).host
                : p.fileName ?? p.url.split('/').last,
            type: link
                ? MediaType.link
                : _image.hasMatch(p.url)
                ? MediaType.image
                : MediaType.document,
            size: p.size,
            url: link ? p.url : 'https://example.com/media/proof-$taskId-$i',
            uploadedAt: p.createdAt,
            uploader: p.author,
          );
        }(),
    ];
    return files..sort((a, b) => b.uploadedAt!.compareTo(a.uploadedAt!));
  }

  // Projects F3 rebuilds these on the fixture.
  @override
  Future<TaskTab> createProject(
    int divisionId,
    String name, {
    String? description,
    DateTime? dueDate,
    List<NewMember> members = const [],
  }) async {
    final lead = _list('divisionMembers').any(
      (m) =>
          m['user'] == _meId &&
          m['division'] == divisionId &&
          (m['role'] == 'admin' || m['role'] == 'supervisor'),
    );
    if (!lead) {
      throw const ApiException(
        403,
        'Only a division admin or supervisor can create a project',
      );
    }
    if (name.trim().isEmpty) {
      throw const ApiException(400, 'name must be a non-empty string');
    }
    final seen = <int>{};
    for (final m in members) {
      if (m.role == 'owner') {
        throw const ApiException(
          422,
          'A project has one owner: make someone owner by handing it over',
        );
      }
      if (m.userId == _meId || !seen.add(m.userId)) {
        throw const ApiException(
          400,
          'a member is the creator or listed twice',
        );
      }
      if (!_list('users').any((u) => u['id'] == m.userId)) {
        throw const ApiException(404, 'No such user');
      }
    }
    final id = _list('projects').length + 1;
    final p = <String, dynamic>{
      'id': id,
      'name': name.trim(),
      'description': description,
      'division': divisionId,
      'creator': _meId,
      'status': 'planning',
      'dueInDays': dueDate?.difference(_today).inDays,
    };
    _list('projects').add(p);
    _list('projectMembers').addAll([
      {'user': _meId, 'project': id, 'role': 'owner'},
      for (final m in members)
        {'user': m.userId, 'project': id, 'role': m.role},
    ]);
    return _projectTab(p, 'owner');
  }

  Map<String, dynamic> _project(int id) =>
      _list('projects').firstWhere((p) => p['id'] == id);

  String? _roleIn(int project) =>
      _list('projectMembers')
              .where((m) => m['project'] == project && m['user'] == _meId)
              .firstOrNull?['role']
          as String?;

  void _assertOpen(int project) {
    if (_project(project)['status'] == 'cancelled') {
      throw const ApiException(409, 'This project is cancelled');
    }
  }

  /// The server's Info (v2-A13): top-level live tasks by status.
  @override
  Future<ProjectInfo> projectInfo(TaskTab project) async {
    if (_roleIn(project.id) == null) {
      throw const ApiException(403, 'Not a member');
    }
    final p = _project(project.id);
    final members = _list(
      'projectMembers',
    ).where((m) => m['project'] == project.id).toList();
    User? person(String role) => members
        .where((m) => m['role'] == role)
        .map((m) => _user(m['user'] as int))
        .firstOrNull;
    final counts = {
      for (final s in [
        TaskStatus.waiting,
        TaskStatus.inProgress,
        TaskStatus.review,
        TaskStatus.done,
      ])
        s: 0,
    };
    for (final MapEntry(key: id, value: t) in _tasks.entries) {
      if (t.parentId == null && _place[id]!.project == project.id) {
        counts[t.status] = counts[t.status]! + 1;
      }
    }
    return ProjectInfo(
      id: project.id,
      name: p['name'] as String,
      status: _projectStatus(p['status']),
      description: p['description'] as String?,
      dueDate: _day(p['dueInDays']),
      divisionName:
          _list('divisions').firstWhere((d) => d['id'] == p['division'])['name']
              as String,
      owner: person('owner'),
      personInCharge: person('person-in-charge'),
      memberCount: members.length,
      counts: counts,
    );
  }

  /// The server's checks (v2-A13): the owner or a PIC, an open project.
  @override
  Future<ProjectInfo> updateProject(
    TaskTab project, {
    String? name,
    String? description,
    DateTime? dueDate,
    bool clearDueDate = false,
  }) async {
    final role = _roleIn(project.id);
    if (role != 'owner' && role != 'person-in-charge') {
      throw const ApiException(
        403,
        'Only the owner or a person-in-charge can edit the project',
      );
    }
    _assertOpen(project.id);
    if (name != null && name.trim().isEmpty) {
      throw const ApiException(400, 'name must be a non-empty string');
    }
    final p = _project(project.id);
    if (name != null) p['name'] = name.trim();
    if (description != null) {
      p['description'] = description.trim().isEmpty ? null : description.trim();
    }
    if (clearDueDate) {
      p['dueInDays'] = null;
    } else if (dueDate != null) {
      p['dueInDays'] = DateTime(
        dueDate.year,
        dueDate.month,
        dueDate.day,
      ).difference(_today).inDays;
    }
    return projectInfo(project);
  }

  /// The server's Duplicate (v2-A14, 0029).
  @override
  Future<TaskTab> duplicateProject(
    TaskTab project, {
    required String name,
    String? description,
    DateTime? dueDate,
    required CopyMode copy,
  }) async {
    final source = _project(project.id);
    final division = source['division'] as int;
    final lead = _list('divisionMembers').any(
      (m) =>
          m['user'] == _meId &&
          m['division'] == division &&
          (m['role'] == 'admin' || m['role'] == 'supervisor'),
    );
    if (_roleIn(project.id) == null || !lead) {
      throw const ApiException(
        403,
        'Only a division admin or supervisor can duplicate a project',
      );
    }
    final team = copy == CopyMode.tasks
        ? const <NewMember>[]
        : [
            for (final m in _list('projectMembers'))
              if (m['project'] == project.id && m['user'] != _meId)
                (
                  userId: m['user'] as int,
                  role: m['role'] == 'owner' ? 'member' : m['role'] as String,
                ),
          ];
    final tab = await createProject(
      division,
      name,
      description: description,
      dueDate: dueDate,
      members: team,
    );
    final kept = {_meId, for (final m in team) m.userId};
    final newIds = <int, int>{};
    final live = [
      for (final MapEntry(key: id, value: t) in _tasks.entries)
        // A sub-task of an archived task goes with it (0029).
        if (_place[id]!.project == project.id &&
            (t.parentId == null || _tasks.containsKey(t.parentId)))
          t,
    ]..sort((a, b) => (a.parentId ?? 0).compareTo(b.parentId ?? 0));
    for (final t in live) {
      final id = newIds[t.id] = ++_nextId;
      _place[id] = (division: division, project: tab.id);
      _tasks[id] = Task(
        id: id,
        name: t.name,
        status: TaskStatus.waiting,
        priority: t.priority,
        description: t.description,
        creatorId: _meId,
        proofRule: t.proofRule,
        parentId: t.parentId == null ? null : newIds[t.parentId],
        assigneeId: copy == CopyMode.assignees && kept.contains(t.assigneeId)
            ? t.assigneeId
            : null,
      );
    }
    return tab;
  }

  /// The server's Cancel (v2-A14): the owner only; it leaves `myTabs`.
  @override
  Future<void> cancelProject(TaskTab project) async {
    if (_roleIn(project.id) != 'owner') {
      throw const ApiException(403, 'Only the owner can do this');
    }
    _assertOpen(project.id);
    _project(project.id)['status'] = 'cancelled';
  }

  @override
  Future<Member> addMember(
    TaskTab project,
    int userId, {
    String role = 'member',
  }) async {
    final mine = _manager(project.id);
    if (role == 'owner') {
      throw mine == 'owner'
          ? const ApiException(
              422,
              'A project has one owner: make someone owner by handing it over',
            )
          : const ApiException(
              403,
              'Only an owner can make or remove an owner',
            );
    }
    if (!_list('users').any((u) => u['id'] == userId)) {
      throw const ApiException(404, 'No such user');
    }
    if (_memberRow(project.id, userId) != null) {
      throw const ApiException(409, 'Already a member');
    }
    _list(
      'projectMembers',
    ).add({'user': userId, 'project': project.id, 'role': role});
    return Member(_user(userId), role, division: _divisionOf(userId));
  }

  /// The server's rules (v2-A12, 0023): only the owner touches the owner
  /// role; making someone owner hands it over; the owner's row is locked.
  @override
  Future<Member> setMemberRole(TaskTab project, int userId, String role) async {
    final mine = _manager(project.id);
    final row = _memberRow(project.id, userId) ?? _notAMember();
    final current = row['role'] as String;
    if ((role == 'owner' || current == 'owner') && mine != 'owner') {
      throw const ApiException(
        403,
        'Only an owner can make or remove an owner',
      );
    }
    if (current == 'owner') {
      throw const ApiException(422, 'The owner hands the project over first');
    }
    if (role == 'owner') _memberRow(project.id, _meId)!['role'] = 'member';
    row['role'] = role;
    return Member(_user(userId), role, division: _divisionOf(userId));
  }

  /// A manager removes someone; anyone else may leave, but not the owner,
  /// who hands over first (0023).
  // ponytail: a removed member's open tasks keep their assignee here; the
  // server unassigns them (0010). Model it when a test needs it.
  @override
  Future<void> removeMember(TaskTab project, int userId) async {
    final self = userId == _meId;
    final mine = self ? _roleIn(project.id) : _manager(project.id);
    _assertOpen(project.id);
    final row = _memberRow(project.id, userId) ?? _notAMember();
    if (!self && row['role'] == 'owner' && mine != 'owner') {
      throw const ApiException(
        403,
        'Only an owner can make or remove an owner',
      );
    }
    if (row['role'] == 'owner') {
      throw const ApiException(422, 'The owner hands the project over first');
    }
    _list('projectMembers').remove(row);
  }

  Map<String, dynamic>? _memberRow(int project, int userId) => _list(
    'projectMembers',
  ).where((m) => m['project'] == project && m['user'] == userId).firstOrNull;

  Never _notAMember() =>
      throw const ApiException(404, 'Not a member of this project');

  /// The viewer's role if they run [project]'s team (owner or PIC), for a
  /// change to an open project; 403 or 409 otherwise.
  String _manager(int project) {
    final role = _roleIn(project);
    if (role != 'owner' && role != 'person-in-charge') {
      throw const ApiException(
        403,
        'Only an owner or person-in-charge can change the team',
      );
    }
    _assertOpen(project);
    return role!;
  }

  String? _divisionOf(int userId) {
    final m = _list(
      'divisionMembers',
    ).where((m) => m['user'] == userId).firstOrNull;
    return m == null
        ? null
        : _list('divisions').firstWhere((d) => d['id'] == m['division'])['name']
              as String;
  }
}
