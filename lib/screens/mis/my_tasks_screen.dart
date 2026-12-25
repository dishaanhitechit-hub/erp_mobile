import 'dart:async';

import 'package:flutter/material.dart';
import '../../config/access_control.dart';
import '../../config/guide_content.dart';
import '../../services/api_service.dart';
import '../../services/mis_api.dart';
import '../../services/offline_store.dart';
import '../../services/task_actions.dart';
import '../../theme/app_theme.dart';
import '../../widgets/guide_widgets.dart';
import '../../widgets/paged_rows.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/pp_widgets.dart';
import '../../widgets/flow_icons.dart';
import '../../widgets/timeline.dart';
import '../../widgets/edox.dart';
import 'mis_common.dart';
import 'team_task_panel.dart';

/// My Self Tasks.
///   Start → clock runs (paused while On Hold) → Done → task is LOCKED.
///   A locked task can only be reopened by a higher level (on request).
///   Done waits 5 s with Undo before it is sent (see [PendingDone]).
class MyTasksScreen extends StatefulWidget {
  const MyTasksScreen({super.key});
  @override
  State<MyTasksScreen> createState() => _MyTasksScreenState();
}

// ── due-date groups for open tasks ──

enum DueBucket { overdue, today, thisWeek, later, noDate }

const dueBucketLabels = {
  DueBucket.overdue: 'Overdue',
  DueBucket.today: 'Due today',
  DueBucket.thisWeek: 'This week',
  DueBucket.later: 'Later',
  DueBucket.noDate: 'No date',
};

/// Which group an open task falls in. "This week" runs to Sunday.
DueBucket dueBucket(Map<String, dynamic> t, DateTime now) {
  if (t['isOverdue'] == true) return DueBucket.overdue;
  final d = DateTime.tryParse('${t['dueDate'] ?? ''}');
  if (d == null) return DueBucket.noDate;
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  if (day.isBefore(today)) return DueBucket.overdue; // server flag can lag a refresh
  if (day == today) return DueBucket.today;
  final endOfWeek = today.add(Duration(days: DateTime.sunday - today.weekday));
  return day.isAfter(endOfWeek) ? DueBucket.later : DueBucket.thisWeek;
}

const _prioRank = {'Immediate': 0, 'Critical': 0, 'High': 1, 'Scheduled': 2, 'Medium': 2, 'Low': 3};

/// Groups in fixed order (empty ones left out); inside a group: earliest due first, then priority.
List<(DueBucket, List<Map<String, dynamic>>)> groupTasks(List<Map<String, dynamic>> items, DateTime now) {
  final by = <DueBucket, List<Map<String, dynamic>>>{};
  for (final t in items) {
    by.putIfAbsent(dueBucket(t, now), () => []).add(t);
  }
  String key(Map<String, dynamic> t) => '${t['dueDate'] ?? '9999-99-99'} ${t['dueTime'] ?? '99:99'}';
  return [
    for (final b in DueBucket.values)
      if (by[b] != null)
        (b, by[b]!..sort((a, c) {
          final k = key(a).compareTo(key(c));
          return k != 0 ? k : (_prioRank[a['priority']] ?? 9).compareTo(_prioRank[c['priority']] ?? 9);
        })),
  ];
}

