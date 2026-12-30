/// `tasks.status` and `personal_tasks.status` in one enum. Personal tasks use
/// todo / inProgress / done; team tasks use waiting / inProgress / review /
/// done (arcbyte decision 0004).
enum TaskStatus {
  todo('to do'),
  waiting('waiting'),
  inProgress('in progress'),
  review('review'),
  done('done');

  const TaskStatus(this.label);
  final String label;
}

/// `priority_level`, 1..4.
enum Priority {
  low,
  medium,
  high,
  urgent;

  static Priority fromLevel(int level) => values[level.clamp(1, 4) - 1];

  int get level => index + 1;
}

enum RepeatUnit { day, week, month, year }

/// What proof a task asks for, and what a proof is (arcbyte decision 0030).
/// A task with no proof rule needs no review (0004).
enum ProofKind {
  image,
  file,
  link;

  /// The server's value; null and unknown values are no rule.
  static ProofKind? fromName(Object? name) =>
      name == null ? null : ProofKind.values.asNameMap()[name];

  String get label => '${name[0].toUpperCase()}${name.substring(1)}';
}

/// A recurring task's rule (0024): every N units, on weekdays for weekly,
/// ending on a date or after N tasks in all.
class Repeat {
  const Repeat({
    this.every = 1,
    this.unit = RepeatUnit.week,
    this.weekdays = const [],
    this.until,
    this.count,
  });

  final int every;
  final RepeatUnit unit;

  /// ISO weekdays, 1 = Monday. Weekly only.
  final List<int> weekdays;

  /// The last day an occurrence may fall on.
  final DateTime? until;

  /// Ends after this many tasks in all.
  final int? count;
}

/// One row in the list: a `tasks` row, or a `personal_tasks` row when
/// [personal] is true. Both tables map onto this one model so the list rules
/// work on either. Sub-tasks are Tasks with a [parentId].
class Task {
  const Task({
    required this.id,
    required this.name,
    required this.status,
    this.priority = Priority.medium,
    this.dueDate,
    this.description,
    this.assigneeId,
    this.creatorId,
    this.proofRule,
    this.personal = false,
    this.code,
    this.parentId,
    this.completedAt,
    this.recurringTaskId,
  });

  final int id;

  /// `tasks.name` or `personal_tasks.title`.
  final String name;
  final TaskStatus status;
  final Priority priority;
  final DateTime? dueDate;

  /// `tasks.description` or `personal_tasks.note`.
  final String? description;

  /// Team tasks only.
  final int? assigneeId;

  /// Who made the task; for a personal task, its owner.
  final int? creatorId;

  /// Set means finishing sends the task to review (0004), with this kind of
  /// proof (0030).
  final ProofKind? proofRule;
  final bool personal;

  /// `tasks.code`, e.g. "TW-0042". Personal tasks have none.
  final String? code;
  final int? parentId;

  /// `completed_date` or `completed_at`.
  final DateTime? completedAt;

  /// The schedule that created it (0024); null for a one-off task.
  final int? recurringTaskId;

  Task copyWith({
    String? name,
    String? Function()? description,
    TaskStatus? status,
    Priority? priority,
    DateTime? dueDate,
    int? Function()? assigneeId,
    int? creatorId,
    DateTime? Function()? completedAt,
    ProofKind? Function()? proofRule,
  }) => Task(
    id: id,
    name: name ?? this.name,
    status: status ?? this.status,
    priority: priority ?? this.priority,
    dueDate: dueDate ?? this.dueDate,
    description: description != null ? description() : this.description,
    assigneeId: assigneeId != null ? assigneeId() : this.assigneeId,
    creatorId: creatorId ?? this.creatorId,
    proofRule: proofRule != null ? proofRule() : this.proofRule,
    personal: personal,
    code: code,
    parentId: parentId,
    completedAt: completedAt != null ? completedAt() : this.completedAt,
    recurringTaskId: recurringTaskId,
  );
}

/// [notStarted] is active with no task yet: it starts on a later day.
enum RecurringStatus { notStarted, active, paused, ended }

/// A recurring task is a schedule (arcbyte decision 0024): it creates one
/// occurrence at a time on its dates, whether the last one is done or not.
/// Every division member reads it; only its leads run it (0012). Its
/// [creatorId] reviews its occurrences with the division's leads (0040).
class RecurringTask {
  const RecurringTask({
    required this.id,
    required this.divisionId,
    required this.creatorId,
    required this.name,
    required this.rule,
    this.description,
    this.priority = Priority.medium,
    this.proofRule,
    this.assigneeId,
    this.assigneeName,
    this.dueTime = '09:00',
    this.runCount = 0,
    this.nextRunAt,
    this.status = RecurringStatus.active,
    this.pausedAt,
  });

