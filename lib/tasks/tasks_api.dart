import 'http_tasks_api.dart' show ApiException;
import 'models.dart';
import 'task_rules.dart';

/// What the app needs from the server. The only seam in the app:
/// [HttpTasksApi] talks to Tasko-API; the fake below runs the tests.
/// Someone picked in the create-project sheet, with their role (v2-B16).
typedef NewMember = ({int userId, String role});

/// What the fakes store for an upload: a proof of the task's kind, with the
/// file's name and size, at a made-up link.
Proof fakeUploadedProof(Task task, FileUpload file, User author) => Proof(
  url: 'https://files.example/${Uri.encodeComponent(file.name)}',
  author: author,
  createdAt: DateTime.now(),
  kind: task.proofRule ?? ProofKind.file,
  fileName: file.name,
  size: file.bytes.length,
);

/// What the fakes store for a comment's files, as the server answers them: an
/// image loses its extension, as it is kept as a JPEG.
List<MediaFile> fakeCommentFiles(List<FileUpload> files, User author) => [
  for (final (i, f) in files.indexed)
    () {
      final image = RegExp(
        r'\.(png|jpe?g|gif|webp)$',
        caseSensitive: false,
      ).firstMatch(f.name);
      return MediaFile(
        id: 'attachment-new-${DateTime.now().microsecondsSinceEpoch}-$i',
        name: image == null ? f.name : f.name.substring(0, image.start),
        type: image == null ? MediaType.document : MediaType.image,
        size: f.bytes.length,
        mime: image == null ? null : 'image/jpeg',
        url: 'https://files.example/${Uri.encodeComponent(f.name)}',
        uploadedAt: DateTime.now(),
        uploader: author,
      );
    }(),
];

abstract interface class TasksApi {
  Future<User> me();

  /// `POST /me/password` (v2-A4): clears must-change-password, keeps this
  /// login and ends every other. A wrong [current] throws, without logging out.
  Future<void> changePassword(String current, String newPassword);

  /// `PATCH /me`: a new name; answers the user. An empty one throws 400.
  Future<User> rename(String name);

  /// `POST /me/email` (v2-A64): has a code emailed to the new address. 409
  /// when it is taken, 429 when it is too soon for another code.
  Future<void> sendEmailCode(String email);

  /// `POST /me/email/confirm`: the right code makes the new address the
  /// user's, and every login stays. 422: wrong; 410: ask for a new one.
  Future<User> confirmEmail(String code);

  /// `PUT /me/avatar` (v2-A10): a JPG or PNG up to 5 MB replaces the
  /// viewer's photo; answers the user with its new link.
  Future<User> uploadAvatar(List<int> bytes);

  /// `private`, then the user's divisions, then their projects.
  Future<List<TaskTab>> myTabs();

  /// Top-level tasks only. A division tab holds only tasks with no project
  /// (arcbyte decision 0002).
  Future<List<Task>> tasksFor(TaskTab tab);

  /// The server sets completed_date / review_date alongside. Moving to
  /// review needs [proofUrl] (arcbyte decision 0007).
  Future<Task> setStatus(Task task, TaskStatus status, {String? proofUrl});

  /// `POST /tasks/:id/proof` (v2-A18): an Image or File task's proof,
  /// uploaded. Moves it to review as [setStatus] does with a link.
  Future<Task> uploadProof(Task task, FileUpload file);

  /// Who a task in [tab] can be assigned to, the current user first.
  Future<List<Member>> membersOf(TaskTab tab);

  /// Creates a task in [tab]: a personal task in `private`, otherwise a team
  /// task. The server fills in `code`, `division_id` and `creator_id`.
  Future<Task> createTask(
    TaskTab tab, {
    required String name,
    String? description,
    required Priority priority,
    DateTime? dueDate,
    int? assigneeId,
    ProofKind? proofRule,
  });

  /// Saves [task]'s editable fields: name, description, priority, due date,
  /// assignee and proof rule. Only a reviewer changes the due date, the
  /// assignee or the proof rule, and the rule not while in review (0018, 0040).
  Future<Task> updateTask(Task task);

  Future<TaskDetail> detail(Task task);

  /// [assigneeId] null: the parent's assignee, if still in the tab.
  Future<Task> createSubtask(Task parent, String name, {int? assigneeId});

  /// The parent's editors rename, reassign or delete a sub-task (0028).
  /// [assigneeId] null keeps its assignee.
  Future<Task> updateSubtask(
    Task parent,
    Task sub,
    String name, {
    int? assigneeId,
  });
  Future<void> deleteSubtask(Task parent, Task sub);

  /// Text, up to ten [files], or both (v2-A38).
  Future<Comment> addComment(
    Task task,
    String body, {
    List<FileUpload> files = const [],
  });