class _MyTasksScreenState extends State<MyTasksScreen> with PagedRows<MyTasksScreen> {
  static const _filters = {'Open': 'To Do,In Progress,On Hold', 'Done': 'Done', 'All': ''};
  /// Same tabs as the web Self Task page: All (everything I am in) · Self (only tasks I
  /// created) · Team (team tasks I created or am a member of).
  String _scope = 'my_all'; // my_all | self | team_task
  String _filter = 'Open';
  List<Map<String, dynamic>> get _items => rows;
  int _toDecide = 0;
  bool _loading = true;
  String? _error;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _load();
    PendingDone.instance.addListener(_repaint);
    NetworkStatus.instance.backOnline.addListener(_load);
    // keep running timers live
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && _items.any((t) => t['isRunning'] == true)) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    PendingDone.instance.removeListener(_repaint);
    NetworkStatus.instance.backOnline.removeListener(_load);
    super.dispose();
  }

  void _repaint() { if (mounted) setState(() {}); }

  @override
  Future<PageData> fetchPage(int page, int limit) =>
      MisApi.instance.myTasksPage(status: _filters[_filter], scope: _scope, page: page, limit: limit);

  /// [fresh]: another tab or filter was chosen, so start at the top again.
  Future<void> _load({bool fresh = false}) async {
    if (!mounted) return;
    setState(() { _loading = true; _error = null; if (fresh) rows = []; });
    var replaced = false;
    try {
      final stats = MisApi.instance.taskStats().catchError((_) => <String, dynamic>{});
      if (await reloadRows(fromStart: fresh) == null) {
        replaced = true;
        return;
      }
      final s = await stats;
      if (!mounted) return;
      setState(() => _toDecide = (s['reopenToDecide'] as num?)?.toInt() ?? 0);
    } catch (e) {
      if (mounted) setState(() => _error = NetworkStatus.instance.online ? '$e' : GuideContent.offline);
    } finally {
      if (mounted && !replaced) setState(() => _loading = false);
    }
  }

  Future<void> _act(Future<void> Function() fn, String ok) async {
    if (await runAction(context, fn, ok)) {
      _load();
      RunningTask.instance.refresh();
    }
  }

  void _start(Map<String, dynamic> t) =>
      _act(() => MisApi.instance.startTask(t['id'] as int), '${t['taskCode']} started — time is being measured');

  void _done(Map<String, dynamic> t) => PendingDone.instance.markDone(context, t, onSettled: _load);

  /// Swipe right / round button: Start a To Do, finish anything else.
  void _primary(Map<String, dynamic> t) => t['status'] == 'To Do' ? _start(t) : _done(t);

  /// Swipe left: Pause a running task, Resume a paused one.
  void _secondary(Map<String, dynamic> t) {
    final id = t['id'] as int;
    if (t['status'] == 'In Progress') {
      _act(() => MisApi.instance.setTaskStatus(id, 'On Hold'), '${t['taskCode']} paused — clock stopped');
    } else if (t['status'] == 'On Hold') {
      _act(() => MisApi.instance.startTask(id), '${t['taskCode']} resumed');
    }
  }

  Future<void> _open(Map<String, dynamic> t) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => TaskDetailScreen(id: t['id'] as int)));
    _load();
  }

  /// Long-press: due date, priority, comment — without opening the task.
  Future<void> _quickMenu(Map<String, dynamic> t) async {
    final id = t['id'] as int;
    final locked = t['isLocked'] == true || PendingDone.instance.isPending(id);
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.bgCard,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(14))),
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
            child: Text('${t['title']}', maxLines: 2, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700, fontSize: 16)),
          ),
          if (locked)
            const Padding(padding: EdgeInsets.symmetric(horizontal: 18), child: GuideHint(GuideContent.hintLocked))
          else ...[
            ListTile(leading: const Icon(Icons.event_outlined), title: const Text('Change due date'),
                onTap: () => Navigator.pop(c, 'due')),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Wrap(spacing: 8, children: [
                for (final p in taskPriorities)
                  ChoiceChip(
                    label: Text(p),
                    selected: t['priority'] == p,
                    onSelected: (_) => Navigator.pop(c, 'prio:$p'),
                  ),
              ]),
            ),
            ListTile(leading: const Icon(Icons.chat_bubble_outline_outlined), title: const Text('Add a comment'),
                onTap: () => Navigator.pop(c, 'comment')),
          ],
          ListTile(leading: const Icon(Icons.open_in_new_outlined), title: const Text('Open task'),
              onTap: () => Navigator.pop(c, 'open')),
          const SizedBox(height: 6),
        ]),
      ),
    );
    if (!mounted || choice == null) return;
    final api = MisApi.instance;
    if (choice == 'open') {
      _open(t);
    } else if (choice == 'due') {
      final now = DateTime.now();
      final cur = DateTime.tryParse('${t['dueDate'] ?? ''}');
      final picked = await showDatePicker(context: context, firstDate: now.subtract(const Duration(days: 30)),
          lastDate: now.add(const Duration(days: 730)), initialDate: cur ?? now);
      if (picked != null) _act(() => api.updateTask(id, {'dueDate': isoDay(picked)}), 'Due date changed');
    } else if (choice.startsWith('prio:')) {
      final p = choice.substring(5);
      if (p != t['priority']) _act(() => api.updateTask(id, {'priority': p}), 'Priority set to $p');
    } else if (choice == 'comment') {
      final c = TextEditingController();
      final text = await showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Add a comment'),
          content: TextField(controller: c, autofocus: true, maxLines: 3, decoration: const InputDecoration(hintText: 'Write a comment…')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
            TextButton(onPressed: () => c.text.trim().isEmpty ? null : Navigator.pop(d, c.text.trim()), child: const Text('Add')),
          ],
        ),
      );
      c.dispose();
      if (text != null) _act(() => api.commentTask(id, text), 'Comment added');
    }
  }

  Future<void> _add({bool? team}) async {
    if (await showAddTaskSheet(context, team: team ?? _scope == 'team_task')) _load();
  }

  Widget _row(Map<String, dynamic> t, int nowMs) {
    const canAct = AccessControl.misActionsOnMobile;
    final id = t['id'];
    final status = '${t['status']}';
    final pending = PendingDone.instance.isPending(id);
    var dir = DismissDirection.none;
    // a team task follows its members' parts — no swipe Start/Done on it
    if (canAct && !pending && t['isLocked'] != true && t['isTeam'] != true) {
      if (status == 'To Do') {
        dir = DismissDirection.startToEnd;
      } else if (status == 'In Progress' || status == 'On Hold') {
        dir = DismissDirection.horizontal;
      }
    }
    return Dismissible(
      key: ValueKey('task-$id'),
      direction: dir,
      dismissThresholds: const {DismissDirection.startToEnd: 0.3, DismissDirection.endToStart: 0.3},
      confirmDismiss: (d) async {
        d == DismissDirection.startToEnd ? _primary(t) : _secondary(t);
        return false; // the row stays; the list reloads
      },
      background: _swipeBg(status == 'To Do' ? 'Start' : 'Done',
          status == 'To Do' ? Icons.play_arrow : Icons.check,
          status == 'To Do' ? statusColor('In Progress') : statusColor('Done'), Alignment.centerLeft),
      secondaryBackground: _swipeBg(status == 'On Hold' ? 'Resume' : 'Pause',
          status == 'On Hold' ? Icons.play_arrow : Icons.pause_outlined, statusColor('On Hold'), Alignment.centerRight),
      child: _TaskTile(
        task: t,
        nowMs: nowMs,
        pendingDone: pending,
        showOwner: _scope == 'my_all',
        canAct: canAct,
        onQuick: () => _primary(t),
        onOpen: () => _open(t),
        onLongPress: () => _quickMenu(t),
      ),
    );
  }

  Widget _swipeBg(String label, IconData icon, Color color, Alignment align) => Container(
        alignment: align,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.zero),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: Colors.white),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        ]),
      );

  Widget _header(DueBucket b, int count, {bool more = false}) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${dueBucketLabels[b]!} ($count${more ? '+' : ''})',
              style: TextStyle(
                  color: b == DueBucket.overdue ? statusColor('Cancelled') : AppColors.textSecondary,
                  fontSize: 13, fontWeight: FontWeight.w600)),
          if (b == DueBucket.noDate) const GuideHint(GuideContent.hintNoDueDate),
        ]),
      );

  Widget _list() {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final list = <Widget>[];
    if (_filter == 'Open') {
      final groups = groupTasks(_items, DateTime.now());
      for (final (b, items) in groups) {
        // the last group may go on in the next page
        list.add(_header(b, items.length, more: hasNext && b == groups.last.$1));
        for (final t in items) {
          list.add(_row(t, nowMs));
        }
      }
    } else {
      for (final t in _items) {
        list.add(_row(t, nowMs));
      }
    }
    list.add(moreFooter());
    return LoadMore(
      onMore: loadMoreRows,
      child: ListView.builder(padding: const EdgeInsets.only(bottom: 90), itemCount: list.length, itemBuilder: (_, i) => list[i]),
    );
  }

  @override
  Widget build(BuildContext context) {
    const canAct = AccessControl.misActionsOnMobile;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: const PPAppBar(title: 'My Tasks', subtitle: 'Self tasks', actions: [
        GuideHelpButton(screen: 'tasks', topic: GuideContent.tasks, title: 'My Tasks'),
      ]),
      floatingActionButton: canAct
          ? FloatingActionButton.extended(
              onPressed: _add,
              backgroundColor: AppColors.accent,
              foregroundColor: AppColors.onAccent,
              icon: Icon(_scope == 'team_task' ? Icons.group_add_outlined : Icons.add),
              label: Text(_scope == 'team_task' ? 'New team task' : 'New task'),
            )
          : null,
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'my_all', label: Text('All Tasks')),
              ButtonSegment(value: 'self', label: Text('Self Task')),
              ButtonSegment(value: 'team_task', label: Text('Team Task')),
            ],
            selected: {_scope},
            onSelectionChanged: (s) { setState(() => _scope = s.first); _load(fresh: true); },
          ),
        ),
        // on a small phone with large text these may scroll, so the list keeps its room
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.36),
          child: SingleChildScrollView(child: Column(children: [
        const GuideTourCard(screen: 'tasks', topic: GuideContent.tasks),
        if (_toDecide > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Material(
              color: statusColor('On Hold').withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(8),
              child: ListTile(
                dense: true,
                leading: Icon(Icons.hourglass_top_outlined, color: statusColor('On Hold')),
                title: Text('$_toDecide reopen request${_toDecide > 1 ? 's' : ''} waiting for you',
                    style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => const ReopenRequestsScreen()));
                  _load();
                },
              ),
            ),
          ),
          ])),
        ),
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            children: [
              for (final f in _filters.keys)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(f),
                    selected: _filter == f,
                    onSelected: (_) { setState(() => _filter = f); _load(fresh: true); },
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: _loading && _items.isEmpty
                ? const SkeletonRows(rows: 8, rowHeight: 76)
                : _error != null
                    ? ListView(children: [LoadError(_error!, onRetry: _load)])
                    : _items.isEmpty
                        ? ListView(children: [
                            const SizedBox(height: 60),
                            EmptyState(
                                icon: Icons.task_alt_outlined,
                                title: 'Nothing here',
                                message: _scope == 'team_task'
                                    ? 'No team tasks yet. Tap "New team task" to give one job to several people.'
                                    : _filter == 'Done' ? GuideContent.emptyDoneTasks : GuideContent.emptyOpenTasks),
                          ])
                        : _list(),
          ),
        ),
      ]),
    );
  }
}

