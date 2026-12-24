import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'mis_api.dart';
import 'api_service.dart';

/// The Self Task that is running right now (clock on), for the sticky bar
/// shown at the bottom of every screen. One task at a time: the first one
/// the server says is running.
class RunningTask extends ChangeNotifier {
  RunningTask._();
  static final instance = RunningTask._();

  Map<String, dynamic>? _task;
  Map<String, dynamic>? get task => _task;
  bool _loading = false;

  /// Ask the server again. Quietly keeps the old value when offline.
  Future<void> refresh() async {
    if (_loading) return;
    _loading = true;
    try {
      final rows = await MisApi.instance.myTasks(status: 'In Progress', scope: 'mine');
      final running = rows.where((t) => t['isRunning'] == true && !PendingDone.instance.isPending(t['id']));
      _set(running.isEmpty ? null : running.first);
    } catch (_) {
      // offline / logged out: leave as is
    } finally {
      _loading = false;
    }
  }

  void clear() => _set(null);

  void _set(Map<String, dynamic>? t) {
    if (t == null && _task == null) return;
    _task = t;
    notifyListeners();
  }
}

/// "Done" with a 5-second Undo. The task is only sent to the server (and
/// locked) when the snackbar runs out, so a slip of the finger never needs a
/// reopen request.
class PendingDone extends ChangeNotifier {
  PendingDone._();
  static final instance = PendingDone._();

  static const undoWindow = Duration(seconds: 5);
  final Map<int, Timer> _timers = {};

  bool isPending(dynamic id) => _timers.containsKey(id);

  /// [onSettled] runs after the server answered (or after Undo), e.g. to reload a list.
  void markDone(BuildContext context, Map<String, dynamic> task, {VoidCallback? onSettled}) {
    final id = task['id'] as int;
    if (_timers.containsKey(id)) return;
    final m = ScaffoldMessenger.of(context);
    final code = '${task['taskCode'] ?? 'Task'}';
    HapticFeedback.mediumImpact();

    _timers[id] = Timer(undoWindow, () async {
      _timers.remove(id);
      try {
        await MisApi.instance.setTaskStatus(id, 'Done');
        m.showSnackBar(SnackBar(content: Text('$code done and locked'), behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2)));
      } on ApiException catch (e) {
        m.showSnackBar(SnackBar(content: Text(e.message), behavior: SnackBarBehavior.floating));
      } catch (e) {
        m.showSnackBar(SnackBar(content: Text('$e'), behavior: SnackBarBehavior.floating));
      }
      notifyListeners();
      RunningTask.instance.refresh();
      onSettled?.call();
    });
    if (RunningTask.instance.task?['id'] == id) RunningTask.instance.clear();
    notifyListeners();

    m.hideCurrentSnackBar();
    m.showSnackBar(SnackBar(
      content: Text('$code marked Done'),
      behavior: SnackBarBehavior.floating,
      duration: undoWindow,
      action: SnackBarAction(label: 'Undo', onPressed: () => undo(id, onSettled: onSettled)),
    ));
  }

  void undo(int id, {VoidCallback? onSettled}) {
    final t = _timers.remove(id);
    if (t == null) return;
    t.cancel();
    HapticFeedback.selectionClick();
    notifyListeners();
    RunningTask.instance.refresh();
    onSettled?.call();
  }
}
