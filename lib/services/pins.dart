import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';

/// What a user pinned: a short list of keys on the phone, one per user, so it
/// works offline and is still there after signing in again. Newest last.
class Pins extends ValueNotifier<List<String>> {
  final String _name;
  Pins._(this._name) : super(const []);

  /// Module keys, shown first on Home.
  static final modules = Pins._('modules');

  /// Conversation ids, kept on top of Chats.
  static final chats = Pins._('chats');

  static const most = 12;

  String get _key => 'pins_${_name}_u${ApiService.instance.userId}';

  static Future<void> loadAll() => Future.wait([modules._load(), chats._load(), RecordPins.instance.load()]);

  Future<void> _load() async {
    try {
      value = (await SharedPreferences.getInstance()).getStringList(_key) ?? const [];
    } catch (_) {}
  }

  bool has(String id) => value.contains(id);

  /// False when the list is full.
  Future<bool> toggle(String id) async {
    if (!has(id) && value.length >= most) return false;
    value = has(id) ? [for (final v in value) if (v != id) v] : [...value, id];
    try {
      await (await SharedPreferences.getInstance()).setStringList(_key, value);
    } catch (_) {}
    return true;
  }

  /// [list] with the pinned ones first, in the order they were pinned; the
  /// rest keep their order.
  List<T> first<T>(List<T> list, String Function(T) idOf) {
    if (value.isEmpty) return list;
    final at = {for (final (i, v) in value.indexed) v: i};
    final top = [for (final x in list) if (at.containsKey(idOf(x))) x]..sort((a, b) => at[idOf(a)]! - at[idOf(b)]!);
    return top.isEmpty ? list : [...top, for (final x in list) if (!at.containsKey(idOf(x))) x];
  }
}

/// A pinned order, bill, employee…: just enough to show and to open it.
class RecordPin {
  final String module, id, title;
  final String? sub, project;
  const RecordPin({required this.module, required this.id, required this.title, this.sub, this.project});

  String get key => '$module/$id';
  Map<String, dynamic> toJson() => {'m': module, 'i': id, 't': title, if (sub != null) 's': sub, if (project != null) 'p': project};
  static RecordPin? of(dynamic j) => j is Map && j['m'] is String && j['i'] != null
      ? RecordPin(module: j['m'], id: '${j['i']}', title: '${j['t'] ?? ''}', sub: j['s'] as String?, project: j['p'] as String?)
      : null;
}

/// Pinned records, newest first. One short text on the phone per user; it is
/// read once at the start, so lists only look into a set in memory.
class RecordPins extends ValueNotifier<List<RecordPin>> {
  RecordPins._() : super(const []);
  static final instance = RecordPins._();
  static const most = 30;
  Set<String> _keys = const {};

  String get _key => 'pins_records_u${ApiService.instance.userId}';

  bool has(String module, Object? id) => _keys.isNotEmpty && _keys.contains('$module/$id');
  List<RecordPin> ofModule(String module, String? project) =>
      [for (final p in value) if (p.module == module && (p.project == null || p.project == project)) p];

  void _set(List<RecordPin> l) {
    _keys = {for (final p in l) p.key};
    value = l;
  }

  Future<void> load() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      _set(raw == null ? const [] : [for (final j in jsonDecode(raw) as List) if (RecordPin.of(j) case final p?) p]);
    } catch (_) {}
  }

  /// False when there is no room left.
  Future<bool> toggle(RecordPin p) async {
    final on = _keys.contains(p.key);
    if (!on && value.length >= most) return false;
    _set(on ? [for (final x in value) if (x.key != p.key) x] : [p, ...value]);
    try {
      await (await SharedPreferences.getInstance()).setString(_key, jsonEncode([for (final x in value) x.toJson()]));
    } catch (_) {}
    return true;
  }
}