  /// A `task_reviews` row: approve → done, reject → in progress.
  Future<Task> review(Task task, {required bool approve, String? reason});

  /// A `task_deadline_requests` row.
  Future<void> requestExtension(Task task, DateTime newDue, String reason);

  /// A reviewer decides [request] (v2-A69): approving moves the due date.
  Future<Task> decideExtension(
    Task task,
    ExtensionRequest request, {
    required bool approve,
    String? reason,
  });

  /// The creator archives the task; it leaves every tab (arcbyte decision 0019).
  Future<void> archiveTask(Task task);

  /// The Discussion list: tasks with comments, newest first; [query] is a
  /// task name or code.
  Future<DiscussionList> discussions({String query = ''});

  /// Opening a conversation reads it.
  Future<void> markDiscussionRead(Task task);

  /// The viewer's notifications, newest first.
  Future<List<AppNotification>> notifications();

  Future<void> markRead(String notificationId);

  Future<void> markAllRead();

  /// A project in division [divisionId]; the viewer becomes its owner. The
  /// returned tab carries `role: 'owner'` (arcbyte decision 0010). [members]
  /// are added in the same call (v2-A12); none may be the owner (0023).
  Future<TaskTab> createProject(
    int divisionId,
    String name, {
    String? description,
    DateTime? dueDate,
    List<NewMember> members = const [],
  });

  /// Info for [project] (v2-A13): any member may read it.
  Future<ProjectInfo> projectInfo(TaskTab project);

  /// Edit project (v2-A13): the owner and a PIC change the name, the
  /// description and the due date (a day). Null [dueDate] keeps it unless
  /// [clearDueDate]. A cancelled project throws 409.
  Future<ProjectInfo> updateProject(
    TaskTab project, {
    String? name,
    String? description,
    DateTime? dueDate,
    bool clearDueDate = false,
  });

  /// Duplicate (v2-A14, 0029): a division lead copies [project]; the copy's
  /// tab, owned by the viewer.
  Future<TaskTab> duplicateProject(
    TaskTab project, {
    required String name,
    String? description,
    DateTime? dueDate,
    required CopyMode copy,
  });

  /// Cancel (v2-A14, 0029): the owner only. It leaves `myTabs`.
  Future<void> cancelProject(TaskTab project);

  /// Up to 20 active users whose name or email contains [q], for the member
  /// picker.
  Future<List<User>> searchUsers(String q);

  /// Adds [userId] to [project] directly: there is no invitation step.
  Future<Member> addMember(
    TaskTab project,
    int userId, {
    String role = 'member',
  });

  Future<Member> setMemberRole(TaskTab project, int userId, String role);

  /// Removes [userId]; the viewer's own id leaves the project. Their open
  /// tasks there lose their assignee.
  Future<void> removeMember(TaskTab project, int userId);

  /// The address of [tab]'s read-only link (v2-A71), or null while it is off.
  /// A project's owner and PIC, or a division's leads.
  Future<String?> shareLink(TaskTab tab);

  /// Turns it on and answers its address; one that is on stays as it is.
  Future<String> turnOnLink(TaskTab tab);

  /// Ends the address for good: the next link gets a new one.
  Future<void> turnOffLink(TaskTab tab);

  /// What the link with [code] shows anyone signed in. 404 once it is off.
  Future<SharedPlace> openLink(String code);

  /// One of its tasks, without its discussion and proofs.
  Future<SharedTask> sharedTask(String code, int id);

  /// [division]'s recurring tasks (v2-A24, 0024): active by next run, then
  /// paused, then ended. Every member reads them; `canManage` is whether the
  /// viewer, a lead, may change them (0012).
  Future<RecurringList> recurringFor(TaskTab division);

  /// One schedule and its tasks, newest first.
  Future<RecurringDetail> recurringTask(int id);

  /// Leads only. Makes its first task at once, unless [startsOn] is a later
  /// day: then it is not started until that day.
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
  });

  /// Saves [schedule]'s fields and rule. Tasks already created keep their
  /// dates and details; the change applies from the next one (0024).
  Future<RecurringTask> updateRecurring(RecurringTask schedule);

  /// No new tasks until started; its open ones stay (owner, 2026-12-07).
  Future<RecurringTask> pauseRecurring(int id);

  /// Picks up at the next slot ahead, at once, with no catch-up.
  Future<RecurringTask> startRecurring(int id);

  /// Ends it for good; its open tasks stay, and it stays listed (0013).
  Future<RecurringTask> stopRecurring(int id);

  /// Deletes it and its waiting tasks; started and finished ones are kept.
  Future<void> deleteRecurring(int id);

  /// One team task, for opening it by id. 404 once deleted, 403 outside the
  /// viewer's tabs.
  Future<Task> task(int id);

  /// Media (A5): every visible project and division folder, with 0 files too.
  Future<({List<MediaFolder> projects, List<MediaFolder> divisions})>
  mediaFolders();

  /// The task folders in one folder, newest file first.
  Future<List<TaskFolder>> taskFolders(MediaFolder folder);

  /// A task's attachments and proofs, newest first.
  Future<List<MediaFile>> mediaFiles(int taskId);
}

