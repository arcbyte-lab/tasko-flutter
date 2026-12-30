import 'models.dart';

/// Waiting on the assignee: counted on the calendar, can be overdue
/// (arcbyte decision 0004). A task in review is waiting on the reviewer.
bool isOpen(Task t) => switch (t.status) {
  TaskStatus.todo || TaskStatus.waiting || TaskStatus.inProgress => true,
  TaskStatus.review || TaskStatus.done => false,
};

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// Open, and due on a calendar day before today. The time part is ignored.
bool isOverdue(Task t, DateTime now) =>
    isOpen(t) &&
    t.dueDate != null &&
    dateOnly(t.dueDate!).isBefore(dateOnly(now));

/// By due date, no date last, ties by id.
int taskOrder(Task a, Task b) {
  final (da, db) = (a.dueDate, b.dueDate);
  if (da == null && db != null) return 1;
  if (da != null && db == null) return -1;
  final byDate = da == null ? 0 : da.compareTo(db!);
  return byDate != 0 ? byDate : a.id.compareTo(b.id);
}

enum DayGroup {
  overdue('OVERDUE'),
  today('TODAY'),
  tomorrow('TOMORROW'),
  later('LATER'),
  noDate('NO DATE');

  const DayGroup(this.label);
  final String label;
}

/// The list header a not-done task sits under. A past task in review is
/// not overdue, so it goes under today.
DayGroup dayGroup(Task t, DateTime now) {
  final due = t.dueDate;
  if (due == null) return DayGroup.noDate;
  if (isOverdue(t, now)) return DayGroup.overdue;
  final days = dateOnly(due).difference(dateOnly(now)).inDays;
  if (days <= 0) return DayGroup.today;
  if (days == 1) return DayGroup.tomorrow;
  return DayGroup.later;
}

/// The Monday of [d]'s week, at midnight.
DateTime mondayOf(DateTime d) =>
    DateTime(d.year, d.month, d.day - d.weekday + 1);

/// The week [month] folds to: the [selected] day's if it is in [month],
/// else [today]'s, else the month's first week. As its Monday.
DateTime foldWeek(DateTime month, DateTime? selected, DateTime today) {
  bool inMonth(DateTime? d) =>
      d != null && d.year == month.year && d.month == month.month;
  if (inMonth(selected)) return mondayOf(selected!);
  if (inMonth(today)) return mondayOf(today);
  return mondayOf(DateTime(month.year, month.month));
}

/// Open tasks by the calendar day they are due, each day in [taskOrder]
/// (arcbyte decisions 0003, 0016). Any day before today is overdue.
Map<DateTime, List<Task>> dueByDate(
  Iterable<Task> tasks, {
  bool Function(Task) counts = isOpen,
}) {
  final days = <DateTime, List<Task>>{};
  for (final t in tasks) {
    if (!counts(t) || t.dueDate == null) continue;
    days.putIfAbsent(dateOnly(t.dueDate!), () => []).add(t);
  }
  for (final list in days.values) {
    list.sort(taskOrder);
  }
  return days;
}

/// [dueByDate] for one [month], keyed by day of month.
Map<int, List<Task>> dueByDay(Iterable<Task> tasks, DateTime month) => {
  for (final MapEntry(key: d, :value) in dueByDate(tasks).entries)
    if (d.year == month.year && d.month == month.month) d.day: value,
};

/// How many open tasks are due on each day of [month].
Map<int, int> dueCounts(Iterable<Task> tasks, DateTime month) =>
    dueByDay(tasks, month).map((day, list) => MapEntry(day, list.length));

/// One arc of a calendar day's ring (hifi H12). A day gets one arc per kind
/// of task due that day, in this order clockwise from the top.
enum DayMark { overdue, open, review, done }

/// The kind of [task] due on [day]: done, in review, overdue (open and
/// before [today]) or open. It colours the task's ring arc and its title.
DayMark markOf(Task task, DateTime day, DateTime today) =>
    task.status == TaskStatus.done
    ? DayMark.done
    : task.status == TaskStatus.review
    ? DayMark.review
    : day.isBefore(today)
    ? DayMark.overdue
    : DayMark.open;

/// The kinds of task due on [day], for its ring.
Set<DayMark> dayMarks(Iterable<Task> due, DateTime day, DateTime today) => {
  for (final t in due) markOf(t, day, today),
};