class _TaskTile extends StatelessWidget {
  final Map<String, dynamic> task;
  final int nowMs;
  final bool canAct, showOwner, pendingDone;
  final VoidCallback onQuick, onOpen, onLongPress;
  const _TaskTile({required this.task, required this.nowMs, required this.canAct, required this.showOwner,
      required this.pendingDone, required this.onQuick, required this.onOpen, required this.onLongPress});

  @override
  Widget build(BuildContext context) {
    final status = pendingDone ? 'Done' : '${task['status']}';
    final locked = task['isLocked'] == true;
    final overdue = task['isOverdue'] == true && !pendingDone;
    final team = task['isTeam'] == true;
    final Widget lead;
    if (team && !locked && status != 'Cancelled') {
      lead = const Padding(padding: EdgeInsets.all(12), child: Icon(Icons.groups_outlined, color: teamColor, size: 22));
    } else if (pendingDone) {
      lead = Padding(padding: const EdgeInsets.all(12), child: Icon(Icons.check_circle, color: statusColor('Done'), size: 22));
    } else if (locked) {
      lead = Padding(
        padding: const EdgeInsets.all(12),
        child: Icon(task['reopenPending'] == true ? Icons.hourglass_top_outlined : Icons.lock_outlined,
            color: task['reopenPending'] == true ? statusColor('On Hold') : AppColors.textMuted, size: 22),
      );
    } else if (status == 'To Do' || status == 'In Progress' || status == 'On Hold') {
      final start = status == 'To Do';
      lead = IconButton(
        tooltip: start ? 'Start' : 'Mark done',
        onPressed: canAct ? onQuick : null,
        icon: Icon(start ? Icons.play_circle_outline_outlined : Icons.radio_button_unchecked_outlined,
            color: start ? statusColor('In Progress') : AppColors.textMuted, size: 26),
      );
    } else {
      lead = Padding(padding: const EdgeInsets.all(12), child: Icon(Icons.block_outlined, color: AppColors.textMuted, size: 22));
    }
    return Material(
      color: AppColors.bgCard,
      child: InkWell(
        onTap: onOpen,
        onLongPress: onLongPress,
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.divider))),
          child: Row(children: [
            lead,
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${task['title']}',
                    style: TextStyle(
                        color: locked || pendingDone ? AppColors.textMuted : AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                        decoration: status == 'Done' || status == 'Cancelled' ? TextDecoration.lineThrough : null)),
                const SizedBox(height: 4),
                Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Pill(pendingDone ? 'Done. Undo below' : status, statusColor(status)),
                  if (task['priority'] == 'Immediate') Pill('Immediate', priorityColor('Immediate')),
                  TaskTimerText(task, nowMs: nowMs),
                  if (task['dueDate'] != null)
                    Text('Due ${fmtDateTimeParts(task['dueDate'], task['dueTime'])}',
                        style: TextStyle(
                            color: overdue ? statusColor('Cancelled') : AppColors.textSecondary,
                            fontSize: 11,
                            fontWeight: overdue ? FontWeight.w700 : FontWeight.w400)),
                  if (team) ...[
                    Pill('Team, ${task['teamDone'] ?? 0}/${task['teamSize'] ?? 0} done', teamColor),
                    if (task['myPartStatus'] != null)
                      Text('my part: ${task['myPartStatus']}',
                          style: TextStyle(color: partColor('${task['myPartStatus']}'), fontSize: 11, fontWeight: FontWeight.w600)),
                  ] else if (showOwner && task['ownerName'] != null)
                    Text('→ ${task['ownerName']}', style: TextStyle(color: AppColors.textSecondary, fontSize: 11)),
                  Text('${task['taskCode']}', style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// "New task" sheet — used by My Tasks and the Home "+ Add To-Do" button.
/// True when a task was added. Pass [task] to edit it instead (same fields as
/// the web TaskFormDialog: project, assign to, handover, dates, tags…).
/// [team]: a new Team Task — pick any people, each with their own part.
Future<bool> showAddTaskSheet(BuildContext context, {Map<String, dynamic>? task, bool team = false}) async {
  final added = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.bgCard,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(14))),
    builder: (_) => TaskFormSheet(task: task, team: team),
  );
  return added == true;
}

/// Same date/time rules as the web form. null = fine.
String? taskDateError({DateTime? start, TimeOfDay? startT, DateTime? due, TimeOfDay? dueT}) {
  if (start != null && due != null) {
    final s = DateTime(start.year, start.month, start.day), d = DateTime(due.year, due.month, due.day);
    if (d.isBefore(s)) return 'Due date is before start date';
    if (d == s && startT != null && dueT != null &&
        dueT.hour * 60 + dueT.minute <= startT.hour * 60 + startT.minute) {
      return 'Due time must be after start time';
    }
  }
  return null;
}