/// Read-only links for the in-memory fakes, on what they already answer. A
/// link's code is its tab's name and a number.
mixin FakeLinks implements TasksApi {
  final links = <String, TaskTab>{};
  var _made = 0;

  String? _url(TaskTab tab) => links.entries
      .where((e) => e.value == tab)
      .map((e) => 'https://tasko.dev/s/${e.key}')
      .firstOrNull;

  @override
  Future<String?> shareLink(TaskTab tab) async => _url(tab);

  @override
  Future<String> turnOnLink(TaskTab tab) async {
    if (_url(tab) == null) links['${tab.name}-${++_made}'] = tab;
    return _url(tab)!;
  }

  @override
  Future<void> turnOffLink(TaskTab tab) async =>
      links.removeWhere((_, t) => t == tab);

  @override
  Future<SharedPlace> openLink(String code) async {
    final tab = links[code] ?? (throw const ApiException(404, _off));
    return (
      tab: tab,
      sharedBy: await me(),
      tasks: await tasksFor(tab),
      people: [for (final m in await membersOf(tab)) m.user],
    );
  }

  @override
  Future<SharedTask> sharedTask(String code, int id) async {
    final place = await openLink(code);
    final task = place.tasks.firstWhere((t) => t.id == id);
    final d = await detail(task);
    return (
      task: task,
      detail: TaskDetail(
        tab: place.tab,
        subtasks: d.subtasks,
        assignee: d.assignee,
        reviewers: d.reviewers,
        readOnly: true,
        sharedBy: place.sharedBy.name,
      ),
      people: place.people,
    );
  }

  static const _off = 'This link is off';
}

/// In-memory [TasksApi] seeded with the mockups' sample data, dated relative
/// to [today] so "today" and "overdue" always look right.
///
/// The viewer is Mira: owner of tasko-web (so she reviews there), a plain
/// member of tasko-app (so she can ask for extensions there), and a
/// supervisor of tech (so she can create projects and set up repeats). Membership rules match
/// Tasko-API's, refused with the same [ApiException] statuses.
class FakeTasksApi with FakeLinks implements TasksApi {
  FakeTasksApi({required DateTime today})
    : _today = DateTime(today.year, today.month, today.day) {
    _seed();
  }

  final DateTime _today;
  final _tasks = <TaskTab, List<Task>>{};
  final _comments = <int, List<Comment>>{};
  final _creatorOf = <int, int>{};
  final _notifications = <AppNotification>[];

  /// Newest first.
  final _proofs = <int, List<Proof>>{};

  final _tabs = [TaskTab.private, tech, taskoApp, taskoWeb];
  final _members = <TaskTab, List<Member>>{};

  /// What was sent, for tests to check.
  final reviews = <(int taskId, bool approve, String? reason)>[];
  final extensionRequests = <(int taskId, DateTime newDue, String reason)>[];
  final archived = <int>[];
  final _discussionRead = <int, DateTime>{};

  static const tech = TaskTab(TabKind.division, 1, 'tech');
  static const taskoApp = TaskTab(TabKind.project, 1, 'tasko-app');
  static const taskoWeb = TaskTab(TabKind.project, 2, 'tasko-web');

  static const _me = User(id: 1, name: 'Mira', email: 'mira@arcbyte.dev');
  static const _ana = User(id: 2, name: 'Ana');
  static const _budi = User(id: 3, name: 'Budi');

  /// Everyone who can log in. Gita is in no project, to be added in tests.
  static const users = [
    _me,
    _ana,
    _budi,
    User(id: 4, name: 'Citra', email: 'citra@arcbyte.dev'),
    User(id: 5, name: 'Dimas', email: 'dimas@arcbyte.dev'),
    User(id: 6, name: 'Eka', email: 'eka@arcbyte.dev'),
    User(id: 7, name: 'Fajar', email: 'fajar@arcbyte.dev'),
    User(id: 8, name: 'Gita', email: 'gita@arcbyte.dev'),
  ];

  @override
  Future<User> me() async => _me;

  @override
  Future<User> rename(String name) async =>
      User(id: _me.id, name: name, email: _me.email);

  @override
  Future<void> sendEmailCode(String email) async {}

  @override
  Future<User> confirmEmail(String code) async => _me;