  final int id;
  final int divisionId;
  final int creatorId;
  final String name;
  final String? description;
  final Priority priority;
  final ProofKind? proofRule;

  /// Null once the assignee left; the schedule keeps running.
  final int? assigneeId;
  final String? assigneeName;

  /// Every, unit and weekdays; `until` and `count` are its end.
  final Repeat rule;

  /// "HH:MM", the occurrences' due time, on the team's clock.
  final String dueTime;
  final int runCount;
  final DateTime? nextRunAt;
  final RecurringStatus status;
  final DateTime? pausedAt;

  /// The server's own fields moved on; the rest as they are.
  RecurringTask copyWith({
    RecurringStatus? status,
    int? runCount,
    DateTime? Function()? nextRunAt,
    DateTime? Function()? pausedAt,
  }) => RecurringTask(
    id: id,
    divisionId: divisionId,
    creatorId: creatorId,
    name: name,
    rule: rule,
    description: description,
    priority: priority,
    proofRule: proofRule,
    assigneeId: assigneeId,
    assigneeName: assigneeName,
    dueTime: dueTime,
    runCount: runCount ?? this.runCount,
    nextRunAt: nextRunAt != null ? nextRunAt() : this.nextRunAt,
    status: status ?? this.status,
    pausedAt: pausedAt != null ? pausedAt() : this.pausedAt,
  );

  /// Tasks still to come when it ends after N; null when it doesn't.
  int? get left => rule.count == null
      ? null
      : (rule.count! - runCount).clamp(0, rule.count!);
}

/// A division's schedules, and whether the viewer may change them (0012).
typedef RecurringList = ({bool canManage, List<RecurringTask> schedules});

/// One schedule, with its occurrences newest first.
typedef RecurringDetail = ({
  RecurringTask schedule,
  bool canManage,
  List<Task> occurrences,
});

/// [myTasks] and [allTasks] are not places and never go to the API.
/// [myTasks] gathers the user's tasks from the other tabs (arcbyte decision
/// 0017); [allTasks] gathers every division and project task (0033).
enum TabKind { myTasks, allTasks, private, division, project }

/// A tab on the home screen: `private`, a division, or a project
/// (arcbyte decision 0002).
class TaskTab {
  const TaskTab(
    this.kind,
    this.id,
    this.name, {
    this.role,
    this.divisionId,
    this.status,
  });

  final TabKind kind;
  final int id;
  final String name;

  /// The viewer's `division_members.role_type` or `project_members.role`;
  /// null on `private`. Only decides which buttons show: the server checks
  /// every change. Not part of equality.
  final String? role;

  /// A project's division, whose leads may duplicate it (0029); null on
  /// the other tabs, and from a server that does not send it yet. Not part
  /// of equality.
  final int? divisionId;

  /// A project's status; null on the other tabs, and from a server that does
  /// not send it yet. Not part of equality.
  final ProjectStatus? status;

  /// A cancelled project is read-only (0029).
  bool get cancelled => status == ProjectStatus.cancelled;

  static const private = TaskTab(TabKind.private, 0, 'private');
  static const myTasks = TaskTab(TabKind.myTasks, 0, 'my tasks');
  static const allTasks = TaskTab(TabKind.allTasks, 0, 'all tasks');

  @override
  bool operator ==(Object other) =>
      other is TaskTab && other.kind == kind && other.id == id;

  @override
  int get hashCode => Object.hash(kind, id);
}

enum ProjectStatus { planning, inProgress, completed, cancelled, archived }

/// What Duplicate copies besides the tasks (0029).
enum CopyMode {
  /// Only the tasks; the cloner is the only member, tasks unassigned.
  tasks,

  /// The tasks and the team with their roles; tasks unassigned.
  team,

  /// As [team], and each task keeps its assignee and reviewer.
  assignees,
}

/// Info (`GET /projects/:id`, v2-A13): the project, who runs it, and its
/// top-level live tasks by status.
class ProjectInfo {
  const ProjectInfo({
    required this.id,
    required this.name,
    required this.status,
    this.description,
    this.dueDate,
    required this.divisionName,
    this.owner,
    this.personInCharge,
    required this.memberCount,
    required this.counts,
  });

  final int id;
  final String name;
  final ProjectStatus status;
  final String? description;

  /// A day, no time.
  final DateTime? dueDate;
  final String divisionName;
  final User? owner;
  final User? personInCharge;
  final int memberCount;

  /// Waiting, in progress, review and done; sub-tasks and archived tasks
  /// don't count (owner, 2026-12-03).
  final Map<TaskStatus, int> counts;

  int get total => counts.values.fold(0, (a, b) => a + b);
  int get done => counts[TaskStatus.done] ?? 0;
}

