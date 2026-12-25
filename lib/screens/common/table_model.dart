import 'package:intl/intl.dart';
import '../../services/record_utils.dart';

/// One column of the full table.
class TableCol {
  final String key, title;
  final bool number, money;

  /// Digits after the point, the same for the whole column so they line up.
  final int decimals;

  /// The longest text in the column, for measuring.
  final String longest;

  /// Field that holds the unit, written small under the quantity so that the
  /// figures themselves line up.
  final String? unitKey;
  const TableCol(this.key, this.title, this.longest, {this.number = false, this.money = false, this.decimals = 0, this.unitKey});

  bool get _unitPrice => RegExp('rate|price|percent|pct', caseSensitive: false).hasMatch(key);

  static final _formats = <int, NumberFormat>{};
  static String _digits(num v, int d) => (_formats[d] ??= NumberFormat('#,##,##0${d == 0 ? '' : '.${'0' * d}'}', 'en_IN')).format(v);

  num? value(Map<String, dynamic> r) => TableModel.toNum(r[key]);

  /// Without the rupee sign: it stands once, in the heading.
  String text(Map<String, dynamic> r) {
    final v = r[key];
    if (number) {
      final n = TableModel.toNum(v);
      return n == null ? '' : _digits(n, decimals);
    }
    return TableModel.plain(key, v);
  }

  String unit(Map<String, dynamic> r) => unitKey == null || TableModel.toNum(r[key]) == null ? '' : '${r[unitKey] ?? ''}'.trim();

  String total(num v) => _digits(v, decimals);
}

/// Works out how to lay a list of records out as a table: which fields become
/// columns and in which order, and which say the same on every line and so are
/// better said once.
class TableModel {
  final List<Map<String, dynamic>> rows;
  final String nameKey;
  final List<TableCol> cols;

  /// (label, value) shared by every line.
  final List<(String, String)> same;

  /// Sums of the columns that can be added up.
  final Map<String, num> sums;

  /// The column the inked rules measure, and its largest value.
  final TableCol? main;
  final num mainMax;
  TableModel._(this.rows, this.nameKey, this.cols, this.same, this.sums, this.main, this.mainMax);

  static num? toNum(dynamic v) => v is num ? v : v is String && v.isNotEmpty ? num.tryParse(v) : null;

  static final _tags = RegExp(r'<[^>]+>');
  static String plain(String key, dynamic v) =>
      v == null || v is Map || v is List ? '' : RecordUtils.format(key, v).replaceAll(_tags, ' ').trim();

  static final _figure = RegExp('qty|quantity|percent|pct|rate|price', caseSensitive: false);
  static bool _isUnit(String k) => const {'unit', 'uom', 'itemunit', 'unitname'}.contains(k.toLowerCase());

  factory TableModel(List<Map<String, dynamic>> rows, String nameKey) {
    final keys = <String>{for (final r in rows) ...r.keys};
    final unit = keys.where((k) => _isUnit(k) && rows.any((r) => plain(k, r[k]).isNotEmpty)).firstOrNull;
    final hasQty = keys.any((k) => RegExp('qty|quantity', caseSensitive: false).hasMatch(k));
    final cols = <TableCol>[], same = <(String, String)>[];
    for (final k in keys) {
      if (k == nameKey || RecordUtils.isNoise(k) || k == unit && hasQty) continue;
      final raw = [for (final r in rows) r[k]];
      final texts = [for (final v in raw) plain(k, v)];
      if (texts.every((t) => t.isEmpty)) continue;
      final money = RecordUtils.isMoney(k), figure = money || _figure.hasMatch(k);
      final number = [for (final (i, v) in raw.indexed) if (texts[i].isNotEmpty) v].every((v) => v is num || figure && toNum(v) != null);
      final title = RecordUtils.humanize(k);
      final qty = number && RegExp('qty|quantity', caseSensitive: false).hasMatch(k);
      // a column of noughts says nothing
      if (number && raw.every((v) => (toNum(v) ?? 0) == 0)) continue;
      // the same on every line is said once, above the table; a long note or a
      // plain "No" is not worth a place there, it is in each line's own page
      if (rows.length > 2 && !money && texts.toSet().length == 1) {
        if (texts.first.length <= 32 && raw.first is! bool) same.add((title, texts.first));
        continue;
      }
      var decimals = 0;
      if (number) {
        for (final v in raw) {
          final n = toNum(v);
          if (n == null) continue;
          final d = n % 1 == 0 ? 0 : money ? 2 : n.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '').split('.').last.length;
          if (d > decimals) decimals = d;
        }
      }
      var col = TableCol(k, title, '', number: number, money: money, decimals: decimals, unitKey: qty ? unit : null);
      var long = '';
      for (final r in rows) {
        final t = col.text(r);
        if (t.length > long.length) long = t;
      }
      col = TableCol(k, title, long, number: number, money: money, decimals: decimals, unitKey: col.unitKey);
      cols.add(col);
    }
    int rank(TableCol c) {
      final k = c.key.toLowerCase();
      if (_isUnit(k)) return 1;
      if (!c.number) return 6;
      if (k.contains('rate') || k.contains('price')) return 2;
      if (k == 'amount' || k.contains('total')) return 3;
      return c.money ? 4 : const {'qty', 'quantity', 'currentqty', 'issueqty', 'billingqty', 'claimqty', 'certifiedqty', 'currentreceivedqty'}.contains(k) ? 0 : 5;
    }

    final ordered = [for (var r = 0; r < 7; r++) for (final c in cols) if (rank(c) == r) c];
    final oneUnit = unit == null || {for (final r in rows) '${r[unit]}'}.length == 1;
    final sums = <String, num>{
      for (final c in ordered)
        if (c.number && !c._unitPrice && (c.money || c.unitKey != null && oneUnit)) c.key: rows.fold<num>(0, (a, r) => a + (c.value(r) ?? 0)),
    };
    final main = ordered.where((c) => c.money && sums.containsKey(c.key) && rows.every((r) => (c.value(r) ?? 0) >= 0) && sums[c.key]! > 0).firstOrNull;
    final most = main == null ? 0 : rows.fold<num>(0, (a, r) => (main.value(r) ?? 0) > a ? main.value(r)! : a);
    return TableModel._(rows, nameKey, ordered, same, sums, main, most);
  }

  String name(Map<String, dynamic> r) => plain(nameKey, r[nameKey]);
}
