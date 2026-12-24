import 'dart:async';

import 'package:flutter/material.dart';
import '../../services/call_service.dart' show appNavigatorKey;
import '../../services/mis_api.dart';
import '../../services/task_actions.dart';
import '../../theme/app_theme.dart';
import 'mis_common.dart';
import 'my_tasks_screen.dart';

/// Sticky strip at the bottom of every screen while one of my Self Tasks has
/// its clock running, with Pause and Done. People forget to stop the clock,
/// and that costs them "Time vs estimate" points.
/// Wraps the whole app (MaterialApp.builder); hidden while the keyboard is up.
class RunningTaskBar extends StatelessWidget {
  final Widget child;
  const RunningTaskBar({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: RunningTask.instance,
      builder: (context, _) {
        final t = RunningTask.instance.task;
        final keyboard = MediaQuery.of(context).viewInsets.bottom > 0;
        if (t == null || keyboard) return child;
        return Column(children: [
          Expanded(child: MediaQuery.removePadding(context: context, removeBottom: true, child: child)),
          _Bar(task: t),
        ]);
      },
    );
  }
}

class _Bar extends StatefulWidget {
  final Map<String, dynamic> task;
  const _Bar({required this.task});
  @override
  State<_Bar> createState() => _BarState();
}

class _BarState extends State<_Bar> {
  Timer? _tick;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 20), (_) { if (mounted) setState(() {}); });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _pause() async {
    setState(() => _busy = true);
    final ok = await runAction(context, () => MisApi.instance.setTaskStatus(widget.task['id'] as int, 'On Hold'),
        'Paused — clock stopped');
    if (ok) RunningTask.instance.clear();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.task;
    final est = (t['estimatedHours'] as num?)?.toDouble();
    final sec = liveSeconds(t);
    final over = est != null && est > 0 && sec > est * 3600;
    return Material(
      color: AppColors.bgCard,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: InkWell(
          onTap: () => appNavigatorKey.currentState
              ?.push(MaterialPageRoute(builder: (_) => TaskDetailScreen(id: t['id'] as int))),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: statusColor('In Progress'), width: 2))),
            child: Row(children: [
              Icon(Icons.timer_rounded, color: over ? statusColor('Rejected') : statusColor('In Progress'), size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text('${t['title']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 13)),
                  TaskTimerText(t),
                ]),
              ),
              IconButton(
                tooltip: 'Pause',
                onPressed: _busy ? null : _pause,
                icon: Icon(Icons.pause_circle_outline_rounded, color: AppColors.textSecondary, size: 28),
              ),
              IconButton(
                tooltip: 'Done',
                onPressed: _busy ? null : () => PendingDone.instance.markDone(context, t),
                icon: Icon(Icons.check_circle_rounded, color: statusColor('Done'), size: 28),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