class TaskFormSheet extends StatefulWidget {
  final Map<String, dynamic>? task;
  /// New Team Task (members are added here; on an existing one they are managed in the detail screen).
  final bool team;
  const TaskFormSheet({super.key, this.task, this.team = false});
  @override
  State<TaskFormSheet> createState() => _TaskFormSheetState();
}

class _TaskFormSheetState extends State<TaskFormSheet> {
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _est = TextEditingController();
  final _tags = TextEditingController();
  DateTime? _start, _due;
  TimeOfDay? _startT, _dueT;
  String _priority = defaultTaskPriority;
  String? _project; // null = Company (no project)
  Map<String, dynamic>? _owner; // null = myself
  Map<String, dynamic>? _handover; // null = no one
  bool _canAssign = false;
  bool _saving = false;

  bool get _isEdit => widget.task != null;
  bool get _isTeam => _isEdit ? widget.task!['isTeam'] == true : widget.team;
  /// New team task: [{'user': {id, name, empCode}, 'part': controller}]
  final List<Map<String, dynamic>> _members = [];

  @override
  void initState() {
    super.initState();
    final t = widget.task;
    if (t == null) {
      _project = ApiService.instance.projectCode;
    } else {
      _title.text = '${t['title'] ?? ''}';
      _desc.text = '${t['description'] ?? ''}';
      _est.text = t['estimatedHours'] == null ? '' : '${t['estimatedHours']}';
      _tags.text = ((t['tags'] as List?) ?? const []).join(', ');
      _priority = taskPriorities.contains(t['priority']) ? '${t['priority']}' : defaultTaskPriority;
      _project = t['projectCode']?.toString();
      _start = DateTime.tryParse('${t['startDate'] ?? ''}');
      _due = DateTime.tryParse('${t['dueDate'] ?? ''}');
      _startT = _parseTime(t['startTime']);
      _dueT = _parseTime(t['dueTime']);
      if (t['ownerUserId'] != null) _owner = {'id': t['ownerUserId'], 'name': t['ownerName']};
      if (t['handoverUserId'] != null) _handover = {'id': t['handoverUserId'], 'name': t['handoverName']};
    }
    MisApi.instance.taskAccess().then((a) {
      if (mounted) setState(() => _canAssign = a['canEditOthers'] == true);
    }).catchError((_) {});
  }

  static TimeOfDay? _parseTime(dynamic v) {
    final p = '${v ?? ''}'.split(':');
    if (p.length < 2) return null;
    final h = int.tryParse(p[0]), m = int.tryParse(p[1]);
    return h == null || m == null ? null : TimeOfDay(hour: h, minute: m);
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _est.dispose();
    _tags.dispose();
    for (final m in _members) {
      (m['part'] as TextEditingController).dispose();
    }
    super.dispose();
  }