/// Dots under a calendar day: 1 for 1 open task, 2 for 2–3, 3 for 4 or more
/// (arcbyte decision 0016), the old heatmap's steps.
int dotCount(int count) => switch (count) {
  <= 0 => 0,
  1 => 1,
  2 || 3 => 2,
  _ => 3,
};

/// Thrown by [statusAfterTick] when a task needs a proof before review: ask
/// the user for a link, then tick again with it.
class ProofRequired implements Exception {
  const ProofRequired();
}

/// Thrown before sending a picked proof over `fileMaxBytes` (v2-B24).
class ProofTooLarge implements Exception {
  const ProofTooLarge();

  String get message => 'The proof must be 10 MB or less';
}

/// What ticking the checkbox sets (arcbyte decisions 0004 and 0005), or null
/// when the tap does nothing (a task in review waits on its reviewer). A task
/// that needs a proof goes to review with [proofUrl] (decision 0007).
TaskStatus? statusAfterTick(Task t, {String? proofUrl}) {
  if (t.status == TaskStatus.review) return null;
  if (t.status == TaskStatus.done) {
    return t.personal ? TaskStatus.todo : TaskStatus.waiting;
  }
  if (t.personal || t.proofRule == null) return TaskStatus.done;
  if (proofUrl == null) throw const ProofRequired();
  return TaskStatus.review;
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

const monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// "Oct 3", or "Oct 3, 2027" outside [now]'s year.
String shortDate(DateTime d, DateTime now) {
  final s = '${_months[d.month - 1]} ${d.day}';
  return d.year == now.year ? s : '$s, ${d.year}';
}

const weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// "every week on Mon and Thu", "every 2 days, 6 times", "every month,
/// until Oct 30".
String repeatSummary(Repeat r, DateTime now) {
  final unit = r.every == 1 ? r.unit.name : '${r.every} ${r.unit.name}s';
  final days = [for (final d in r.weekdays) weekdayShort[d - 1]];
  final on = days.isEmpty
      ? ''
      : days.length == 1
      ? ' on ${days.single}'
      : ' on ${days.sublist(0, days.length - 1).join(', ')} and ${days.last}';
  final ends = r.count != null
      ? ', ${r.count} ${r.count == 1 ? 'time' : 'times'}'
      : r.until != null
      ? ', until ${shortDate(r.until!, now)}'
      : '';
  return 'every $unit$on$ends';
}

/// The bar under Task Detail (arcbyte lofi ticket T9).
enum DetailAction {
  startWorking,
  markDone,
  submitProof,
  waitingForReview,
  review,
  done,
  none,
}

/// What the action bar offers [viewerId] on [t]. A reviewer who is also the
/// assignee may review their own task (arcbyte decision 0004).
DetailAction actionFor(
  Task t, {
  required int viewerId,
  required bool canReview,
}) {
  if (t.status == TaskStatus.done) return DetailAction.done;
  final mine = t.personal || t.assigneeId == viewerId;
  if (t.status == TaskStatus.review) {
    if (canReview) return DetailAction.review;
    return mine ? DetailAction.waitingForReview : DetailAction.none;
  }
  if (!mine) return DetailAction.none;
  if (t.status == TaskStatus.todo || t.status == TaskStatus.waiting) {
    return DetailAction.startWorking;
  }
  return t.proofRule == null ? DetailAction.markDone : DetailAction.submitProof;
}

/// A sub-task's checkbox in its parent's detail works only when the
/// sub-task needs no proof and no review; otherwise it moves on in its own
/// detail (decision 0028). Review only follows a proof here (0004).
bool canTickSubtask(Task sub) => sub.proofRule == null;

/// The parent cannot go to review or done while a sub-task is not done
/// (decision 0028): Submit proof and Mark done stay disabled.
bool isGated(Iterable<Task> subtasks) =>
    subtasks.any((s) => s.status != TaskStatus.done);

/// After the due date in task detail: "4d late", "today", "tomorrow", or
/// null. Only an open task is late.
String? dueNote(Task t, DateTime now) {
  final due = t.dueDate;
  if (due == null || !isOpen(t)) return null;
  final days = dateOnly(due).difference(dateOnly(now)).inDays;
  return switch (days) {
    < 0 => '${-days}d late',
    0 => 'today',
    1 => 'tomorrow',
    _ => null,
  };
}

/// "just now", "45m ago", "2h ago", "3d ago", "2w ago", then after five weeks
/// the short date.
String relativeTime(DateTime then, DateTime now) {
  final d = now.difference(then);
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes}m ago';
  if (d.inDays < 1) return '${d.inHours}h ago';
  if (d.inDays < 7) return '${d.inDays}d ago';
  if (d.inDays < 35) return '${d.inDays ~/ 7}w ago';
  return shortDate(then, now);
}

