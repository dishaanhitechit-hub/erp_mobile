import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

/// Small helpers shared by the entry and planning screens.

/// "31-12-2026", "—" when there is none.
String fmtDate(dynamic iso) {
  if (iso == null || '$iso'.isEmpty) return '—';
  final d = DateTime.tryParse('$iso');
  return d == null ? '$iso' : DateFormat('dd-MM-yyyy').format(d);
}

/// The way every API takes a date.
String isoDay(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

/// A state in a word, in its colour.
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

/// Runs an action and says how it went. True when it worked.
Future<bool> runAction(BuildContext context, Future<void> Function() fn, String ok) async {
  final m = ScaffoldMessenger.of(context);
  void say(String text, [Color? color]) => m
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), backgroundColor: color));
  try {
    await fn();
    say(ok);
    return true;
  } on ApiException catch (e) {
    say(e.message, AppColors.danger);
  } catch (e) {
    say('$e', AppColors.danger);
  }
  return false;
}

/// A yes / no question. False when dismissed.
Future<bool> confirmAction(BuildContext context, {required String title, String? message, required String yes, bool danger = false}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: message == null ? null : Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
            style: danger ? FilledButton.styleFrom(backgroundColor: AppColors.danger) : null,
            onPressed: () => Navigator.pop(c, true),
            child: Text(yes),
          ),
        ],
      ),
    ) ??
    false;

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