  Future<void> _addMember() async {
    final taken = {for (final m in _members) (m['user'] as Map)['id']};
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.bgCard,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(14))),
      builder: (_) => PersonPicker(
        title: 'Add team member',
        load: () async => [for (final u in await MisApi.instance.teamUsers()) if (!taken.contains(u['id'])) u],
      ),
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    setState(() => _members.add({'user': picked, 'part': TextEditingController()}));
  }

  String _hhmm(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  List<String> get _tagList => [for (final x in _tags.text.split(',')) if (x.trim().isNotEmpty) x.trim()];

  Future<void> _save() async {
    final m = ScaffoldMessenger.of(context);
    void warn(String msg) => m.showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
    if (_title.text.trim().isEmpty) return warn('Write what needs to be done');
    final err = taskDateError(start: _start, startT: _startT, due: _due, dueT: _dueT);
    if (err != null) return warn(err);
    final est = double.tryParse(_est.text.trim());
    if (_isTeam && !_isEdit && _members.isEmpty) return warn('Add at least one team member');
    setState(() => _saving = true);
    final api = MisApi.instance;
    final ownerId = _owner?['id'] as int?;
    final ok = _isTeam && !_isEdit
        ? await runAction(
            context,
            () => api.createTeamTask(
              title: _title.text.trim(),
              description: _desc.text.trim(),
              priority: _priority,
              projectCode: _project,
              startDate: _start == null ? null : isoDay(_start!),
              startTime: _start == null || _startT == null ? null : _hhmm(_startT!),
              dueDate: _due == null ? null : isoDay(_due!),
              dueTime: _due == null || _dueT == null ? null : _hhmm(_dueT!),
              estimatedHours: est,
              tags: _tagList,
              members: [
                for (final m in _members)
                  {
                    'userId': (m['user'] as Map)['id'],
                    'part': (m['part'] as TextEditingController).text.trim().isEmpty
                        ? null
                        : (m['part'] as TextEditingController).text.trim(),
                  },
              ],
            ),
            'Team task created — members are told',
          )
        : _isEdit
        ? await runAction(context, () => api.updateTask(widget.task!['id'] as int, {
              'title': _title.text.trim(),
              'description': _desc.text.trim(),
              'priority': _priority,
              'projectCode': _project,
              'startDate': _start == null ? null : isoDay(_start!),
              'startTime': _start == null || _startT == null ? null : _hhmm(_startT!),
              'dueDate': _due == null ? null : isoDay(_due!),
              'dueTime': _due == null || _dueT == null ? null : _hhmm(_dueT!),
              'estimatedHours': est,
              'tags': _tagList,
              if (!_isTeam) 'handoverUserId': _handover?['id'],
              if (!_isTeam && _canAssign && ownerId != null) 'ownerUserId': ownerId,
            }), 'Task updated')
        : await runAction(
            context,
            () => api.createTask(
              title: _title.text.trim(),
              description: _desc.text.trim(),
              priority: _priority,
              projectCode: _project,
              startDate: _start == null ? null : isoDay(_start!),
              startTime: _start == null || _startT == null ? null : _hhmm(_startT!),
              dueDate: _due == null ? null : isoDay(_due!),
              dueTime: _due == null || _dueT == null ? null : _hhmm(_dueT!),
              estimatedHours: est,
              ownerUserId: _canAssign ? ownerId : null,
              handoverUserId: _handover?['id'] as int?,
              tags: _tagList,
            ),
            ownerId != null ? 'Task given to ${_owner!['name']}' : 'Task added — press Start when you begin',
          );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, true);
  }

  Widget _dateTimeRow(String label, DateTime? d, TimeOfDay? t, void Function(DateTime?) setD, void Function(TimeOfDay?) setT) {
    return Row(children: [
      Expanded(
        child: OutlinedButton.icon(
          icon: const Icon(Icons.event_outlined, size: 18),
          label: Text(d == null ? label : fmtDate(isoDay(d))),
          onPressed: () async {
            final now = DateTime.now();
            final first = now.subtract(const Duration(days: 30));
            final picked = await showDatePicker(context: context, firstDate: d != null && d.isBefore(first) ? d : first,
                lastDate: now.add(const Duration(days: 730)), initialDate: d ?? now);
            if (picked != null) setState(() => setD(picked));
          },
        ),
      ),
      const SizedBox(width: 8),
      OutlinedButton.icon(
        icon: const Icon(Icons.schedule_outlined, size: 18),
        label: Text(t == null ? 'Time' : _hhmm(t)),
        onPressed: d == null
            ? null
            : () async {
                final picked = await showTimePicker(context: context, initialTime: t ?? const TimeOfDay(hour: 10, minute: 0));
                if (picked != null) setState(() => setT(picked));
              },
      ),
      if (d != null)
        IconButton(
          tooltip: 'Clear',
          icon: const Icon(Icons.close, size: 18),
          onPressed: () => setState(() { setD(null); setT(null); }),
        ),
    ]);
  }

  /// Project choices: Company, the selected project, and the task's own project.
  List<DropdownMenuItem<String?>> get _projectItems {
    final cur = ApiService.instance.currentProject;
    final seen = <String?>{null};
    final items = <DropdownMenuItem<String?>>[
      const DropdownMenuItem<String?>(value: null, child: Text('Company (no project)')),
    ];
    void add(String? code, String? name) {
      if (code == null || code.isEmpty || !seen.add(code)) return;
      items.add(DropdownMenuItem<String?>(value: code,
          child: Text(name == null || name.isEmpty ? code : '$code : $name', overflow: TextOverflow.ellipsis)));
    }
    add(cur?['projectCode']?.toString(), cur?['projectName']?.toString());
    add(widget.task?['projectCode']?.toString(), widget.task?['projectName']?.toString());
    if (_project != null) add(_project, null);
    return items;
  }

  Future<void> _pickPerson({required bool handover}) async {
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.bgCard,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(14))),
      builder: (_) => PersonPicker(
        title: handover ? 'Handover to' : 'Assign to',
        clearLabel: handover ? 'No one' : 'Myself',
        load: () => MisApi.instance.taskAssignable(_project, purpose: handover ? 'handover' : null),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      final v = picked.isEmpty ? null : picked;
      if (handover) {
        _handover = v;
      } else {
        _owner = v;
      }
    });
  }

  Widget _personTile(String label, String empty, Map<String, dynamic>? who, VoidCallback onTap) => ListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        leading: const Icon(Icons.person_outline_outlined),
        title: Text(label, style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
        subtitle: Text(who == null ? empty : '${who['name']}${who['empCode'] != null ? ' (${who['empCode']})' : ''}',
            style: TextStyle(color: AppColors.textPrimary, fontSize: 15)),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      );

  Widget _membersBox() => Container(
        margin: const EdgeInsets.only(top: 10, bottom: 6),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: teamColor.withValues(alpha: 0.06),
          border: Border.all(color: teamColor.withValues(alpha: 0.3)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.groups_outlined, size: 18, color: teamColor),
            const SizedBox(width: 6),
            Text('Team members (${_members.length})',
                style: const TextStyle(color: teamColor, fontWeight: FontWeight.w700)),
          ]),
          for (final m in _members)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${(m['user'] as Map)['name']}', style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600)),
                    TextField(
                      controller: m['part'] as TextEditingController,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(isDense: true, hintText: 'Their part — what this person does'),
                    ),
                  ]),
                ),
                IconButton(
                  tooltip: 'Remove member',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => setState(() {
                    (m['part'] as TextEditingController).dispose();
                    _members.remove(m);
                  }),
                ),
              ]),
            ),
          const SizedBox(height: 6),
          OutlinedButton.icon(onPressed: _addMember, icon: const Icon(Icons.person_add_alt_outlined), label: const Text('Add member')),
          const SizedBox(height: 4),
          Text('Each member starts and finishes their own part with a note. The task is Done when every part is done.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 11.5)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final dateErr = taskDateError(start: _start, startT: _startT, due: _due, dueT: _dueT);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(_isEdit ? (_isTeam ? 'Edit team task' : 'Edit task') : (_isTeam ? 'New team task' : 'New task'),
              style: TextStyle(color: AppColors.textPrimary, fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          TextField(
            controller: _title,
            autofocus: !_isEdit,
            maxLength: 200,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'What needs to be done?'),
          ),
          TextField(
            controller: _desc,
            minLines: 1,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Details (optional)'),
          ),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'Immediate', label: Text('Immediate'), icon: Icon(Icons.bolt_outlined)),
              ButtonSegment(value: 'Scheduled', label: Text('Scheduled'), icon: Icon(Icons.event_available_outlined)),
            ],
            selected: {_priority},
            onSelectionChanged: (v) => setState(() => _priority = v.first),
          ),
          const SizedBox(height: 4),
          Text(_priority == 'Immediate' ? 'Do it now' : 'Do it on the planned date',
              style: TextStyle(color: AppColors.textMuted, fontSize: 11.5)),
          const SizedBox(height: 8),
          DropdownButtonFormField<String?>(
            initialValue: _project,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Project'),
            items: _projectItems,
            onChanged: (v) => setState(() {
              _project = v;
              // people lists follow the project — pick again
              if (!_isEdit) _owner = null;
              _handover = null;
            }),
          ),
          if (_canAssign && !_isTeam) _personTile('Assign to', 'Myself', _owner, () => _pickPerson(handover: false)),
          if (!_isTeam)
            _personTile('Handover to (who gets the finished work)', 'No one', _handover, () => _pickPerson(handover: true)),
          if (_isTeam && !_isEdit) _membersBox(),
          const SizedBox(height: 4),
          _dateTimeRow('Start date', _start, _startT, (v) => _start = v, (v) => _startT = v),
          const SizedBox(height: 8),
          _dateTimeRow('Due date', _due, _dueT, (v) => _due = v, (v) => _dueT = v),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(dateErr ?? 'Time is optional — no time = end of the day',
                style: TextStyle(color: dateErr != null ? AppColors.accent3 : AppColors.textMuted, fontSize: 11.5)),
          ),
          if (_due == null) const GuideHint(GuideContent.hintNoDueDate),
          TextField(
            controller: _est,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Estimated hours'),
            onChanged: (_) => setState(() {}),
          ),
          if (_est.text.trim().isEmpty) const GuideHint(GuideContent.hintNoEstimate),
          TextField(
            controller: _tags,
            decoration: const InputDecoration(labelText: 'Tags (comma separated)', hintText: 'e.g. billing, site visit'),
          ),
          if (_owner != null && !_isEdit && !_isTeam)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: GuideHint('${_owner!['name']} will get a WhatsApp message about this task.',
                  icon: Icons.chat_outlined),
            ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _saving ? null : _save,
            style: FilledButton.styleFrom(backgroundColor: AppColors.accent, padding: const EdgeInsets.symmetric(vertical: 14)),
            child: _saving
                ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(_isEdit ? 'Save changes' : _isTeam ? 'Create team task' : 'Add task'),
          ),
        ]),
      ),
    );
  }
}