/// A notification's group in the sheet (0038): TODAY, YESTERDAY, then
/// "MON, OCT 5".
String notificationDay(DateTime then, DateTime now) {
  final days = dateOnly(now).difference(dateOnly(then)).inDays;
  if (days == 0) return 'TODAY';
  if (days == 1) return 'YESTERDAY';
  return '${weekdayShort[then.weekday - 1]}, ${shortDate(then, now)}'
      .toUpperCase();
}

/// The time of day, "09:12".
String clockTime(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// The viewer may create a project in [tab]: a division they are an admin
/// or supervisor of (arcbyte decision 0010).
bool canCreateProject(TaskTab tab) =>
    tab.kind == TabKind.division &&
    (tab.role == 'admin' || tab.role == 'supervisor');

/// The viewer may add, re-role and remove members of [tab]: a project they
/// own or are the person-in-charge of (arcbyte decision 0010).
bool canManageMembers(TaskTab tab) =>
    tab.kind == TabKind.project &&
    (tab.role == 'owner' || tab.role == 'person-in-charge');

/// The roles the viewer, with [myRole] in a project, may give [m] in the
/// team sheet (v2-B18, 0010, 0023). None for the owner's row, which is
/// locked; an owner may also pick Owner, which hands the project over.
List<String> teamRolesFor(String? myRole, Member m) {
  if (m.role == 'owner') return const [];
  if (myRole != 'owner' && myRole != 'person-in-charge') return const [];
  return [if (myRole == 'owner') 'owner', 'person-in-charge', 'member'];
}

/// The viewer may share [tab] with a read-only link: a project's owner and
/// person in charge, or a division's leads (rules.md, "Read-only links").
bool canShare(TaskTab tab) => canManageMembers(tab) || canCreateProject(tab);

/// The viewer, with [myRole], may remove [m]: an owner or PIC, never the
/// owner's row, never themselves (they leave instead).
bool canRemoveFromTeam(String? myRole, Member m, int meId) =>
    m.user.id != meId &&
    m.role != 'owner' &&
    (myRole == 'owner' || myRole == 'person-in-charge');

/// The viewer may leave: any member but the owner, who hands over first
/// (0023).
bool canLeaveTeam(String? myRole) => myRole != null && myRole != 'owner';

/// The viewer may see and set up [tab]'s repeating tasks: the same division
/// admins and supervisors who create projects (arcbyte decision 0012).
bool canManageRepeats(TaskTab tab) => canCreateProject(tab);

/// The viewer may edit [project]: its owner and person in charge (A20).
bool canEditProject(TaskTab project) => canManageMembers(project);

/// The viewer may cancel [project]: its owner only (0029).
bool canCancelProject(TaskTab project) =>
    project.kind == TabKind.project && project.role == 'owner';

/// The viewer may duplicate [project]: a lead of its division (0029).
/// [tabs] carry the viewer's division roles.
bool canDuplicateProject(TaskTab project, List<TaskTab> tabs) => tabs.any(
  (t) =>
      t.kind == TabKind.division &&
      t.id == project.divisionId &&
      canCreateProject(t),
);

/// The viewer may open [tab]'s activity log: a division's admins and
/// supervisors (arcbyte decision 0014).
bool canViewDivisionLog(TaskTab tab) => canCreateProject(tab);

/// The viewer may open [tab]'s activity log: a project's owners and
/// persons-in-charge. Leading its division is not enough (decision 0014).
bool canViewProjectLog(TaskTab tab) => canManageMembers(tab);

/// The viewer manages [tab], so reviews its tasks (0040): a division's
/// admins and supervisors, a project's owner and person-in-charge. A task's
/// creator reviews it too: see [isReviewer].
bool canReview(TaskTab tab) => canCreateProject(tab) || canManageMembers(tab);

/// [t], which lives in [tab], shows in "my tasks" for user [meId]
/// (decision 0017): every personal task, team tasks assigned to them, and
/// tasks waiting for their review.
bool isMine(Task t, TaskTab tab, int meId) =>
    tab.kind == TabKind.private ||
    t.assigneeId == meId ||
    (t.status == TaskStatus.review && isReviewer(t, tab, meId));

/// What the calendar counts in "my tasks": open tasks, and reviews, which
/// are open for their reviewer.
bool isOpenOrReview(Task t) => isOpen(t) || t.status == TaskStatus.review;

/// The four counts on the home strip (arcbyte decision 0018, hifi H12).
class Workload {
  const Workload({
    this.inProgress = 0,
    this.toReview = 0,
    this.dueSoon = 0,
    this.overdue = 0,
  });

  final int inProgress;
  final int toReview;
  final int dueSoon;
  final int overdue;
}

/// [all] is every task with the tab it lives in. A task can count twice, so
/// the counts have no total.
/// - in progress: mine (assigned to me, or personal) and started;
/// - to review: made by me, assigned to someone else, now in review;
/// - due soon: open, mine, due today or tomorrow (not yet overdue);
/// - overdue: open and mine, due before [today].
// ponytail: "due soon" is today or tomorrow by calendar day, a loose 48
// hours; use the time of day if that proves too coarse.
Workload countWorkload(
  Iterable<(Task, TaskTab)> all,
  int meId,
  DateTime today,
) {
  var (inProgress, toReview, dueSoon, overdue) = (0, 0, 0, 0);
  final soon = dateOnly(today).add(const Duration(days: 1));
  for (final (t, tab) in all) {
    if (t.status == TaskStatus.review &&
        t.creatorId == meId &&
        t.assigneeId != meId) {
      toReview++;
    }
    if (!isMine(t, tab, meId) || !isOpen(t)) continue;
    if (t.status == TaskStatus.inProgress &&
        (t.personal || t.assigneeId == meId)) {
      inProgress++;
    }
    if (isOverdue(t, today)) {
      overdue++;
    } else if (t.dueDate != null && !dateOnly(t.dueDate!).isAfter(soon)) {
      dueSoon++;
    }
  }
  return Workload(
    inProgress: inProgress,
    toReview: toReview,
    dueSoon: dueSoon,
    overdue: overdue,
  );
}

/// [viewerId] may approve or reject [t], which lives in [tab] (0040): its
/// creator, or a manager of where it lives (a project's owner or PIC, a
/// division's admins and supervisors). The assignee may be one. [tab]
/// carries the viewer's role there.
bool isReviewer(Task t, TaskTab tab, int viewerId) =>
    !t.personal && (t.creatorId == viewerId || canReview(tab));

/// [viewerId] may approve or reject [t] now: it is in review, they review
/// it (0040), and its project is not cancelled (0029).
bool canDecideReview(
  Task t,
  TaskTab tab,
  int viewerId, {
  bool readOnly = false,
}) =>
    !readOnly && t.status == TaskStatus.review && isReviewer(t, tab, viewerId);

/// [viewerId] may edit [t]: a personal task's owner, or a team task's
/// assignee or reviewers (0007, 0040). Nothing in a cancelled project (0029).
bool canEditTask(Task t, TaskTab tab, int viewerId, {bool readOnly = false}) =>
    !readOnly &&
    (t.personal
        ? t.creatorId == viewerId
        : t.assigneeId == viewerId || isReviewer(t, tab, viewerId));

/// Only a team task's reviewers change its assignee (0007, 0040).
bool canChangeAssignee(
  Task t,
  TaskTab tab,
  int viewerId, {
  bool readOnly = false,
}) => !readOnly && isReviewer(t, tab, viewerId);

/// A cancelled project's tasks can be read, not changed (0029).
bool isReadOnly(TaskTab tab) => tab.cancelled;

/// The reviewer chip (0040, owner 2026-12-04): "Ana, Mira", or "Ana +2"
/// past two. The viewer reads as "Me".
String reviewersLabel(List<User> reviewers, int? meId) {
  final names = [for (final u in reviewers) u.id == meId ? 'Me' : u.name];
  return names.length <= 2
      ? names.join(', ')
      : '${names.first} +${names.length - 1}';
}
