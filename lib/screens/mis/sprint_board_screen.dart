import 'package:flutter/material.dart';
import '../../config/access_control.dart';
import '../../services/api_service.dart';
import '../../services/mis_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/pp_widgets.dart';
import 'mis_common.dart';

/// Sprint taskboard on the phone (MIS → Boards, same data as the web Taskboard).
/// One card per Activity / Snag in the open sprint, its tasks grouped by state.
/// There is no drag on a phone: tap a task → "Move to" + remaining hours.
/// Defaults to *my* tasks; the server still checks every permission.
const boardColumns = ['To Do', 'In Progress', 'On Hold', 'Done'];
const _pointTypes = ['PBI', 'Bug'];

/// Construction names shown to users; the keys are what the server stores
/// (keep in step with TYPE_LABEL on the web and WI_LABEL on the server).
const typeLabels = {'Epic': 'Phase', 'Feature': 'Work Package', 'PBI': 'Activity', 'Bug': 'Snag', 'Task': 'Task'};
String typeLabel(String? t) => typeLabels[t] ?? t ?? '';

Color typeColor(String? t) => switch (t) {
      'Epic' => const Color(0xFFC2410C),
      'Feature' => const Color(0xFF6D28D9),
      'Bug' => const Color(0xFFB91C1C),
      'Task' => const Color(0xFFB45309),
      _ => const Color(0xFF0369A1), // PBI
    };

/// Flatten the tree into rows (depth-first).
List<Map<String, dynamic>> flattenTree(List<Map<String, dynamic>> nodes) {
  final out = <Map<String, dynamic>>[];
  void walk(List list) {
    for (final n in list) {
      final m = Map<String, dynamic>.from(n as Map);
      out.add(m);
      walk((m['children'] as List?) ?? const []);
    }
  }
  walk(nodes);
  return out;
}

/// Lanes for one sprint: PBIs/Bugs in the sprint (or parents of its tasks) + "Other tasks".
/// Returns [(parent or null, tasks)] — tasks filtered by [ownerId] when given.
List<(Map<String, dynamic>?, List<Map<String, dynamic>>)> buildLanes(
    List<Map<String, dynamic>> rows, int sprintId, {int? ownerId}) {
  final tasks = rows.where((r) => r['workItemType'] == 'Task' && r['sprintId'] == sprintId && r['state'] != 'Cancelled').toList();
  final parentIds = {for (final t in tasks) t['parentId']};
  final parents = rows
      .where((r) => _pointTypes.contains(r['workItemType']) && (r['sprintId'] == sprintId || parentIds.contains(r['id'])))
      .toList();
  final shown = ownerId == null ? tasks : tasks.where((t) => t['ownerUserId'] == ownerId).toList();
  final ids = {for (final p in parents) p['id']};
  final lanes = <(Map<String, dynamic>?, List<Map<String, dynamic>>)>[
    for (final p in parents) (p, shown.where((t) => t['parentId'] == p['id']).toList()),
    (null, shown.where((t) => !ids.contains(t['parentId'])).toList()),
  ];
  // with "mine only", hide lanes that have nothing of mine
  return lanes.where((l) => ownerId == null ? (l.$1 != null || l.$2.isNotEmpty) : l.$2.isNotEmpty).toList();
}

double remainingOf(Iterable<Map<String, dynamic>> tasks) => tasks
    .where((t) => t['state'] != 'Done')
    .fold(0.0, (a, t) => a + ((t['remainingHours'] as num?)?.toDouble() ?? 0));

String hrs(double h) => '${h % 1 == 0 ? h.toStringAsFixed(0) : h.toStringAsFixed(1)} h';

class SprintBoardScreen extends StatefulWidget {
  const SprintBoardScreen({super.key});
  @override
  State<SprintBoardScreen> createState() => _SprintBoardScreenState();
}

class _SprintBoardScreenState extends State<SprintBoardScreen> {
  final _api = MisApi.instance;
  List<Map<String, dynamic>> _sprints = [];
  Map<String, dynamic>? _sprint;
  List<Map<String, dynamic>> _rows = [];
  bool _mine = true, _loading = true;
  String? _error;