/// Searchable people list. Pops `{}` for the "clear" choice (shown when [clearLabel] is set).
class PersonPicker extends StatefulWidget {
  final String title;
  final String? clearLabel;
  final Future<List<Map<String, dynamic>>> Function() load;
  const PersonPicker({super.key, required this.title, this.clearLabel, required this.load});
  @override
  State<PersonPicker> createState() => _PersonPickerState();
}

class _PersonPickerState extends State<PersonPicker> {
  List<Map<String, dynamic>>? _all;
  String? _error;
  String _q = '';

  @override
  void initState() {
    super.initState();
    widget.load().then((v) {
      if (mounted) setState(() => _all = v);
    }).catchError((e) {
      if (mounted) setState(() => _error = '$e');
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final list = (_all ?? const <Map<String, dynamic>>[])
        .where((u) => q.isEmpty || '${u['name']} ${u['empCode'] ?? ''}'.toLowerCase().contains(q))
        .toList();
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.75,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(widget.title, style: TextStyle(color: AppColors.textPrimary, fontSize: 17, fontWeight: FontWeight.w700)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            autofocus: true,
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search name or code'),
            onChanged: (v) => setState(() => _q = v.trim()),
          ),
        ),
        if (widget.clearLabel != null) ...[
          ListTile(
            leading: const Icon(Icons.person_off_outlined),
            title: Text(widget.clearLabel!),
            onTap: () => Navigator.pop(context, <String, dynamic>{}),
          ),
          const Divider(height: 1),
        ],
        Expanded(
          child: _error != null
              ? Center(child: Text(_error!, style: TextStyle(color: AppColors.textMuted)))
              : _all == null
                  ? const EdoxLoader()
                  : ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (_, i) {
                        final u = list[i];
                        return ListTile(
                          leading: const Icon(Icons.person_outlined),
                          title: Text('${u['name']}'),
                          subtitle: u['empCode'] == null ? null : Text('${u['empCode']}'),
                          onTap: () => Navigator.pop(context, u),
                        );
                      },
                    ),
        ),
      ]),
    );
  }
}

