import 'package:intl/intl.dart';
import '../config/module_registry.dart';

/// Helpers that let one generic list/detail screen show any backend record.
class RecordUtils {
  RecordUtils._();

  static final _inr = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);
  static final _num = NumberFormat('#,##,##0.###', 'en_IN');
  static final _day = DateFormat('dd MMM yyyy');
  static final _dayTime = DateFormat('dd MMM yyyy, hh:mm a');

  static const _mon = {'Jan': 1, 'Feb': 2, 'Mar': 3, 'Apr': 4, 'May': 5, 'Jun': 6, 'Jul': 7, 'Aug': 8, 'Sep': 9, 'Oct': 10, 'Nov': 11, 'Dec': 12};
  static final _http = RegExp(r'^[A-Z][a-z]{2}, (\d{2}) ([A-Z][a-z]{2}) (\d{4}) (\d{2}):(\d{2})');

  /// Reads both date styles the server sends: "2026-07-01…" and
  /// "Wed, 01 Jul 2026 00:00:00 GMT" (a plain date, so no time-zone shift).
  static DateTime? parseDate(dynamic v) {
    if (v == null) return null;
    final s = '$v';
    final m = _http.firstMatch(s);
    if (m != null) {
      final y = int.parse(m[3]!), mo = _mon[m[2]] ?? 1, d = int.parse(m[1]!), h = int.parse(m[4]!), min = int.parse(m[5]!);
      // midnight = a plain date; with a time it is a moment, in GMT as it says
      return h + min == 0 ? DateTime(y, mo, d) : DateTime.utc(y, mo, d, h, min).toLocal();
    }
    return DateTime.tryParse(s);
  }

  /// When a record was created, submitted or decided: the database keeps these in UTC,
  /// and leaves the zone out of some answers (the web reads them the same way).
  static DateTime? parseStamp(dynamic v) {
    final s = '${v ?? ''}'.trim();
    if (_noZone.hasMatch(s)) return DateTime.tryParse('${s.replaceFirst(' ', 'T')}Z')?.toLocal();
    return parseDate(v)?.toLocal();
  }

  static final _noZone = RegExp(r'^\d{4}-\d{2}-\d{2}[ T]\d{2}:\d{2}(:\d{2}(\.\d+)?)?$');
  /// "closedAt", "paid_at", "createdOn": written by the server, always in UTC.
  /// Not the ones a person or a camera fills in, which are local already.
  static final _stampKey = _Stamp();

  static String dayOf(DateTime d) => _day.format(d);
  static final _hm = DateFormat('hh:mm a');
  static String clock(DateTime d) => _hm.format(d);

  /// 1250.5 → "1,250.5"
  static String number(num v) => _num.format(v);

  /// Pulls the list of rows out of whatever shape the API returned.
  static List<Map<String, dynamic>> extractList(dynamic data) {
    if (data is List) {
      return data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    if (data is Map) {
      for (final k in ['items', 'rows', 'records', 'list', 'results', 'data']) {
        if (data[k] is List) return extractList(data[k]);
      }
      final firstList = data.values.firstWhere((v) => v is List && v.isNotEmpty && v.first is Map, orElse: () => null);
      if (firstList != null) return extractList(firstList);
    }
    return [];
  }

  static bool _isBlank(dynamic v) => v == null || (v is String && v.trim().isEmpty) || v is Map || v is List;

  static String? _firstMatch(Map<String, dynamic> r, bool Function(String k) test, {Set<String> skip = const {}}) {
    for (final e in r.entries) {
      if (skip.contains(e.key) || _isBlank(e.value)) continue;
      if (test(e.key.toLowerCase())) return e.key;
    }
    return null;
  }

  static String? titleKey(Map<String, dynamic> r, [String? hint]) {
    if (hint != null && !_isBlank(r[hint])) return hint;
    return _firstMatch(r, (k) => k.endsWith('no') || k.endsWith('number') && !k.contains('mobile') && !k.contains('phone')) ??
        _firstMatch(r, (k) => k.endsWith('name') && !k.contains('project') && !k.contains('created')) ??
        _firstMatch(r, (k) => k.endsWith('code') && k != 'projectcode') ??
        _firstMatch(r, (k) => k == 'title' || k.endsWith('title'));
  }

  static String? subtitleKey(Map<String, dynamic> r, String? title, [String? hint]) {
    if (hint != null && !_isBlank(r[hint])) return hint;
    final skip = {if (title != null) title};
    return _firstMatch(r, (k) => (k.contains('vendor') || k.contains('party') || k.contains('supplier') ||
                k.contains('customer') || k.contains('client')) && k.endsWith('name'), skip: skip) ??
        _firstMatch(r, (k) => k.endsWith('name') && !k.contains('created') && !k.contains('updated'), skip: skip) ??
        _firstMatch(r, (k) => k.contains('category') || k.contains('type') || k.contains('designation'), skip: skip) ??
        _firstMatch(r, (k) => k.endsWith('code'), skip: skip);
  }

  static String? statusKey(Map<String, dynamic> r) =>
      _firstMatch(r, (k) => k == 'workflowstatus') ?? _firstMatch(r, (k) => k.endsWith('status'));

  static String? amountKey(Map<String, dynamic> r) => _firstMatch(r,
      (k) => (k.contains('amount') || k.contains('total') || k.contains('value') || k.contains('salary') || k == 'net' || k.endsWith('pay')) &&
          !k.contains('word') && !k.contains('percent'));

  static String? dateKey(Map<String, dynamic> r) =>
      _firstMatch(r, (k) => k.endsWith('date') && !k.contains('update')) ?? _firstMatch(r, (k) => k.contains('date') || k == 'createdat');

  static String text(Map<String, dynamic> r, String? key) => key == null ? '' : format(key, r[key]);

  /// "indentCategoryName" → "Indent Category Name"
  static String humanize(String key) {
    final spaced = key
        .replaceAll('_', ' ')
        .replaceAllMapped(RegExp(r'([a-z0-9])([A-Z])'), (m) => '${m[1]} ${m[2]}')
        .replaceAllMapped(RegExp(r'([a-z]{3,})(\d)'), (m) => '${m[1]} ${m[2]}')
        .trim();
    if (spaced.isEmpty) return key;
    if (spaced.startsWith(RegExp(r'is [A-Z]'))) return humanize(spaced.substring(3));
    final words = spaced.split(' ');
    return [for (final (i, w) in words.indexed) (i, w)].map((e) {
      final (i, w) = e;
      if (w.isEmpty) return w;
      final special = _words[w.toLowerCase()];
      if (special != null) return special;
      if (i > 0 && i < words.length - 1 && _small.contains(w.toLowerCase())) return w.toLowerCase();
      if (w.toLowerCase() == 'hr' && i > 0 && words[i - 1].toLowerCase() == 'per') return 'Hour';
      if (_acronyms.contains(w.toLowerCase())) return w.toUpperCase();
      return '${w[0].toUpperCase()}${w.substring(1)}';
    }).join(' ');
  }

  static const _small = {'of', 'and', 'the', 'for', 'per', 'in', 'to'};
  static const _words = {'pct': '%', 'percent': '%', 'percentage': '%', 'whatsapp': 'WhatsApp', 'reqd': 'Required', 'emp': 'Employee', 'dept': 'Department', 'doc': 'Document', 'ac': 'A/c', 'qty': 'Qty'};

  static const _acronyms = {
    'po', 'bs', 'cib', 'boq', 'uid', 'neft', 'rtgs', 'imps', 'itc', 'rcm', 'dpr',
    'brr', 'brb', 'grn', 'gin', 'srn', 'dlr', 'dc', 'gst', 'gstin', 'gstn', 'cgst', 'sgst', 'igst', 'tds', 'pan', 'utr',
    'cc', 'hsn', 'sac', 'ifsc', 'micr', 'pf', 'esi', 'esic', 'uan', 'pt', 'lop', 'hra', 'erp', 'lr', 'bbs', 'pm', 'puc',
    'ctc', 'kra', 'fy', 'upi', 'hr', 'pl', 'sl', 'pr', 'srb', 'lb', 'tr', 'ua', 'cv', 'id',
  };

  /// A number as money, percent or plain count, going by its name. Words such as
  /// "overdue" are used for both amounts and counts; the server sends amounts
  /// with decimals and counts as whole numbers.
  static String figure(String key, num v) {
    final k = key.toLowerCase();
    if (k == 'pct' || k.endsWith('percent') || k.endsWith('percentage')) return '${_num.format(v)}%';
    return isAmount(key, v) ? _inr.format(v) : _num.format(v);
  }

  /// [isMoney] checked against the value: a whole number under a vague name
  /// ("overdue", "totalTasks") is a count.
  static bool isAmount(String key, num v) {
    if (!isMoney(key)) return false;
    if (v is! int) return true;
    final k = key.toLowerCase();
    return const ['amount', 'salary', 'price', 'cost', 'payable', 'debit', 'credit', 'gross', 'profit', 'inflow', 'outflow', 'freight', 'charges'].any(k.contains) || k.contains('net');
  }

  /// "WRITE_OFF" → "Write off", "RETURN_IN" → "Return in". Document numbers and
  /// short codes (DHT-101, GST) stay as they are.
  static String plain(String s) {
    if (s.isEmpty) return s;
    final lv = _level.firstMatch(s); // "Pending_L2" → "Pending L2", as on the web
    if (lv != null) return '${plain(lv[1]!)} L${lv[2]}';
    if (s == s.toLowerCase() && !s.contains(' ')) return s[0].toUpperCase() + s.substring(1).replaceAll('_', ' ');
    if (!_shout.hasMatch(s) || (s.length < 4 && !s.contains('_'))) return s.replaceAll('_', s.contains(' ') ? '_' : ' ');
    final t = s.replaceAll('_', ' ').toLowerCase();
    return '${t[0].toUpperCase()}${t.substring(1)}';
  }

  static final _shout = RegExp(r'^[A-Z]+(_[A-Z]+)*$');
  static final _enum = RegExp(r'(type|status|kind|mode|role|outcome|resolution|action|state|bucket|condition|doneby|stage)$');
  static final _isoDay = RegExp(r'^\d{4}-\d{2}-\d{2}(T.*)?$');

  /// A number that is an amount of money (not a quantity, rate % or count).
  static bool isMoney(String key) {
    final k = key.toLowerCase();
    if (['qty', 'quantity', 'percent', 'pct', 'count', 'hour', 'days', 'hr', 'score', 'volume', 'level', 'word', 'people', 'month']
        .any(k.contains)) {
      return false;
    }
    return ['amount', 'total', 'value', 'salary', 'balance', 'debit', 'credit', 'payable', 'discount', 'roundoff', 'round_off',
          'charges', 'freight', 'price', 'gross', 'cost', 'proceeds', 'net_pay', 'netpay', 'booked', 'paid', 'income', 'expense',
          'profit', 'inflow', 'outflow', 'adjusted', 'basic', 'bonus', 'allowance', 'deduction', 'ctc', 'due', 'difference', 'claim', 'certified', 'outstanding', 'requested']
        .any(k.contains) ||
        k.startsWith('net') || k.endsWith('net') || const {'rate', 'hra', 'pf', 'esi', 'pt', 'tds', 'dr', 'cr', 'opening', 'closing'}.contains(k);
  }

  static String format(String key, dynamic v) {
    if (v == null) return '—';
    if (v is bool) return v ? 'Yes' : 'No';
    final k = key.toLowerCase();
    if (v is num) return figure(key, v);
    final s = v.toString();
    final clock = _clock.firstMatch(s.trim());
    if (clock != null) {
      final h = int.parse(clock[1]!);
      if (h < 24) return '${(h % 12 == 0 ? 12 : h % 12).toString().padLeft(2, '0')}:${clock[2]} ${h < 12 ? 'AM' : 'PM'}';
    }
    final ym = k.contains('month') || k.contains('period') ? _yearMonth.firstMatch(s.trim()) : null;
    if (ym != null) return _month.format(DateTime(int.parse(ym[1]!), int.parse(ym[2]!)));
    if (k.contains('percent') || k.endsWith('pct')) {
      final n = num.tryParse(s);
      if (n != null) return '${_num.format(n)}%';
    }
    if ((k.contains('date') || k.endsWith('at') || _isoDay.hasMatch(s)) && s.length >= 10) {
      final d = _stampKey.hasMatch(key) ? parseStamp(s) : parseDate(s);
      if (d != null) return (s.length > 10 && (d.hour + d.minute) > 0 ? _dayTime : _day).format(d.toLocal());
    }
    if (_enum.hasMatch(k) || _snake.hasMatch(s) && !_own.hasMatch(k)) return plain(s);
    return s; // names such as KMDA stay as they are
  }

  static final _clock = RegExp(r'^(\d{2}):(\d{2})(:\d{2}(\.\d+)?)?$');
  static final _yearMonth = RegExp(r'^(\d{4})-(0[1-9]|1[0-2])$');
  static final _month = DateFormat('MMMM yyyy');

  /// A system word ("PURCHASE_ORDER", "Pending_L2") written for people; any
  /// other text is returned as it is.
  static String tidy(String s) => _shoutSnake.hasMatch(s) || _level.hasMatch(s) ? plain(s) : s;

  static final _snake = RegExp(r'^[A-Za-z]+(_[A-Za-z]+)+$');
  static final _shoutSnake = RegExp(r'^[A-Z]+(_[A-Z]+)+$');
  static final _level = RegExp(r'^([A-Za-z]+(?:_[A-Za-z]+)*)_L(\d+)$');

  /// What people typed or own: never rewritten.
  static final _own = RegExp(r'(name|user|email|file|code|path|url|no|by)$');

  static String money(dynamic v) {
    final n = v is num ? v : num.tryParse('$v');
    return n == null ? '$v' : _inr.format(n);
  }

  /// Hidden from the detail view: ids, tokens, internal fields.
  static bool isInternal(String key) {
    final k = key.toLowerCase();
    return k == 'id' || k == 'uuid' || k.endsWith('uuid') || k.contains('token') || k.contains('password');
  }

  /// Also hidden on the detail page: bookkeeping fields that mean nothing to a reader.
  static bool isNoise(String key) {
    if (isInternal(key)) return true;
    if (key.endsWith('Id') || key.endsWith('Ids') || key.endsWith('_id') || key.endsWith('_ids') || key.endsWith('Ts') || key.endsWith('Levels')) return true;
    return const {
      'currentLevel', 'locked', 'sl', 'slNo', 'sortOrder', 'sort_order', 'projectCode', 'project_code', 'can_edit', 'canEdit',
      'canDelete', 'canAct', 'can_approve', 'can_manage', 'canEditJournal', 'canResend', 'isSelected', 'currentStep',
    }.contains(key);
  }
}