  /// Central: every project I work in, planned into the shared (company) weekly sprints.
  static const _project = 'all';
  int? get _me => (ApiService.instance.currentUser?['id'] as num?)?.toInt();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool keepSprint = true}) async {
    setState(() { _loading = true; _error = null; });
    try {
      final sprints = await _api.openSprints(_project);
      Map<String, dynamic>? pick;
      if (keepSprint && _sprint != null) {
        pick = sprints.where((s) => s['id'] == _sprint!['id']).firstOrNull;
      }
      pick ??= sprints.firstOrNull;
      final rows = pick == null ? <Map<String, dynamic>>[] : flattenTree(await _api.sprintTree(_project, (pick['id'] as num).toInt()));
      if (!mounted) return;
      setState(() { _sprints = sprints; _sprint = pick; _rows = rows; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _error = e.message; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = '$e'; _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _sprint;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: PPAppBar(title: 'Sprint Board', subtitle: s == null ? 'All my projects' : '${s['name']} · ${s['status']}'),
      body: _error != null
          ? LoadError(_error!, onRetry: _load)
          : _loading && _sprints.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : s == null
                  ? EmptyState(
                      icon: Icons.view_kanban_outlined,
                      title: 'No open sprint',
                      message: 'There is no active or planned shared sprint. Sprints are planned on the web (MIS → Boards).',
                      action: OutlinedButton(onPressed: _load, child: const Text('Refresh')))
                  : RefreshIndicator(onRefresh: _load, child: _board(s)),
    );
  }

  Widget _board(Map<String, dynamic> s) {
    final sid = (s['id'] as num).toInt();
    final lanes = buildLanes(_rows, sid, ownerId: _mine ? _me : null);
    final all = [for (final l in lanes) ...l.$2];
    final done = all.where((t) => t['state'] == 'Done').length;
    return ListView(padding: const EdgeInsets.fromLTRB(12, 8, 12, 24), children: [
      Row(children: [
        if (_sprints.length > 1)
          Expanded(
            child: DropdownButton<int>(
              isExpanded: true,
              value: sid,
              items: [for (final x in _sprints) DropdownMenuItem(value: (x['id'] as num).toInt(), child: Text('${x['name']} · ${x['status']}', overflow: TextOverflow.ellipsis))],
              onChanged: (v) {
                setState(() => _sprint = _sprints.firstWhere((x) => x['id'] == v));
                _load();
              },
            ),
          )
        else
          const Spacer(),
        const SizedBox(width: 8),
        FilterChip(label: const Text('Mine only'), selected: _mine, onSelected: (v) => setState(() => _mine = v)),
      ]),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Text('${hrs(remainingOf(all))} left · $done of ${all.length} task(s) done${_mine ? ' (mine)' : ''}',
            style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
      ),
      if (lanes.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 40),
          child: Text(_mine ? 'You have no tasks in this sprint.' : 'No tasks in this sprint yet.',
              textAlign: TextAlign.center, style: TextStyle(color: AppColors.textMuted)),
        ),
      for (final l in lanes) _lane(l.$1, l.$2),
    ]);
  }

  Widget _lane(Map<String, dynamic>? p, List<Map<String, dynamic>> tasks) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (p != null) ...[
            Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Pill(typeLabel('${p['workItemType']}'), typeColor('${p['workItemType']}')),
              Text('${p['taskCode']}', style: TextStyle(color: AppColors.textMuted, fontSize: 11, fontWeight: FontWeight.w600)),
              Text('${p['projectCode'] ?? 'Company'}', style: TextStyle(color: AppColors.textSecondary, fontSize: 11, fontWeight: FontWeight.w700)),
              if (p['storyPoints'] != null) Text('${p['storyPoints']} pt', style: TextStyle(color: AppColors.textSecondary, fontSize: 11)),
              Pill('${p['state']}', statusColor('${p['state']}')),
              if (p['isBlocked'] == true) Pill('Blocked', statusColor('Rejected')),
            ]),
            const SizedBox(height: 4),
            Text('${p['title']}', style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
          ] else
            Text('Other tasks', style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w700)),
          Text('${hrs(remainingOf(tasks))} left', style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
          const SizedBox(height: 6),
          if (tasks.isEmpty) Text('No tasks', style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
          for (final col in boardColumns)
            for (final t in tasks.where((t) => t['state'] == col)) _taskRow(t),
        ]),
      ),
    );
  }

  Widget _taskRow(Map<String, dynamic> t) => InkWell(
        onTap: () => _openTask(t),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Container(width: 3, height: 30, color: statusColor('${t['state']}')),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${t['title']}', maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.textPrimary, fontSize: 13,
                        decoration: t['state'] == 'Done' ? TextDecoration.lineThrough : null)),
                Text('${t['taskCode']} · ${t['ownerName'] ?? ''}', style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
              ]),
            ),
            if (t['isRunning'] == true) Icon(Icons.timer_outlined, size: 15, color: statusColor('In Progress')),
            const SizedBox(width: 6),
            Pill('${t['state']}', statusColor('${t['state']}')),
            const SizedBox(width: 6),
            SizedBox(
              width: 42,
              child: Text(t['remainingHours'] == null ? '' : hrs((t['remainingHours'] as num).toDouble()),
                  textAlign: TextAlign.right, style: TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
      );

  Future<void> _openTask(Map<String, dynamic> t) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => TaskMoveSheet(task: t),
    );
    if (changed == true) _load();
  }
}