/// One task: work timer + Start / Pause / Resume / Done, the Done lock and reopen flow, comments + history.
class TaskDetailScreen extends StatefulWidget {
  final int id;
  const TaskDetailScreen({super.key, required this.id});
  @override
  State<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends State<TaskDetailScreen> {
  Map<String, dynamic>? _t;
  String? _error;
  bool _busy = false;
  final _comment = TextEditingController();
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _load();
    PendingDone.instance.addListener(_repaint);
    NetworkStatus.instance.backOnline.addListener(_load);
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && _t?['isRunning'] == true) setState(() {});
    });
  }

  void _repaint() { if (mounted) setState(() {}); }

  void _done() => PendingDone.instance.markDone(context, _t!, onSettled: _load);

  @override
  void dispose() {
    _tick?.cancel();
    PendingDone.instance.removeListener(_repaint);
    NetworkStatus.instance.backOnline.removeListener(_load);
    _comment.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final t = await MisApi.instance.task(widget.id);
      if (mounted) setState(() { _t = t; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _run(Future<void> Function() fn, String ok) async {
    setState(() => _busy = true);
    final done = await runAction(context, fn, ok);
    if (!mounted) return;
    setState(() => _busy = false);
    if (done) {
      _load();
      RunningTask.instance.refresh();
    }
  }

  Future<void> _delete() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Delete this task?'),
        content: Text('${_t?['taskCode'] ?? ''} ${_t?['title'] ?? ''}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Delete')),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    final ok = await runAction(context, () => MisApi.instance.deleteTask(widget.id), 'Task deleted');
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      RunningTask.instance.refresh();
      Navigator.pop(context);
    }
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(title: Text(title), content: Text(message), actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('No')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Yes')),
        ]),
      ) ==
      true;

  Future<String?> _ask(String title, String hint, {bool required = true, String? initial}) async {
    final c = TextEditingController(text: initial ?? '');
    final r = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true, maxLines: 3, decoration: InputDecoration(hintText: hint)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              if (required && c.text.trim().isEmpty) return;
              Navigator.pop(d, c.text.trim());
            },
            child: const Text('Send'),
          ),
        ],
      ),
    );
    c.dispose();
    return r;
  }

  @override
  Widget build(BuildContext context) {
    final t = _t;
    const can = AccessControl.misActionsOnMobile;
    final canEdit = can && t?['canEdit'] == true; // false once locked
    final locked = t?['isLocked'] == true;
    final pending = t?['pendingReopen'] as Map?;
    final status = '${t?['status'] ?? ''}';
    final pendingDone = PendingDone.instance.isPending(widget.id);
    final api = MisApi.instance;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: PPAppBar(title: t?['taskCode'] ?? 'Task', subtitle: t?['title'], actions: [
        if (t != null && canEdit && !pendingDone) ...[
          IconButton(
            tooltip: 'Edit task',
            icon: const Icon(Icons.edit_outlined),
            onPressed: _busy ? null : () async {
              if (await showAddTaskSheet(context, task: t)) _load();
            },
          ),
          IconButton(
            tooltip: 'Delete task',
            icon: const Icon(Icons.delete_outline_outlined),
            onPressed: _busy ? null : _delete,
          ),
        ],
      ]),
      body: _error != null
          ? LoadError(_error!, onRetry: _load)
          : t == null
              ? const EdoxLoader()
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
                    SectionCard(
                      title: '${t['title']}',
                      margin: EdgeInsets.zero,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Wrap(spacing: 6, runSpacing: 6, children: [
                          Pill(status, statusColor(status)),
                          Pill('${t['priority']}', priorityColor(t['priority'])),
                          if (t['isOverdue'] == true) Pill('Overdue', statusColor('Cancelled')),
                          if (locked) Pill('Locked', AppColors.textSecondary),
                          if ((t['reopenCount'] ?? 0) > 0) Pill('Reopened ×${t['reopenCount']}', statusColor('Review')),
                        ]),
                        if ((t['description'] ?? '').toString().isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text('${t['description']}', style: TextStyle(color: AppColors.textPrimary)),
                        ],
                        const SizedBox(height: 10),
                        _kv('Start', fmtDateTimeParts(t['startDate'], t['startTime'])),
                        _kv('Due', fmtDateTimeParts(t['dueDate'], t['dueTime'])),
                        _kv('Project', t['projectCode'] ?? 'Company'),
                        if (t['isTeam'] == true)
                          _kv('Created by', t['createdByName'])
                        else ...[
                          _kv('Assigned to', t['ownerName']),
                          _kv('Given by', t['createdByName']),
                          if (t['handoverName'] != null) _kv('Handover to', t['handoverName']),
                        ],
                        if ((t['tags'] as List?)?.isNotEmpty == true) _kv('Tags', (t['tags'] as List).join(', ')),
                        const SizedBox(height: 6),
                      ]),
                    ),
                    const SizedBox(height: 8),
                    if (t['isTeam'] == true)
                      TeamTaskPanel(
                        task: t,
                        busy: _busy,
                        run: _run,
                        ask: (title, hint, {initial}) => _ask(title, hint, required: false, initial: initial),
                        confirm: _confirm,
                      ),
                    // ── work time ──
                    if (t['isTeam'] != true) _panel('Work time', [
                      TaskTimerText(t, size: 15),
                      const SizedBox(height: 6),
                      _kv('Started', t['startedAt'] == null ? 'Not started' : fmtDateTime(t['startedAt'])),
                      _kv('Finished', t['completedAt'] == null ? '—' : fmtDateTime(t['completedAt'])),
                      _kv('Estimate', t['estimatedHours'] == null ? '—' : '${t['estimatedHours']} h'),
                      if (pendingDone)
                        const GuideHint('Marked Done. Tap Undo in the message below within 5 seconds to keep working.',
                            icon: Icons.check_circle_outline_outlined),
                      if (!locked && !pendingDone) ...[
                        const SizedBox(height: 8),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          if (status == 'To Do' && can && t['canStart'] == true)
                            FilledButton.icon(
                              onPressed: _busy ? null : () => _run(() => api.startTask(widget.id), 'Started — time is being measured'),
                              style: FilledButton.styleFrom(backgroundColor: AppColors.accent),
                              icon: const Icon(Icons.play_arrow), label: const Text('Start')),
                          if (status == 'In Progress' && canEdit) ...[
                            FilledButton.icon(
                              onPressed: _busy ? null : _done,
                              style: FilledButton.styleFrom(backgroundColor: AppColors.accent),
                              icon: const Icon(Icons.check_circle), label: const Text('Done')),
                            OutlinedButton.icon(
                              onPressed: _busy ? null : () => _run(() => api.setTaskStatus(widget.id, 'On Hold'), 'Paused'),
                              icon: const Icon(Icons.pause_outlined), label: const Text('Pause')),
                          ],
                          if (status == 'On Hold' && canEdit) ...[
                            FilledButton.icon(
                              onPressed: _busy ? null : () => _run(() => api.startTask(widget.id), 'Resumed'),
                              style: FilledButton.styleFrom(backgroundColor: AppColors.accent),
                              icon: const Icon(Icons.play_arrow), label: const Text('Resume')),
                            OutlinedButton.icon(
                              onPressed: _busy ? null : _done,
                              icon: const Icon(Icons.check_circle_outline_outlined), label: const Text('Done')),
                          ],
                          if (status == 'Cancelled' && canEdit)
                            OutlinedButton.icon(
                              onPressed: _busy ? null : () => _run(() => api.setTaskStatus(widget.id, 'To Do'), 'Restored'),
                              icon: const Icon(Icons.restore_outlined), label: const Text('Restore')),
                        ]),
                        if (status == 'To Do')
                          GuideHint(t['canStart'] == true ? GuideContent.hintStartFirst : GuideContent.hintCannotStart),
                        if (status != 'To Do' && !canEdit) const GuideHint(GuideContent.hintCannotEdit),
                        if (t['estimatedHours'] == null && canEdit) const GuideHint(GuideContent.hintNoEstimate),
                      ],
                    ]),
                    // ── lock + reopen ──
                    if (locked) ...[
                      const SizedBox(height: 8),
                      _panel('Locked', [
                        Text(GuideContent.hintLocked, style: TextStyle(color: AppColors.textPrimary)),
                        if (pending != null) ...[
                          const SizedBox(height: 8),
                          Text('Reopen requested by ${pending['requestedByName']}, ${fmtDateTime(pending['createdAt'])}',
                              style: TextStyle(color: statusColor('On Hold'), fontWeight: FontWeight.w600)),
                          Text('“${pending['reason']}”', style: TextStyle(color: AppColors.textSecondary)),
                        ],
                        const SizedBox(height: 8),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          if (can && t['canRequestReopen'] == true)
                            OutlinedButton.icon(
                              onPressed: _busy ? null : () async {
                                final reason = await _ask('Request reopen', 'Why must it be reopened?');
                                if (reason != null) _run(() => api.requestReopen(widget.id, reason), 'Request sent to a higher level');
                              },
                              icon: const Icon(Icons.lock_open_outlined), label: const Text('Request reopen')),
                          if (can && t['canDecideReopen'] == true && pending != null) ...[
                            FilledButton.icon(
                              onPressed: _busy ? null : () => _run(() => api.decideReopen(pending['id'] as int, true), 'Reopened'),
                              style: FilledButton.styleFrom(backgroundColor: AppColors.accent),
                              icon: const Icon(Icons.thumb_up_alt_outlined), label: const Text('Approve')),
                            OutlinedButton.icon(
                              onPressed: _busy ? null : () async {
                                final note = await _ask('Reject request', 'Reason');
                                if (note != null) _run(() => api.decideReopen(pending['id'] as int, false, note: note), 'Request rejected');
                              },
                              icon: const Icon(Icons.thumb_down_alt_outlined), label: const Text('Reject')),
                          ],
                          if (can && t['canReopen'] == true && pending == null)
                            OutlinedButton.icon(
                              onPressed: _busy ? null : () async {
                                final note = await _ask('Reopen task', 'Note (optional)', required: false);
                                if (note != null) _run(() => api.reopenTask(widget.id, note: note), 'Reopened');
                              },
                              icon: const Icon(Icons.lock_open_outlined), label: const Text('Reopen')),
                        ]),
                      ]),
                    ],
                    const SizedBox(height: 8),
                    _panel(t['isTeam'] == true ? 'Who did what' : 'Activity', [
                    if (!locked)
                      Row(children: [
                        Expanded(child: TextField(controller: _comment, decoration: const InputDecoration(hintText: 'Write a comment…'))),
                        IconButton(
                          icon: Icon(Icons.send, color: AppColors.accent),
                          onPressed: () async {
                            final text = _comment.text.trim();
                            if (text.isEmpty) return;
                            if (await runAction(context, () => api.commentTask(widget.id, text), 'Comment added')) {
                              _comment.clear();
                              _load();
                            }
                          },
                        ),
                      ]),
                    const SizedBox(height: 8),
                    // team chain reads oldest → newest; plain tasks keep newest first
                    if ((t['activity'] as List? ?? const []) case final l when l.isNotEmpty)
                      Padding(padding: const EdgeInsets.only(top: 8), child: activityTimeline(t['isTeam'] == true ? l.reversed.toList() : l)),
                    ]),
                  ]),
                ),
    );
  }

  Widget _panel(String title, List<Widget> children) => SectionCard(
        title: title,
        margin: EdgeInsets.zero,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
      );

  Widget _kv(String k, dynamic v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          SizedBox(width: 90, child: Text(k, style: TextStyle(color: AppColors.textMuted, fontSize: 13))),
          Expanded(child: Text('${v ?? '—'}', style: TextStyle(color: AppColors.textPrimary, fontSize: 13))),
        ]),
      );
}