  @override
  Future<User> uploadAvatar(List<int> bytes) async => User(
    id: _me.id,
    name: _me.name,
    email: _me.email,
    avatar: 'https://files.example/avatars/${_me.id}.png',
  );

  @override
  Future<void> changePassword(String current, String newPassword) async {}

  @override
  Future<List<TaskTab>> myTabs() async => [for (final t in _tabs) _mine(t)];

  @override
  Future<List<Task>> tasksFor(TaskTab tab) async => [
    for (final t in _tasks[tab] ?? <Task>[])
      if (t.parentId == null) t,
  ];

  @override
  Future<Task> setStatus(
    Task task,
    TaskStatus status, {
    String? proofUrl,
  }) async {
    if (proofUrl != null) {
      (_proofs[task.id] ??= []).insert(
        0,
        Proof(url: proofUrl, author: _me, createdAt: DateTime.now()),
      );
    }
    final done = _replace(
      task.copyWith(
        status: status,
        completedAt: () => status == TaskStatus.done ? DateTime.now() : null,
      ),
    );
    return _find(done.id, personal: done.personal);
  }

  @override
  Future<Task> uploadProof(Task task, FileUpload file) async {
    final moved = await setStatus(task, TaskStatus.review);
    (_proofs[task.id] ??= []).insert(0, fakeUploadedProof(task, file, _me));
    return moved;
  }

