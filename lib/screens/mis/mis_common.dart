import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';

/// Shared bits for the MIS screens (same meanings as the web app).

const taskStatuses = ['To Do', 'In Progress', 'On Hold', 'Done', 'Cancelled'];
const openStatuses = ['To Do', 'In Progress', 'On Hold'];
/// Follow-up priorities.
const priorities = ['Low', 'Medium', 'High', 'Critical'];

/// Self Task priorities — the server accepts ONLY these two (misTask.py
/// TASK_PRIORITIES). Immediate = do now; Scheduled = do on its planned date.
const taskPriorities = ['Immediate', 'Scheduled'];
const defaultTaskPriority = 'Scheduled';

/// Lighter on the dark theme, so the words stay readable.
Color _ink(Color c) => AppColors.palette.isDark ? Color.lerp(c, Colors.white, 0.5)! : c;

/// State colours (text is always shown too — never colour alone).
Color statusColor(String? s) => _ink(switch (s) {
      'In Progress' => const Color(0xFF2563EB),
      'On Hold' => const Color(0xFFB45309),
      'Done' => const Color(0xFF047857),
      'Cancelled' || 'Rejected' => const Color(0xFFB91C1C),
      'Review' => const Color(0xFF6D28D9),
      'Pending' => const Color(0xFFB45309),
      _ => const Color(0xFF4B5563),
    });

/// Team tasks (indigo, like the web).
const teamColor = Color(0xFF4F46E5);

/// A member's part of a team task: Pending → In Progress → Done (Closed = closed early by the creator).
Color partColor(String? s) => switch (s) {
      'In Progress' => statusColor('In Progress'),
      'Done' => statusColor('Done'),
      _ => AppColors.textMuted,
    };

Color priorityColor(String? p) => _ink(switch (p) {
      'Critical' || 'Immediate' => const Color(0xFFB91C1C),
      'Scheduled' => const Color(0xFF0369A1),
      'High' => const Color(0xFFC2410C),
      'Medium' => const Color(0xFF0369A1),
      _ => const Color(0xFF6B7280),
    });

Color gradeColor(String? g) => _ink(switch (g) {
      'Excellent' => const Color(0xFF047857),
      'Good' => const Color(0xFF1D4ED8),
      'Average' => const Color(0xFFB45309),
      'Needs Improvement' => const Color(0xFFB91C1C),
      _ => const Color(0xFF6B7280),
    });

class Pill extends StatelessWidget {
  final String text;
  final Color color;
  const Pill(this.text, this.color, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          border: Border.all(color: color.withValues(alpha: 0.35)),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
      );
}

String fmtDate(dynamic iso) {
  if (iso == null || '$iso'.isEmpty) return '—';
  final d = DateTime.tryParse('$iso');
  return d == null ? '$iso' : DateFormat('dd-MM-yyyy').format(d);
}

String fmtDateTime(dynamic iso) {
  if (iso == null || '$iso'.isEmpty) return '';
  final d = DateTime.tryParse('$iso');
  return d == null ? '$iso' : DateFormat('dd MMM, hh:mm a').format(d.toLocal());
}

String isoDay(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

/// Run an action, show the result as a snackbar. Returns true on success.
Future<bool> runAction(BuildContext context, Future<void> Function() fn, String ok) async {
  final m = ScaffoldMessenger.of(context);
  try {
    await fn();
    m.showSnackBar(SnackBar(content: Text(ok), behavior: SnackBarBehavior.floating));
    return true;
  } on ApiException catch (e) {
    m.showSnackBar(SnackBar(content: Text(e.message), behavior: SnackBarBehavior.floating, backgroundColor: AppColors.accent3));
    return false;
  } catch (e) {
    m.showSnackBar(SnackBar(content: Text('$e'), behavior: SnackBarBehavior.floating, backgroundColor: AppColors.accent3));
    return false;
  }
}

/// Error / retry block for a failed load.
class LoadError extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const LoadError(this.message, {super.key, required this.onRetry});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off_outlined, size: 40, color: AppColors.textMuted),
            const SizedBox(height: 10),
            Text(message, textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
          ]),
        ),
      );
}

/// 0–100 bar with the number beside it.
class ScoreBar extends StatelessWidget {
  final num? value;
  const ScoreBar(this.value, {super.key});
  @override
  Widget build(BuildContext context) {
    if (value == null) return Text('—', style: TextStyle(color: AppColors.textMuted));
    final v = value!.clamp(0, 100).toDouble();
    return Row(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(
        width: 90,
        height: 7,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(value: v / 100, backgroundColor: AppColors.divider, color: AppColors.accent),
        ),
      ),
      const SizedBox(width: 8),
      SizedBox(
        width: 28,
        child: Text(v.toStringAsFixed(0), textAlign: TextAlign.right,
            style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700, fontSize: 13)),
      ),
    ]);
  }
}

// ── work timer (Start → Done, paused while On Hold) ──

/// Seconds worked; ticks on from when the row was fetched while the clock runs.
int liveSeconds(Map<String, dynamic> t, [int? nowMs]) {
  final base = (t['workedSeconds'] as num?)?.toInt() ?? 0;
  if (t['isRunning'] != true) return base;
  final fetched = (t['_fetchedAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch;
  final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
  return base + ((now - fetched) ~/ 1000).clamp(0, 1 << 31);
}

/// 5400 → "1h 30m", 45 → "0m"
String fmtDuration(int sec) {
  final h = sec ~/ 3600, m = (sec % 3600) ~/ 60;
  return h > 0 ? '${h}h ${m}m' : '${m}m';
}

/// "01-12-2026 17:45" from date + optional time
String fmtDateTimeParts(dynamic d, dynamic t) =>
    d == null ? '—' : '${fmtDate(d)}${t != null && '$t'.isNotEmpty ? ' $t' : ''}';

/// "⏱ 1h 20m / 3h  over" — red when past the estimate.
class TaskTimerText extends StatelessWidget {
  final Map<String, dynamic> task;
  final int? nowMs;
  final double size;
  const TaskTimerText(this.task, {super.key, this.nowMs, this.size = 11});

  @override
  Widget build(BuildContext context) {
    final sec = liveSeconds(task, nowMs);
    final est = (task['estimatedHours'] as num?)?.toDouble();
    if (task['startedAt'] == null && sec == 0) {
      return est == null ? const SizedBox.shrink() : Text('est ${est.toStringAsFixed(est % 1 == 0 ? 0 : 1)}h',
          style: TextStyle(color: AppColors.textMuted, fontSize: size));
    }
    final over = est != null && est > 0 && sec > est * 3600;
    final running = task['isRunning'] == true;
    final color = over ? statusColor('Rejected') : running ? statusColor('In Progress') : AppColors.textSecondary;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(task['isLocked'] == true ? Icons.lock_outlined : Icons.timer_outlined, size: size + 2, color: color),
      const SizedBox(width: 3),
      Text('${fmtDuration(sec)}${est != null ? ' / ${est.toStringAsFixed(est % 1 == 0 ? 0 : 1)}h' : ''}${over ? '  over' : ''}',
          style: TextStyle(color: color, fontSize: size, fontWeight: running || over ? FontWeight.w700 : FontWeight.w500)),
    ]);
  }
}