class User {
  const User({
    required this.id,
    required this.name,
    this.email,
    this.avatar,
    this.mustChangePassword = false,
  });

  final int id;
  final String name;

  /// A signed link to the user's photo (v2-A10), or null for the initial.
  final String? avatar;

  /// `users.email`. Only loaded for the viewer.
  final String? email;

  /// Only loaded for the viewer. Not enforced until the server has a
  /// change-password route (arcbyte decision 0007).
  final bool mustChangePassword;
}

/// Someone who can be assigned a task in a tab: `project_members.role` or
/// `division_members.role_type`.
class Member {
  const Member(this.user, this.role, {this.joinedAt, this.division});

  final User user;
  final String role;

  /// Their own division's name, under their name in the team sheet (v2-B18);
  /// one per user (0039). Null when in none, or from an older server.
  final String? division;

  /// When they joined the tab; the first lead by join date is a division
  /// task's default reviewer (0036). Null from a server that does not send it.
  final DateTime? joinedAt;
}

/// A `comments` row on a team task.
class Comment {
  const Comment({
    required this.author,
    required this.body,
    required this.createdAt,
    this.files = const [],
  });

  final User author;

  /// Empty when it carries files only.
  final String body;
  final DateTime createdAt;

  /// In the order they were sent (v2-A38, 0042).
  final List<MediaFile> files;
}

/// One row of the Discussion list: a task's comment thread (hifi H13).
class Discussion {
  const Discussion({
    required this.taskId,
    required this.code,
    required this.name,
    required this.tabName,
    required this.lastAuthor,
    required this.lastBody,
    this.lastFiles = 0,
    required this.lastAt,
    required this.unread,
    this.readOnly = false,
  });

  final int taskId;
  final String? code;
  final String name;
  final String tabName;
  final User lastAuthor;

  /// Empty when the last message had no text (an attachment).
  final String lastBody;

  /// How many files came with it.
  final int lastFiles;
  final DateTime lastAt;

  /// Comments by others since the viewer last opened it.
  final int unread;

  /// Its project is cancelled (0029): it reads, it takes no reply.
  final bool readOnly;
}

/// The Discussion list and the number of chats with something unread.
class DiscussionList {
  const DiscussionList(this.discussions, this.unread);

  final List<Discussion> discussions;
  final int unread;
}

enum ProofReview { waiting, approved, rejected }

/// The largest proof or comment file the server takes (v2-A35): checked
/// before sending.
const fileMaxBytes = 10 * 1024 * 1024;

/// The largest profile photo the server takes (v2-A10).
const photoMaxBytes = 5 * 1024 * 1024;

/// A picked photo or file, read and ready to send: an Image or File task's
/// proof (v2-B24), or a comment's file (v2-B35).
class FileUpload {
  const FileUpload({required this.name, required this.bytes});

  final String name;
  final List<int> bytes;
}

/// A `proofs` row: one submission, sent to review (0004). An image, a file or
/// a link (0030); every submission is kept with its review result.
class Proof {
  const Proof({
    required this.url,
    required this.author,
    required this.createdAt,
    this.kind = ProofKind.link,
    this.review = ProofReview.waiting,
    this.note,
    this.reviewer,
    this.fileName,
    this.size,
  });

  /// The link, or the uploaded file's address, which needs `fileHeaders`.
  final String url;
  final User author;
  final DateTime createdAt;
  final ProofKind kind;
  final ProofReview review;

  /// The reviewer's reason when it was rejected.
  final String? note;

  /// Who decided it; null while it waits.
  final User? reviewer;

  /// An uploaded file's name and size in bytes; null for a link.
  final String? fileName;
  final int? size;

  Proof decided(ProofReview review, User reviewer, {String? note}) => Proof(
    url: url,
    author: author,
    createdAt: createdAt,
    kind: kind,
    review: review,
    note: note,
    reviewer: reviewer,
    fileName: fileName,
    size: size,
  );
}

/// More time asked for a task (v2-B49): waiting for a reviewer, or rejected
/// with a reason. An approved one shows as the task's new due date.
class ExtensionRequest {
  const ExtensionRequest({
    required this.id,
    required this.by,
    required this.newDue,
    this.reason = '',
    this.rejected = false,
    this.decidedBy,
    this.decisionReason,
  });

  final int id;
  final User by;
  final DateTime newDue;
  final String reason;
  final bool rejected;
  final User? decidedBy;
  final String? decisionReason;
}

/// What Task Detail shows beyond the row. The server decides the `can*`
/// flags from roles (arcbyte decision 0004), so the app does not repeat
/// those rules.
class TaskDetail {
  const TaskDetail({
    required this.tab,
    this.subtasks = const [],
    this.comments = const [],
    this.assignee,
    this.proof,
    this.proofs = const [],
    this.extension,
    this.canDecideExtension = false,
    this.reviewers = const [],
    this.canReview = false,
    this.canArchive = false,
    this.canRequestExtension = false,
    this.recurring,
    this.canViewLog = false,
    this.readOnly = false,
    this.sharedBy,
  });