/// Bottom sheet: move a sprint task to another state and update its remaining hours.
class TaskMoveSheet extends StatefulWidget {
  final Map<String, dynamic> task;
  const TaskMoveSheet({super.key, required this.task});
  @override
  State<TaskMoveSheet> createState() => _TaskMoveSheetState();
}

class _TaskMoveSheetState extends State<TaskMoveSheet> {
  late final TextEditingController _rem =
      TextEditingController(text: widget.task['remainingHours'] == null ? '' : '${widget.task['remainingHours']}');
  bool _busy = false;

  bool get _canAct => AccessControl.misActionsOnMobile && widget.task['canEdit'] == true && widget.task['state'] != 'Done';

  @override
  void dispose() {
    _rem.dispose();
    super.dispose();
  }

  Future<void> _do(Future<void> Function() fn, String ok) async {
    setState(() => _busy = true);
    final good = await runAction(context, fn, ok);
    if (!mounted) return;
    setState(() => _busy = false);
    if (good) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.task;
    final id = (t['id'] as num).toInt();
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${t['taskCode']}', style: TextStyle(color: AppColors.textMuted, fontSize: 12, fontWeight: FontWeight.w600)),
        Text('${t['title']}', style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        TaskTimerText(t),
        const SizedBox(height: 14),
        if (!_canAct)
          Text(t['state'] == 'Done' ? 'This task is Done and locked.' : 'You can view this task but not change it here.',
              style: TextStyle(color: AppColors.textSecondary))
        else ...[
          Text('Move to', style: TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in boardColumns)
              ChoiceChip(
                label: Text(c),
                selected: t['state'] == c,
                onSelected: _busy || t['state'] == c
                    ? null
                    : (_) => _do(() => MisApi.instance.setWorkItemState(id, c), '${t['taskCode']} → $c'),
              ),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _rem,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Remaining hours', isDense: true),
              ),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: _busy
                  ? null
                  : () {
                      final v = _rem.text.trim().isEmpty ? null : double.tryParse(_rem.text.trim());
                      if (_rem.text.trim().isNotEmpty && (v == null || v < 0)) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter 0 or more hours')));
                        return;
                      }
                      _do(() => MisApi.instance.updateWorkItem(id, {'remainingHours': v}), 'Remaining work saved');
                    },
              child: const Text('Save'),
            ),
          ]),
          const SizedBox(height: 6),
          Text('Start (In Progress) runs the work clock; Done locks the task.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
        ],
      ]),
    );
  }
}
