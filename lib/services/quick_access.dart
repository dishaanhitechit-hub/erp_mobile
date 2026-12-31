import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/module_registry.dart';
import 'pins.dart';

/// How much each module is used on this phone. Every opening counts one, and
/// what has been counted halves every two weeks, so habits win over old ones.
class ModuleUse extends ValueNotifier<Map<String, (double, int)>> {
  ModuleUse._() : super(const {});
  static final instance = ModuleUse._();
  static const _key = 'module_use', _old = 'recent_modules';
  static const _half = 14 * Duration.millisecondsPerDay;

  /// Opened about twice lately: used, not just looked at once.
  static const habit = 1.5;

  static double _now((double, int) u, int now) => u.$1 * math.pow(0.5, math.max(0, now - u.$2) / _half);

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw != null) {
        value = {for (final e in (jsonDecode(raw) as Map).entries) '${e.key}': ((e.value[0] as num).toDouble(), (e.value[1] as num).toInt())};
        return;
      }
      // earlier versions kept only the last few, newest first
      final now = DateTime.now().millisecondsSinceEpoch;
      value = {for (final (i, k) in (prefs.getStringList(_old) ?? const <String>[]).indexed) k: (1.0, now - i * 1000)};
    } catch (_) {}
  }

  Future<void> opened(String key, {DateTime? at}) async {
    final now = (at ?? DateTime.now()).millisecondsSinceEpoch, was = value[key];
    value = {...value, key: ((was == null ? 0.0 : _now(was, now)) + 1, now)};
    try {
      await (await SharedPreferences.getInstance())
          .setString(_key, jsonEncode({for (final e in value.entries) e.key: [e.value.$1, e.value.$2]}));
    } catch (_) {}
  }

  Future<void> clear() async {
    value = const {};
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
      await prefs.remove(_old);
    } catch (_) {}
  }

  /// Most used first; between equals, the one opened last.
  List<(String, double)> ranked([DateTime? at]) {
    final now = (at ?? DateTime.now()).millisecondsSinceEpoch;
    return [for (final e in value.entries) (e.key, _now(e.value, now))]
      ..sort((a, b) => (a.$2 - b.$2).abs() > 0.001 ? b.$2.compareTo(a.$2) : value[b.$1]!.$2 - value[a.$1]!.$2);
  }
}

const quickPlaces = 8;

/// What is entered on the phone: there from the first day.
const _entry = ['dlr', 'daily_progress_report', 'job_achievement', 'indent'];

/// What most people look up: fills places that are still free.
const _usual = [
  'stock_report', 'goods_received_note', 'order', 'sale_order', 'bill_receive_register', 'payment', 'purchases', 'item_code', 'ledger_code',
];

/// What stands in Quick access: the user's pins, My Approvals for approvers,
/// their habits, the entry modules, what was opened once, then the usual ones. Only modules
/// this user may open in this project.
List<ErpModule> quickAccess([DateTime? at]) {
  final used = ModuleUse.instance.ranked(at);
  final pins = Pins.modules.value;
  final out = <String, ErpModule>{};
  for (final k in [
    ...pins,
    'my_approvals',
    for (final u in used) if (u.$2 >= ModuleUse.habit) u.$1,
    ..._entry,
    for (final u in used) if (u.$2 < ModuleUse.habit) u.$1,
    ..._usual,
  ]) {
    if (out.length >= math.max(quickPlaces, pins.length)) break;
    final m = moduleByKey(k);
    if (m != null && m.canView && m.available) out[k] = m;
  }
  return out.values.toList();
}
