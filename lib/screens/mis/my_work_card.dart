import 'package:flutter/material.dart';
import '../../config/access_control.dart';
import '../../services/mis_api.dart';
import '../../theme/app_theme.dart';
import '../../widgets/bridge_art.dart';
import '../../widgets/pp_widgets.dart';
import 'followups_screen.dart';
import 'mis_common.dart';
import 'my_tasks_screen.dart';
import 'performance_screen.dart';
import 'sprint_board_screen.dart';

/// "My Work" card for Home and Profile: open tasks, follow-ups waiting on me,
/// reviews, my open sprint tasks (MIS Boards) and this month's score. Each tile opens its screen.
/// Fails quietly (shows dashes) so Home never breaks if MIS is unavailable.
class MyWorkCard extends StatefulWidget {
  const MyWorkCard({super.key});
  @override
  State<MyWorkCard> createState() => _MyWorkCardState();
}

class _MyWorkCardState extends State<MyWorkCard> {
  Map<String, dynamic>? _tasks, _fu, _score;
  int? _sprintTasks;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = MisApi.instance;
    final r = await Future.wait([
      api.taskStats().catchError((_) => <String, dynamic>{}),
      api.followupStats().catchError((_) => <String, dynamic>{}),
      api.myScore().catchError((_) => <String, dynamic>{}),
    ]);
    final sprint = await api.mySprintTaskCount().then<int?>((n) => n).catchError((_) => null);
    if (mounted) setState(() { _tasks = r[0]; _fu = r[1]; _score = r[2]; _sprintTasks = sprint; });
  }

  Future<void> _addTask() async {
    if (!await showAddTaskSheet(context) || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: const Text('Added to your To-Do'),
      behavior: SnackBarBehavior.floating,
      action: SnackBarAction(label: 'Open', onPressed: () => _open(const MyTasksScreen())),
    ));
    _load();
  }

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final open = _tasks?['open'];
    final overdue = (_tasks?['overdue'] ?? 0) as num;
    final toDecide = (_tasks?['reopenToDecide'] ?? 0) as num;
    final waiting = _fu?['waitingOnMe'];
    final review = (_fu?['toReview'] ?? 0) as num;
    final score = _score?['score'];
    final grade = _score?['grade'];
    return SectionCard(
      title: 'My Work',
      actionLabel: AccessControl.misActionsOnMobile ? 'Add To-Do' : 'Refresh',
      onAction: AccessControl.misActionsOnMobile ? _addTask : _load,
      padding: const EdgeInsets.only(bottom: 4),
      child: IntrinsicHeight(child: Row(children: [
        _tile(Icons.task_alt_outlined, 'To-Do', open == null ? '—' : '$open',
            toDecide > 0 ? '$toDecide to decide' : overdue > 0 ? '$overdue overdue' : 'open',
            toDecide > 0 ? statusColor('On Hold') : overdue > 0 ? statusColor('Rejected') : null,
            () => _open(const MyTasksScreen())),
        _tile(Icons.swap_horiz_outlined, 'Follow-ups', waiting == null ? '—' : '$waiting',
            review > 0 ? '$review to review' : 'with me', review > 0 ? statusColor('Review') : null,
            () => _open(FollowupsScreen(initialTab: review > 0 && (waiting ?? 0) == 0 ? 1 : 0))),
        _tile(Icons.view_kanban_outlined, 'Sprint', _sprintTasks == null ? '—' : '$_sprintTasks', 'my tasks', null,
            () => _open(const SprintBoardScreen())),
        _tile(Icons.insights_outlined, 'Score', score == null ? '—' : (score as num).toStringAsFixed(0),
            grade?.toString() ?? 'this month', grade == null ? null : gradeColor('$grade'),
            () => _open(const MyPerformanceScreen())),
      ])),
    );
  }

  Widget _tile(IconData icon, String label, String value, String sub, Color? subColor, VoidCallback onTap) => Expanded(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 4, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              num.tryParse(value) == null ? Text(value, style: AppText.hero.copyWith(fontSize: 26)) : CountUp(num.parse(value), style: AppText.hero.copyWith(fontSize: 26)),
              const SizedBox(height: 3),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.sub.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w500)),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: AppText.meta.copyWith(color: subColor, fontWeight: subColor != null ? FontWeight.w600 : null)),
            ]),
          ),
        ),
      );
}