  /// Who shared the link this was opened with (v2-B52): the viewer is a guest,
  /// who sees no discussion and no proofs. Null for the team.
  final String? sharedBy;

  /// The task's project is cancelled (0029): nobody may change it, so task
  /// detail shows no actions. Sent by the server once A23 lands.
  final bool readOnly;

  /// The tab the task lives in.
  final TaskTab tab;
  final List<Task> subtasks;
  final List<Comment> comments;
  final User? assignee;

  /// The latest proof; an earlier one stays on the server after a rejection.
  final Proof? proof;

  /// Every proof, newest first (the first is [proof]).
  final List<Proof> proofs;

  /// The last request for more time, unless it was approved.
  final ExtensionRequest? extension;

  /// The viewer reviews the task, and [extension] waits for a decision.
  final bool canDecideExtension;

  /// The due date asked for, while nobody has decided.
  DateTime? get pendingExtension =>
      extension == null || extension!.rejected ? null : extension!.newDue;

  /// Who may approve or reject it (0040), by name: the reviewer chip.
  final List<User> reviewers;

  /// The viewer is the project's person-in-charge or author, or the
  /// division's admin or supervisor.
  final bool canReview;

  /// The viewer created the task.
  final bool canArchive;

  /// The viewer is a member, not management.
  final bool canRequestExtension;

  /// The schedule that created it, for the context strip (F8); null for a
  /// one-off task. Only its id, name, rule and time are filled in.
  final RecurringTask? recurring;

  /// The viewer leads the task's tab: its division's admins and supervisors,
  /// or its project's owners and persons-in-charge. The server's name is
  /// from the activity log (0014), which the app no longer shows (0034);
  /// task detail still uses it to let leads edit.
  final bool canViewLog;
}

/// A `notifications` row, with its text already written by the
/// server from `type` and `data`.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.text,
    required this.createdAt,
    this.actor,
    this.readAt,
    this.taskId,
    this.projectId,
  });

  /// `notifications.id` is a uuid.
  final String id;
  final String text;
  final DateTime createdAt;

  /// Who caused it. Null for system messages (due soon, approvals).
  final User? actor;
  final DateTime? readAt;

  /// What the row opens (v2-A8, 0038): a task, or a project for "added you
  /// to a project". Both null for a type the server doesn't know.
  final int? taskId;
  final int? projectId;

  bool get unread => readAt == null;

  AppNotification markRead(DateTime at) => AppNotification(
    id: id,
    text: text,
    createdAt: createdAt,
    actor: actor,
    readAt: readAt ?? at,
    taskId: taskId,
    projectId: projectId,
  );
}

/// A Media folder (A5): a project, or a division's tasks outside any
/// project. [division] is the project's division; null on a division folder.
class MediaFolder {
  const MediaFolder({
    required this.kind,
    required this.id,
    required this.name,
    this.division,
    required this.files,
    this.lastUpdated,
  });

  final TabKind kind;
  final int id;
  final String name;
  final String? division;
  final int files;

  /// Null while the folder holds no files.
  final DateTime? lastUpdated;
}

/// A task folder inside a [MediaFolder].
class TaskFolder {
  const TaskFolder({
    required this.taskId,
    this.code,
    required this.name,
    required this.files,
    this.lastUpdated,
  });

  final int taskId;
  final String? code;
  final String name;
  final int files;
  final DateTime? lastUpdated;
}

enum MediaType { image, document, link }

/// One of a task's files: an attachment or a proof. [url] is its
/// address, which needs `fileHeaders`, or the link when [type] is a link.
class MediaFile {
  const MediaFile({
    required this.id,
    required this.name,
    required this.type,
    this.size,
    this.mime,
    this.width,
    this.height,
    required this.url,
    this.uploadedAt,
    required this.uploader,
  });

  /// `attachment-<n>` or `proof-<n>`.
  final String id;
  final String name;
  final MediaType type;

  /// Bytes; null for a link.
  final int? size;
  final String? mime;
  final int? width;
  final int? height;
  final String url;
  final DateTime? uploadedAt;
  final User uploader;
}

/// What a read-only link opens (v2-A71): a project's or division's own tasks,
/// who shared it, and the people on those tasks.
typedef SharedPlace = ({
  TaskTab tab,
  User sharedBy,
  List<Task> tasks,
  List<User> people,
});

/// One task behind a read-only link; [people] name its sub-tasks' assignees.
typedef SharedTask = ({Task task, TaskDetail detail, List<User> people});