  @override
  Future<List<Member>> membersOf(TaskTab tab) async {
    if (tab.kind != TabKind.private && _memberIn(tab, _me.id) == null) {
      _refuse(403, 'Not a member');
    }
    return [...?_members[tab]];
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
  }) async {
    final personal = tab.kind == TabKind.private;
    final id = _nextId();
    return _add(
      tab,
      Task(
        id: id,
        name: name,
        description: description,
        priority: priority,
        dueDate: dueDate,
        assigneeId: personal ? null : assigneeId,
        status: personal ? TaskStatus.todo : TaskStatus.waiting,
        personal: personal,
      ),
      creator: _me,
    );
  }

  @override
  Future<Task> updateTask(Task task) async {
    return _replace(task);
  }

  @override
  Future<TaskDetail> detail(Task task) async {
    final tab = _tabOf(task);
    final assignee = (await membersOf(
      tab,
    )).map((m) => m.user).where((u) => u.id == task.assigneeId).firstOrNull;
    final team = !task.personal;
    return TaskDetail(
      tab: tab,
      subtasks: [
        for (final t in _tasks[tab]!)
          if (t.parentId == task.id) t,
      ],
      comments: [...?_comments[task.id]],
      assignee: assignee,
      proof: team ? _proofs[task.id]?.first : null,
      proofs: team ? [...?_proofs[task.id]] : const [],
      extension: switch (team
          ? extensionRequests.where((r) => r.$1 == task.id).lastOrNull
          : null) {
        null => null,
        final r => ExtensionRequest(id: 1, by: _me, newDue: r.$2, reason: r.$3),
      },
      canReview: team && tab == taskoWeb,
      canArchive: team && _creatorOf[task.id] == _me.id,
      canRequestExtension: team && tab != taskoWeb && task.assigneeId == _me.id,
      canViewLog: team && _opensLog(tab),
    );
  }

  @override
  Future<({List<MediaFolder> projects, List<MediaFolder> divisions})>
  mediaFolders() async => (
    projects: [
      MediaFolder(
        kind: TabKind.project,
        id: taskoWeb.id,
        name: 'Tasko Web',
        division: 'tech',
        files: 4,
        lastUpdated: _today.subtract(const Duration(days: 1)),
      ),
      MediaFolder(
        kind: TabKind.project,
        id: taskoApp.id,
        name: 'Tasko App',
        division: 'tech',
        files: 0,
      ),
    ],
    divisions: [
      MediaFolder(kind: TabKind.division, id: tech.id, name: 'tech', files: 0),
    ],
  );

  /// The task whose folder holds the fixture files.
  Task get _mediaTask =>
      _tasks[taskoWeb]!.firstWhere((t) => t.name == 'Fix login redirect');

  @override
  Future<List<TaskFolder>> taskFolders(MediaFolder folder) async => [
    if (folder.files > 0) ...[
      TaskFolder(
        taskId: _mediaTask.id,
        code: _mediaTask.code,
        name: _mediaTask.name,
        files: 4,
        lastUpdated: _today.subtract(const Duration(days: 1)),
      ),
      TaskFolder(taskId: 902, code: 'TW-0027', name: 'Product tour', files: 0),
    ],
  ];

  @override
  Future<List<MediaFile>> mediaFiles(int taskId) async => [
    if (taskId == _mediaTask.id) ...[
      MediaFile(
        id: 'attachment-1',
        name: 'notif-types-mobile.png',
        type: MediaType.image,
        size: 145408,
        mime: 'image/png',
        width: 1080,
        height: 720,
        url: 'https://example.invalid/notif-types-mobile.png',
        uploadedAt: _today.subtract(const Duration(days: 1)),
        uploader: _ana,
      ),
      MediaFile(
        id: 'attachment-2',
        name: 'Spec notification types.pdf',
        type: MediaType.document,
        size: 215040,
        mime: 'application/pdf',
        url: 'https://example.invalid/spec.pdf',
        uploadedAt: _today.subtract(const Duration(days: 3)),
        uploader: _me,
      ),
      MediaFile(
        id: 'attachment-3',
        name: 'notif-types-web.png',
        type: MediaType.image,
        size: 8499,
        mime: 'image/png',
        url: 'https://example.invalid/notif-types-web.png',
        uploadedAt: _today.subtract(const Duration(days: 4)),
        uploader: _budi,
      ),
      MediaFile(
        id: 'proof-1',
        name: 'figma.com',
        type: MediaType.link,
        url: 'https://figma.com/file/notif',
        uploadedAt: _today.subtract(const Duration(days: 5)),
        uploader: _budi,
      ),
    ],
  ];

  @override
  Future<Task> task(int id) async {
    final t = _tasks.values
        .expand((l) => l)
        .where((t) => t.id == id && !t.personal)
        .firstOrNull;
    if (t == null) _refuse(404, 'No such task');
    if (_memberIn(_tabOf(t), _me.id) == null) _refuse(403, 'Not a member');
    return t;
  }

  bool _opensLog(TaskTab tab) => tab.kind == TabKind.project
      ? canViewProjectLog(_mine(tab))
      : canViewDivisionLog(_mine(tab));

  @override
  Future<Task> createSubtask(
    Task parent,
    String name, {
    int? assigneeId,
  }) async => _add(
    _tabOf(parent),
    Task(
      id: _nextId(),
      name: name,
      parentId: parent.id,
      personal: parent.personal,
      status: parent.personal ? TaskStatus.todo : TaskStatus.waiting,
      assigneeId: assigneeId ?? parent.assigneeId,
    ),
    creator: _me,
  );

  @override
  Future<Task> updateSubtask(
    Task parent,
    Task sub,
    String name, {
    int? assigneeId,
  }) async => _replace(
    sub.copyWith(name: name, assigneeId: () => assigneeId ?? sub.assigneeId),
  );

  @override
  Future<void> deleteSubtask(Task parent, Task sub) async =>
      _tasks[_tabOf(parent)]!.removeWhere((t) => t.id == sub.id);

  @override
  Future<Comment> addComment(
    Task task,
    String body, {
    List<FileUpload> files = const [],
  }) async {
    final c = Comment(
      author: _me,
      body: body,
      createdAt: DateTime.now(),
      files: fakeCommentFiles(files, _me),
    );
    (_comments[task.id] ??= []).add(c);
    return c;
  }

  @override
  Future<Task> review(
    Task task, {
    required bool approve,
    String? reason,
  }) async {
    reviews.add((task.id, approve, reason));
    return setStatus(task, approve ? TaskStatus.done : TaskStatus.inProgress);
  }

  @override
  Future<void> requestExtension(
    Task task,
    DateTime newDue,
    String reason,
  ) async => extensionRequests.add((task.id, newDue, reason));

  @override
  Future<Task> decideExtension(
    Task task,
    ExtensionRequest request, {
    required bool approve,
    String? reason,
  }) async {
    extensionRequests.removeWhere((r) => r.$1 == task.id);
    return approve ? _replace(task.copyWith(dueDate: request.newDue)) : task;
  }

  @override
  Future<DiscussionList> discussions({String query = ''}) async {
    final q = query.trim().toLowerCase();
    final all = <Task>[for (final list in _tasks.values) ...list];
    final rows = <Discussion>[];
    for (final task in all) {
      final thread = _comments[task.id];
      if (thread == null || thread.isEmpty || task.personal) continue;
      if (_memberIn(_tabOf(task), _me.id) == null) continue;
      if (q.isNotEmpty &&
          !task.name.toLowerCase().contains(q) &&
          !(task.code ?? '').toLowerCase().contains(q)) {
        continue;
      }
      final read = _discussionRead[task.id];
      final last = thread.last;
      rows.add(
        Discussion(
          taskId: task.id,
          code: task.code,
          name: task.name,
          tabName: _tabOf(task).name,
          lastAuthor: last.author,
          lastBody: last.body,
          lastFiles: last.files.length,
          lastAt: last.createdAt,
          unread: thread
              .where(
                (c) =>
                    c.author.id != _me.id &&
                    (read == null || c.createdAt.isAfter(read)),
              )
              .length,
        ),
      );
    }
    rows.sort((a, b) => b.lastAt.compareTo(a.lastAt));
    return DiscussionList(rows, rows.where((d) => d.unread > 0).length);
  }

  @override
  Future<void> markDiscussionRead(Task task) async =>
      _discussionRead[task.id] = DateTime.now();

  @override
  Future<void> archiveTask(Task task) async {
    archived.add(task.id);
    for (final list in _tasks.values) {
      list.removeWhere((t) => t.id == task.id || t.parentId == task.id);
    }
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

  @override
  Future<TaskTab> createProject(
    int divisionId,
    String name, {
    String? description,
    DateTime? dueDate,
    List<NewMember> members = const [],
  }) async {
    final division = _tabs.firstWhere(
      (t) => t.kind == TabKind.division && t.id == divisionId,
      orElse: () => _refuse(403, 'Not a member'),
    );
    if (!canCreateProject(_mine(division))) {
      _refuse(403, 'Only a division admin or supervisor can create a project');
    }
    final id = _tabs.where((t) => t.kind == TabKind.project).length + 1;
    final tab = TaskTab(TabKind.project, id, name.trim());
    _tabs.add(tab);
    _tasks[tab] = [];
    _members[tab] = [
      const Member(_me, 'owner'),
      for (final m in members)
        Member(users.firstWhere((u) => u.id == m.userId), m.role),
    ];
    return _mine(tab);
  }

  @override
  Future<ProjectInfo> projectInfo(TaskTab project) async => ProjectInfo(
    id: project.id,
    name: project.name,
    status: ProjectStatus.inProgress,
    divisionName: tech.name,
    owner: _me,
    memberCount: _members[project]?.length ?? 1,
    counts: const {},
  );

  @override
  Future<ProjectInfo> updateProject(
    TaskTab project, {
    String? name,
    String? description,
    DateTime? dueDate,
    bool clearDueDate = false,
  }) async {
    final i = _tabs.indexOf(project);
    if (name == null || i < 0) return projectInfo(project);
    _tabs[i] = TaskTab(project.kind, project.id, name);
    return projectInfo(_tabs[i]);
  }

  @override
  Future<TaskTab> duplicateProject(
    TaskTab project, {
    required String name,
    String? description,
    DateTime? dueDate,
    required CopyMode copy,
  }) =>
      createProject(tech.id, name, description: description, dueDate: dueDate);

  @override
  Future<void> cancelProject(TaskTab project) async => _tabs.remove(project);

  @override
  Future<List<User>> searchUsers(String q) async {
    final needle = q.trim().toLowerCase();
    return [
      for (final u in users)
        if (u.name.toLowerCase().contains(needle) ||
            (u.email ?? '').toLowerCase().contains(needle))
          u,
    ]..sort((a, b) => a.name.compareTo(b.name));
  }

  @override
  Future<Member> addMember(
    TaskTab project,
    int userId, {
    String role = 'member',
  }) async {
    final mine = _mine(project);
    if (!canManageMembers(mine)) {
      _refuse(403, 'Only an owner or person-in-charge can add members');
    }
    if (role == 'owner' && mine.role != 'owner') _ownersOnly();
    final user = users.where((u) => u.id == userId).firstOrNull;
    if (user == null) _refuse(404, 'No such user');
    if (_memberIn(project, userId) != null) _refuse(409, 'Already a member');
    final m = Member(user, role);
    _members[project]!.add(m);
    return m;
  }

  @override
  Future<Member> setMemberRole(TaskTab project, int userId, String role) async {
    final mine = _mine(project);
    if (!canManageMembers(mine)) {
      _refuse(403, 'Only an owner or person-in-charge can change roles');
    }
    final current = _memberIn(project, userId) ?? _notMember();
    if ((role == 'owner' || current.role == 'owner') && mine.role != 'owner') {
      _ownersOnly();
    }
    if (current.role == 'owner' && role != 'owner') _keepAnOwner(project);
    final list = _members[project]!;
    return list[list.indexOf(current)] = Member(current.user, role);
  }

  @override
  Future<void> removeMember(TaskTab project, int userId) async {
    final mine = _mine(project);
    final self = userId == _me.id;
    if (!self && !canManageMembers(mine)) {
      _refuse(403, 'Only an owner or person-in-charge can remove members');
    }
    final current = _memberIn(project, userId) ?? _notMember();
    if (!self && current.role == 'owner' && mine.role != 'owner') _ownersOnly();
    if (current.role == 'owner') _keepAnOwner(project);
    _members[project]!.remove(current);
    // Open but not in review: review keeps its assignee (arcbyte decision 0010).
    final tasks = _tasks[project]!;
    for (final (i, t) in tasks.indexed) {
      if (t.assigneeId == userId &&
          t.status != TaskStatus.review &&
          isOpen(t)) {
        tasks[i] = t.copyWith(assigneeId: () => null);
      }
    }
    if (self) _tabs.remove(project);
  }

  // Schedules (F8) live on [FixtureTasksApi]; this older fake has none.
  Never _noSchedules() =>
      _refuse(501, 'Recurring tasks are on FixtureTasksApi');

  @override
  Future<RecurringList> recurringFor(TaskTab division) async => _noSchedules();

  @override
  Future<RecurringDetail> recurringTask(int id) async => _noSchedules();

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
  }) async => _noSchedules();

  @override
  Future<RecurringTask> updateRecurring(RecurringTask schedule) async =>
      _noSchedules();

  @override
  Future<RecurringTask> pauseRecurring(int id) async => _noSchedules();

  @override
  Future<RecurringTask> startRecurring(int id) async => _noSchedules();

  @override
  Future<RecurringTask> stopRecurring(int id) async => _noSchedules();

  @override
  Future<void> deleteRecurring(int id) async => _noSchedules();

  Task _find(int id, {bool personal = false}) => _tasks.values
      .expand((l) => l)
      .firstWhere((t) => t.id == id && t.personal == personal);

  /// [tab] with the viewer's role in it.
  // The fake's one division is tech, so every project sits in it.
  TaskTab _mine(TaskTab tab) => TaskTab(
    tab.kind,
    tab.id,
    tab.name,
    role: _memberIn(tab, _me.id)?.role,
    divisionId: tab.kind == TabKind.project ? tech.id : null,
  );

  Member? _memberIn(TaskTab tab, int userId) =>
      _members[tab]?.where((m) => m.user.id == userId).firstOrNull;

  void _keepAnOwner(TaskTab project) {
    if (_members[project]!.where((m) => m.role == 'owner').length < 2) {
      _refuse(422, 'A project needs an owner');
    }
  }

  static Never _refuse(int status, String message) =>
      throw ApiException(status, message);
  static Never _ownersOnly() =>
      _refuse(403, 'Only an owner can make or remove an owner');
  static Never _notMember() => _refuse(404, 'Not a member of this project');

  TaskTab _tabOf(Task task) => _tasks.entries
      .firstWhere(
        (e) =>
            e.value.any((t) => t.id == task.id && t.personal == task.personal),
      )
      .key;

  int _nextId() =>
      _tasks.values
          .expand((l) => l)
          .fold(0, (max, t) => t.id > max ? t.id : max) +
      1;

  Task _add(TaskTab tab, Task task, {required User creator}) {
    final made = task.copyWith(creatorId: creator.id);
    (_tasks[tab] ??= []).add(made);
    _creatorOf[task.id] = creator.id;
    return made;
  }

  Task _replace(Task updated) {
    for (final list in _tasks.values) {
      final i = list.indexWhere(
        (t) => t.id == updated.id && t.personal == updated.personal,
      );
      if (i != -1) list[i] = updated;
    }
    return updated;
  }

  void _seed() {
    DateTime day(int offset, [int hour = 0]) =>
        _today.add(Duration(days: offset, hours: hour));
    var webCode = 40, appCode = 10;
    Task t(
      TaskTab tab,
      String name,
      Priority priority,
      TaskStatus status,
      int? due, {
      ProofKind? proof,
      String? note,
      int hour = 0,
      int assignee = 1,
    }) => _add(
      tab,
      Task(
        id: _nextId(),
        name: name,
        priority: priority,
        status: status,
        dueDate: due == null ? null : day(due, hour),
        proofRule: proof,
        description: note,
        assigneeId: assignee,
        code: tab == taskoWeb
            ? 'TW-${(++webCode).toString().padLeft(4, '0')}'
            : 'TA-${(++appCode).toString().padLeft(4, '0')}',
        completedAt: status == TaskStatus.done ? day(due ?? 0) : null,
      ),
      creator: _ana,
    );
    Task p(String name, Priority priority, TaskStatus status, int? due) => _add(
      TaskTab.private,
      Task(
        id: _nextId(),
        name: name,
        priority: priority,
        status: status,
        dueDate: due == null ? null : day(due),
        personal: true,
        completedAt: status == TaskStatus.done ? day(due ?? 0) : null,
      ),
      creator: _me,
    );
    Task sub(Task parent, String name, {bool done = false}) => _add(
      _tabOf(parent),
      Task(
        id: _nextId(),
        name: name,
        parentId: parent.id,
        personal: parent.personal,
        assigneeId: parent.assigneeId,
        status: done
            ? TaskStatus.done
            : (parent.personal ? TaskStatus.todo : TaskStatus.waiting),
      ),
      creator: _me,
    );

    final (low, medium, high, urgent) = (
      Priority.low,
      Priority.medium,
      Priority.high,
      Priority.urgent,
    );
    final (waiting, inProgress, review, done, todo) = (
      TaskStatus.waiting,
      TaskStatus.inProgress,
      TaskStatus.review,
      TaskStatus.done,
      TaskStatus.todo,
    );

    _tasks[TaskTab.private] = [];
    _tasks[tech] = [];
    List<Member> members(String mira, String ana) => [
      Member(_me, mira),
      Member(_ana, ana),
      for (final u in users.sublist(2, 7)) Member(u, 'member'),
    ];
    _members[tech] = members('supervisor', 'admin');
    _members[taskoApp] = members('member', 'person-in-charge');
    _members[taskoWeb] = members('owner', 'person-in-charge');
    final domain = p('Buy domain', medium, todo, 3);
    p('Renew passport', high, todo, 2);
    p('Book dentist', medium, inProgress, 0);
    p('Pay internet bill', urgent, todo, -2);
    p('Read Flutter release notes', low, todo, null);
    p('Buy groceries', medium, done, -1);
    sub(domain, 'Compare registrars', done: true);
    sub(domain, 'Set up DNS');

    t(taskoApp, 'Set up CI', high, inProgress, 1);
    t(taskoApp, 'Port theme tokens', medium, waiting, 3);
    t(taskoApp, 'Draft API contract', medium, waiting, 3);
    t(taskoApp, 'Pick an icon set', low, done, -3);

    final login = t(
      taskoWeb,
      'Fix login redirect',
      urgent,
      inProgress,
      -4,
      hour: 17,
      proof: ProofKind.image,
      note:
          'After login, users land on /home instead of the page they came '
          'from. Keep the return URL and redirect back.',
    );
    t(taskoWeb, 'Write onboarding copy', medium, waiting, 0);
    t(
      taskoWeb,
      'Review PR #42',
      high,
      review,
      0,
      proof: ProofKind.image,
      assignee: 3,
    );
    t(taskoWeb, 'Deploy staging', high, waiting, 1);
    t(
      taskoWeb,
      'Upload release screenshots',
      medium,
      waiting,
      2,
      proof: ProofKind.image,
    );
    t(taskoWeb, 'Design empty state', low, waiting, 7);
    t(taskoWeb, 'Fix navbar on mobile', high, inProgress, 7);
    t(taskoWeb, 'QA checkout flow', medium, review, 7, proof: ProofKind.file);
    t(taskoWeb, 'Write release notes', medium, waiting, 7);
    t(taskoWeb, 'Add 404 page', low, waiting, 7);
    t(taskoWeb, 'Update favicon', low, inProgress, 13);
    t(taskoWeb, 'Clean up old branches', low, waiting, null);
    t(taskoWeb, 'Set up analytics', medium, done, -2);
    t(taskoWeb, 'Fix footer links', low, done, -5);
    t(taskoWeb, 'Compress hero images', low, done, -6);
    sub(login, 'Reproduce on Safari', done: true);
    sub(login, 'Store return URL');
    sub(login, 'Add redirect test');

    // Mid-morning of the fake's today, so the app's own today agrees.
    final now = _today.add(const Duration(hours: 10));
    var n = 0;
    void note(String text, Duration ago, {User? actor, bool read = false}) =>
        _notifications.add(
          AppNotification(
            id: 'n${++n}',
            text: text,
            actor: actor,
            createdAt: now.subtract(ago),
            readAt: read ? now : null,
          ),
        );
    note(
      'Ana assigned you Deploy staging',
      const Duration(minutes: 5),
      actor: _ana,
    );
    note(
      'Your extension request for Fix login redirect was approved',
      const Duration(hours: 1),
    );
    note('Write onboarding copy is due today', const Duration(hours: 2));
    note(
      'Budi commented on Review PR #42',
      const Duration(days: 1),
      actor: _budi,
      read: true,
    );
    note(
      'Citra moved Design empty state to in progress',
      const Duration(days: 1, hours: 2),
      actor: const User(id: 4, name: 'Citra'),
      read: true,
    );
    note(
      'Dimas mentioned you in Update favicon',
      const Duration(days: 2),
      actor: const User(id: 5, name: 'Dimas'),
      read: true,
    );
    note(
      'Budi marked Pick an icon set as done',
      const Duration(days: 2, hours: 3),
      actor: _budi,
      read: true,
    );

    _comments[login.id] = [
      Comment(
        author: _ana,
        body: 'Only happens on Safari for me. Chrome is fine.',
        createdAt: now.subtract(const Duration(hours: 2)),
      ),
      Comment(
        author: _budi,
        body: "Can this ship before Friday's release?",
        createdAt: now.subtract(const Duration(minutes: 45)),
      ),
    ];
  }
}
