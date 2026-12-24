import 'package:flutter/material.dart';
import '../../config/access_control.dart';
import '../../services/mis_api.dart';
import '../../theme/app_theme.dart';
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
      actionLabel: AccessControl.misActionsOnMobile ? '+ Add To-Do' : 'Refresh',
      onAction: AccessControl.misActionsOnMobile ? _addTask : _load,
      child: Row(children: [
        _tile(Icons.task_alt_rounded, 'To-Do', open == null ? '—' : '$open',
            toDecide > 0 ? '$toDecide to decide' : overdue > 0 ? '$overdue overdue' : 'open',
            toDecide > 0 ? statusColor('On Hold') : overdue > 0 ? statusColor('Rejected') : null,
            () => _open(const MyTasksScreen())),
        _tile(Icons.swap_horiz_rounded, 'Follow-ups', waiting == null ? '—' : '$waiting',
            review > 0 ? '$review to review' : 'with me', review > 0 ? statusColor('Review') : null,
            () => _open(FollowupsScreen(initialTab: review > 0 && (waiting ?? 0) == 0 ? 1 : 0))),
        _tile(Icons.view_kanban_outlined, 'Sprint', _sprintTasks == null ? '—' : '$_sprintTasks', 'my tasks', null,
            () => _open(const SprintBoardScreen())),
        _tile(Icons.insights_rounded, 'Score', score == null ? '—' : (score as num).toStringAsFixed(0),
            grade?.toString() ?? 'this month', grade == null ? null : gradeColor('$grade'),
            () => _open(const MyPerformanceScreen())),
      ]),
    );
  }

  Widget _tile(IconData icon, String label, String value, String sub, Color? subColor, VoidCallback onTap) => Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            child: Column(children: [
              Container(
                width: 40, height: 40,
                decoration: BoxDecoration(color: AppColors.accent.withValues(alpha: 0.10), shape: BoxShape.circle),
                child: Icon(icon, color: AppColors.accent, size: 21),
              ),
              const SizedBox(height: 6),
              Text(value, style: TextStyle(color: AppColors.textPrimary, fontSize: 18, fontWeight: FontWeight.w800)),
              Text(label, style: TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600)),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: subColor ?? AppColors.textMuted, fontSize: 11, fontWeight: subColor != null ? FontWeight.w700 : FontWeight.w400)),
            ]),
          ),
        ),
      );
}