/// One list row, worked out once when the page arrives — so scrolling only
/// paints text and never formats dates or money again.
class RowInfo {
  final Map<String, dynamic> record;
  final String title;
  final String? subtitle, meta, amount, status;
  final num? value;
  final DateTime? date;

  bool get negative => (value ?? 0) < 0;

  /// What the row itself shows.
  late final String shown = [title, subtitle, meta, amount, status].whereType<String>().join(' ').toLowerCase();

  /// Everything searchable: the row and the record's readable fields — not ids
  /// or tokens, so a search for "12" does not match hidden numbers.
  late final String haystack = '$shown ${_fields(record).map((f) => f.$2).join(' ')}'.toLowerCase();

  RowInfo._(this.record, this.title, this.subtitle, this.meta, this.amount, this.status, this.value, this.date);

  /// Where a word was found when the row does not show it: "GSTIN: 19AAGC…".
  String? hiddenMatch(List<String> words) {
    for (final w in words) {
      if (shown.contains(w)) continue;
      for (final (k, v) in _fields(record)) {
        if (v.toLowerCase().contains(w)) return '${RecordUtils.humanize(k)}: $v';
      }
    }
    return null;
  }

  static Iterable<(String, String)> _fields(Map r, [int depth = 0]) sync* {
    for (final e in r.entries) {
      final k = '${e.key}', v = e.value;
      if (v == null || k != 'projectCode' && k != 'project_code' && RecordUtils.isNoise(k)) continue;
      if (v is Map) {
        if (depth < 2) yield* _fields(v, depth + 1);
      } else if (v is List) {
        final plain = [for (final x in v) if (x is String || x is num) '$x'].join(', ');
        if (plain.isNotEmpty) yield (k, plain);
      } else if (v is! bool) {
        var s = '$v'.trim();
        if (s.isEmpty) continue;
        if (s.contains('<')) s = s.replaceAll(_tags, ' ').trim();
        yield (k, s.endsWith('GMT') ? RecordUtils.format(k, s) : s);
      }
    }
  }