/// Reopen requests waiting for me (I am a higher level for those tasks).
class ReopenRequestsScreen extends StatefulWidget {
  const ReopenRequestsScreen({super.key});
  @override
  State<ReopenRequestsScreen> createState() => _ReopenRequestsScreenState();
}

class _ReopenRequestsScreenState extends State<ReopenRequestsScreen> {
  List<Map<String, dynamic>>? _rows;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await MisApi.instance.reopenRequests();
      if (mounted) setState(() { _rows = r; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _decide(Map<String, dynamic> r, bool approve) async {
    String? note;
    if (!approve) {
      final c = TextEditingController();
      note = await showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Reject request'),
          content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(hintText: 'Reason')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
            TextButton(onPressed: () => c.text.trim().isEmpty ? null : Navigator.pop(d, c.text.trim()), child: const Text('Reject')),
          ],
        ),
      );
      c.dispose();
      if (note == null) return;
    }
    if (!mounted) return;
    if (await runAction(context, () => MisApi.instance.decideReopen(r['id'] as int, approve, note: note),
        approve ? '${r['taskCode']} reopened' : 'Request rejected')) {
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: const PPAppBar(title: 'Reopen requests', subtitle: 'Waiting for your decision'),
      body: _error != null
          ? LoadError(_error!, onRetry: _load)
          : rows == null
              ? const EdoxLoader()
              : rows.isEmpty
                  ? const EmptyState(icon: Icons.verified_outlined, title: 'Nothing waiting for you')
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.only(bottom: 24),
                        itemCount: rows.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final r = rows[i];
                          return SectionCard(
                            title: '${r['taskCode']}, ${r['taskTitle']}',
                            margin: EdgeInsets.zero,
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${r['requestedByName']} asks: “${r['reason']}”', style: TextStyle(color: AppColors.textPrimary)),
                              Text(fmtDateTime(r['createdAt']), style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
                              const SizedBox(height: 8),
                              Row(children: [
                                FilledButton.icon(
                                  onPressed: () => _decide(r, true),
                                  style: FilledButton.styleFrom(backgroundColor: AppColors.accent),
                                  icon: const Icon(Icons.thumb_up_alt_outlined), label: const Text('Approve')),
                                const SizedBox(width: 8),
                                OutlinedButton.icon(onPressed: () => _decide(r, false),
                                    icon: const Icon(Icons.thumb_down_alt_outlined), label: const Text('Reject')),
                              ]),
                              const SizedBox(height: 6),
                            ]),
                          );
                        },
                      ),
                    ),
    );
  }
}

TimelineEntry _activity(Map<String, dynamic> a) {
  final text = _actText(a), who = '${a['userName'] ?? 'System'}';
  return TimelineEntry(
    text.isEmpty ? who : '${text[0].toUpperCase()}${text.substring(1)}',
    by: who, at: DateTime.tryParse('${a['createdAt'] ?? ''}')?.toLocal(), note: a['comment'] == null ? null : '${a['comment']}',
    kind: switch (a['action']) {
      'COMMENT' => FlowKind.comment,
      'PART_STARTED' || 'STARTED' => FlowKind.started,
      'PART_DONE' || 'CLOSED' => FlowKind.approved,
      'PART_SENT_BACK' || 'REJECTED' => FlowKind.sentBack,
      'RETURNED' => FlowKind.submitted,
      'MEMBER_ADDED' || 'ASSIGNED' => FlowKind.assigned,
      'HANDOFF' => FlowKind.handedOn,
      'CREATED' => FlowKind.created,
      'REOPEN_REQUESTED' => FlowKind.requested,
      'REOPEN_REJECTED' => FlowKind.declined,
      'REOPENED' || 'STATUS' => FlowKind.changed,
      _ => FlowKind.edited,
    },
  );
}

String _actText(Map<String, dynamic> a) => teamActionText(a) ?? switch (a['action']) {
      'STATUS' => '${a['oldValue'] ?? ''} → ${a['newValue'] ?? ''}',
      'ASSIGNED' => 'assigned ${a['newValue'] ?? ''}',
      'HANDOFF' => 'handed off to ${a['newValue'] ?? ''}',
      'RETURNED' => 'returned for review',
      'REJECTED' => 'sent back to ${a['newValue'] ?? ''}',
      'CLOSED' => 'closed it',
      'STARTED' => 'pressed Start',
      'COMMENT' => 'commented',
      'CREATED' => 'created it',
      'REOPEN_REQUESTED' => 'asked to reopen it',
      'REOPENED' => 'reopened it',
      'REOPEN_REJECTED' => 'rejected the reopen request',
      _ => '${a['action']}'.toLowerCase(),
    };

/// Shared with the follow-up screens.
Widget activityTimeline(List<dynamic> list) => Timeline([for (final a in list) _activity(Map<String, dynamic>.from(a as Map))]);