  static final _tags = RegExp(r'<[^>]+>');
  static final _d = DateFormat('dd MMM yyyy');

  factory RowInfo(Map<String, dynamic> r, ErpModule m) {
    bool has(String? k) => k != null && r[k] != null && r[k] is! Map && r[k] is! List && '${r[k]}'.trim().isNotEmpty;
    final tk = has(m.titleKey) ? m.titleKey : (m.titleKey != null && has(m.subtitleKey) ? null : RecordUtils.titleKey(r));
    final sk = m.subtitleKey != null ? (has(m.subtitleKey) ? m.subtitleKey : null) : m.titleKey != null ? null : RecordUtils.subtitleKey(r, tk);
    final ak = m.amountKey ?? (m.titleKey == null ? RecordUtils.amountKey(r) : null);
    final stk = has(m.statusKey) ? m.statusKey : RecordUtils.statusKey(r);
    final dk = has(m.dateKey) ? m.dateKey : (m.titleKey == null ? RecordUtils.dateKey(r) : null);
    var title = tk == null ? null : RecordUtils.text(r, tk);
    var sub = sk == null ? null : RecordUtils.text(r, sk);
    if (title == null && sub != null) (title, sub) = (sub, null);
    final date = dk == null ? null : RecordUtils._stampKey.hasMatch(dk) ? RecordUtils.parseStamp(r[dk]) : RecordUtils.parseDate(r[dk]);
    final meta = <String>[
      if (date != null) _d.format(date),
      for (final k in m.metaKeys)
        if (has(k) && '${r[k]}' != title && '${r[k]}' != sub) RecordUtils.text(r, k),
    ];
    final v = ak == null ? null : r[ak];
    final n = v is num ? v : num.tryParse('${v ?? ''}');
    final status = stk == null ? null : r[stk] is bool ? (r[stk] ? 'Active' : 'Inactive') : RecordUtils.plain('${r[stk]}');
    return RowInfo._(r, title ?? m.title, sub == title || sub == status ? null : sub, meta.isEmpty ? null : meta.take(3).join(', '),
        n == null ? null : RecordUtils.money(n), status, n, date);
  }
}

class _Stamp {
  static final _at = RegExp(r'([a-z]At|_at|[a-z]Ts|^(created|updated)_?on)$', caseSensitive: true);
  static final _local = RegExp(r'^(scheduled|taken|due|planned|start|end|from|to|remind|punch|check)', caseSensitive: false);
  bool hasMatch(String key) => _at.hasMatch(key) && !_local.hasMatch(key);
}
