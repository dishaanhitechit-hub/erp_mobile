import 'package:flutter/material.dart';
import '../../services/record_utils.dart';
import '../../theme/app_theme.dart';
import '../../widgets/highlight.dart';
import '../../widgets/pp_widgets.dart';
import 'detail_screen.dart';

/// One line of a statement: an account, voucher, group or asset.
class ReportRow {
  final Map<String, dynamic> raw;
  final String title;
  final String? sub, right, rightSub;
  final bool negative;
  final List<ReportRow> children;
  late final String haystack = '$title ${sub ?? ''} ${right ?? ''} ${children.map((c) => c.haystack).join(' ')}'.toLowerCase();

  ReportRow(this.raw, this.title, {this.sub, this.right, this.rightSub, this.negative = false, this.children = const []});

  static const _titles = [
    'accountName', 'name', 'vendorName', 'ledgerName', 'groupName', 'ccName', 'headName', 'assetName', 'label', 'department', 'full_name', 'fullName',
    'title', 'particular', 'particulars', 'description', 'desc', 'narration', 'voucherNo', 'docNo', 'periodLabel', 'bucket',
  ];
  static const _subs = ['voucherNo', 'docNo', 'referenceNo', 'refNo', 'sourceTypeLabel', 'accountType', 'type', 'headUnder', 'designation', 'emp_code', 'assetCode', 'projectCode', 'status', 'workflowStatus'];
  static const _amounts = [
    'closingBalance', 'outstanding', 'netPayable', 'net', 'total', 'totalAmount', 'amount', 'ownedValue', 'totalValue', 'cost', 'balance', 'value',
    'available', 'net_pay', 'owned', 'qty', 'score', 'pct', 'count',
  ];

  static final _kind = RegExp(r'^[a-z]+([A-Z][a-z]*)*$');

  static num? _n(dynamic v) => v is num ? v : (v is String ? num.tryParse(v) : null);

  factory ReportRow.of(Map<String, dynamic> r) {
    // one project of an all-projects ledger: its totals sit in a map of their own
    if (r['entries'] is List && r['summary'] is Map) {
      r = {...r, ...Map<String, dynamic>.from(r['summary']), 'title': r['projectName'] ?? r['projectCode'], 'children': r['entries']}..remove('entries');
    }
    String? pick(List<String> keys, [String? not]) {
      for (final k in keys) {
        final v = r[k];
        if (v is String && v.trim().isNotEmpty && v != not) return v.trim();
      }
      return null;
    }

    // Fund heads and similar rows carry their figures in {own:{…}, total:{…}}.
    final total = r['total'];
    final kids = <ReportRow>[
      for (final k in const ['children', 'subGroups', 'accounts', 'items'])
        if (r[k] is List) for (final c in RecordUtils.extractList(r[k])) ReportRow.of(c),
    ];
    final date = r['date'] ?? r['txnDate'] ?? r['due_date'] ?? r['startDate'];
    final code = r['code'] ?? r['ccCode'] ?? r['vendorCode'];
    var title = pick(_titles) ?? RecordUtils.text(r, RecordUtils.titleKey(r));
    // Ledger lines: the voucher number identifies the line, the narration explains it.
    final voucher = pick(const ['voucherNo', 'docNo', 'referenceNo']);
    String? note;
    if (voucher != null && (r['particular'] != null || r['remarks'] != null || r['description'] != null || r['narration'] != null)) {
      note = pick(const ['particular', 'narration', 'remarks', 'description']);
      title = voucher;
    }
    if (title.isEmpty) title = '—';

    String? right, rightSub;
    var neg = false;
    (num, num)? sides;
    for (final (d, c) in const [('closingDebit', 'closingCredit'), ('debit', 'credit'), ('totalDebit', 'totalCredit'), ('dr', 'cr')]) {
      if (r[d] is num && r[c] is num) { sides = (r[d], r[c]); break; }
    }
    final isGroup = kids.isNotEmpty;
    if (sides != null && !isGroup && r['net'] == null) {
      final (d, c) = sides;
      final bal = _n(r['balance'] ?? r['runningBalance']), t = r['balanceType'];
      final balText = bal == null ? null : '${RecordUtils.money(t == null ? bal : bal.abs())}${t == null ? '' : ' $t'}';
      final worth = _n(r['amount']) ?? 0;
      if (d == 0 && c == 0 && balText != null && worth == 0) {
        right = balText; // opening balance: the balance is the figure
      } else if (d == 0 && c == 0 && worth != 0) {
        right = RecordUtils.money(worth); // My Ledger: a voucher that moved no bank or cash
      } else if (d != 0 && c != 0 && d != c) {
        right = '${RecordUtils.money(d)} Dr';
        rightSub = '${RecordUtils.money(c)} Cr';
      } else {
        right = d == c ? RecordUtils.money(d) : d != 0 ? '${RecordUtils.money(d)} Dr' : '${RecordUtils.money(c)} Cr';
      }
      if (balText != null && right != balText) rightSub = 'Bal $balText';
    } else {
      for (final k in _amounts) {
        final v = _n(k == 'total' && total is Map ? (total['available'] ?? total['balance']) : r[k]);
        if (v == null) continue;
        right = RecordUtils.figure(k, v);
        neg = v < 0;
        break;
      }
    }
    final subs = <String>[
      if (date != null) RecordUtils.format('date', '$date'),
      // outstanding lists: "Advance received from client"
      if (r['partyType'] != null && r['note'] is String && '${r['note']}'.trim().isNotEmpty) '${r['note']}'.trim(),
      if (note != null) note else if (code is String && code.isNotEmpty && code != title && !code.contains('_')) code,
      if (note == null)
        // "account", "plResult": the kind of row, meant for the program
        if (pick(_subs, title) case final s? when !_kind.hasMatch(s)) RecordUtils.tidy(s),
    ];
    return ReportRow(r, title.replaceAll(RegExp(r'<[^>]+>'), ' ').trim(),
        sub: subs.isEmpty ? null : subs.join(', '), right: right, rightSub: rightSub, negative: neg, children: kids);
  }

  /// `{label, total | value, items, …nested}` → a row with its children.
  static ReportRow? tree(dynamic v, [String? key]) {
    if (v is! Map || v['label'] == null && key == null) return null;
    final m = Map<String, dynamic>.from(v);
    final kids = <ReportRow>[
      for (final e in m.entries)
        if (e.value is Map && (e.value as Map)['label'] != null) ReportRow.tree(e.value)!,
      if (m['items'] is List) for (final c in RecordUtils.extractList(m['items'])) ReportRow.of(c),
    ];
    final a = _n(m['total'] ?? m['value'] ?? m['amount'] ?? m['balance'] ?? m['grandTotal']);
    return ReportRow(m, '${m['label'] ?? RecordUtils.humanize(key!)}',
        sub: m['code'] is String ? m['code'] : null, right: a == null ? null : RecordUtils.money(a), negative: (a ?? 0) < 0, children: kids);
  }
}

/// A report answer sorted into headline figures and sections of rows.
class ReportData {
  final figures = <MapEntry<String, num>>[];

  /// 'Dr' / 'Cr' of a balance figure, when the server sends the side beside it.
  final sides = <String, String>{};
  final sections = <(String, List<ReportRow>)>[];

  bool get isEmpty => figures.isEmpty && sections.every((s) => s.$2.isEmpty);
  int get rowCount => sections.fold(0, (n, s) => n + s.$2.length);

  /// Adds the main rows of the next page.
  void append(ReportData next) {
    final more = [for (final s in next.sections) if (s.$1.isEmpty) ...s.$2];
    final i = sections.indexWhere((s) => s.$1.isEmpty);
    i < 0 ? sections.insert(0, ('', more)) : sections[i].$2.addAll(more);
  }

  static const _figureMaps = {'totals', 'summary', 'grand', 'kpis', 'tiles', 'figures'};
  static const _skip = {'filters', 'pagination', 'workHours', 'account'};

  ReportData(dynamic d) {
    if (d is List) {
      sections.add(('', [for (final r in RecordUtils.extractList(d)) ReportRow.of(r)]));
      return;
    }
    if (d is! Map) return;
    void nums(Map src) {
      for (final e in src.entries) {
        final k = '${e.key}', l = k.toLowerCase();
        if (e.value is! num || RecordUtils.isNoise(k) || l == 'year' || l == 'month' || l == 'page' || l == 'pagesize' || l == 'accountid') continue;
        if (l == 'cancelledcount' && e.value == 0) continue;
        if (figures.any((f) => f.key == k)) continue;
        figures.add(MapEntry(k, e.value));
        final side = src['${k}Type'] ?? (k == 'closingBalance' ? src['balanceType'] : null);
        if (side is String && side.isNotEmpty) sides[k] = side;
      }
    }

    for (final e in d.entries) {
      if (_figureMaps.contains(e.key) && e.value is Map) nums(e.value);
    }
    nums(d);
    for (final e in d.entries) {
      final k = '${e.key}', v = e.value;
      if (_skip.contains(k) || _figureMaps.contains(k)) continue;
      final name = RecordUtils.humanize(k);
      if (v is List) {
        final rows = RecordUtils.extractList(v);
        if (rows.isNotEmpty) sections.add((const {'rows', 'entries', 'list', 'items', 'tree'}.contains(k) ? '' : name, [for (final r in rows) ReportRow.of(r)]));
      } else if (v is Map && v.isNotEmpty) {
        final kids = [for (final x in v.entries) if (x.value is Map && (x.value as Map)['label'] != null) ReportRow.tree(x.value)!];
        if (kids.isNotEmpty) {
          sections.add((name, kids)); // Balance Sheet: assets, equity & liabilities
        } else if (v.values.every((x) => x is num)) {
          sections.add((name, [
            for (final x in v.entries)
              ReportRow({'name': x.key, 'value': x.value}, RecordUtils.humanize('${x.key}'), right: RecordUtils.money(x.value), negative: x.value < 0),
          ]));
        } else if (v.values.every((x) => x is Map)) {
          sections.add((name, [
            for (final x in v.entries) ReportRow.of({'name': RecordUtils.humanize('${x.key}'), ...Map<String, dynamic>.from(x.value as Map)}),
          ]));
        } else if (v['name'] != null && v['balance'] is num) {
          sections.add((name, [ReportRow.of(Map<String, dynamic>.from(v))]));
        }
      }
    }
  }
}

/// Slivers for a report. Only rows on screen are built, whatever the length.
List<Widget> reportSlivers(BuildContext context, ReportData d,
    {required Set<ReportRow> open, required void Function(ReportRow) toggle, String query = ''}) {
  final out = <Widget>[];
  final words = SearchScope.split(query);
  bool hit(String haystack, [String? group]) => words.every((w) => haystack.contains(w) || group != null && group.contains(w));
  if (d.figures.isNotEmpty && query.isEmpty) {
    out.add(SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: AppColors.bgCard,
          child: FigureStrip([
            for (final f in d.figures)
              (RecordUtils.humanize(f.key), '${RecordUtils.figure(f.key, f.value)} ${d.sides[f.key] ?? ''}'.trim(),
                f.value < 0 ? AppColors.danger : null, null),
          ], columns: 2),
        ),
      ),
    ));
  }
  for (final (title, all) in d.sections) {
    final rows = <(ReportRow, int)>[];
    void add(ReportRow r, int depth) {
      rows.add((r, depth));
      // while searching, open the groups that hold a match
      final name = depth == 0 ? r.title.toLowerCase() : null; // a word may also stand in the group's name
      final inside = words.isNotEmpty && r.children.any((c) => hit(c.haystack) || name != null && !hit(name) && hit(c.haystack, name));
      if (open.contains(r) || inside) {
        for (final c in r.children) {
          if (words.isEmpty || hit(c.haystack, name)) add(c, depth + 1);
        }
      }
    }
    for (final r in all) {
      if (words.isEmpty || hit(r.haystack)) add(r, 0);
    }
    if (rows.isEmpty) continue;
    if (title.isNotEmpty) out.add(SliverToBoxAdapter(child: Material(color: AppColors.bgCard, child: SectionHeading(title))));
    out.add(SliverList.builder(
      itemCount: rows.length,
      itemBuilder: (_, i) => _ReportTile(row: rows[i].$1, depth: rows[i].$2, open: open.contains(rows[i].$1), onToggle: () => toggle(rows[i].$1)),
    ));
    out.add(const SliverToBoxAdapter(child: SizedBox(height: 8)));
  }
  return out;
}

class _ReportTile extends StatelessWidget {
  final ReportRow row;
  final int depth;
  final bool open;
  final VoidCallback onToggle;
  const _ReportTile({required this.row, required this.depth, required this.open, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    final group = row.children.isNotEmpty;
    return Material(
      color: AppColors.bgCard,
      child: InkWell(
        onTap: group ? onToggle : () => showRecordSheet(context, row.raw, row.title),
        child: Container(
          margin: EdgeInsets.only(left: 16 + depth * 16.0),
          padding: const EdgeInsets.fromLTRB(0, 11, 16, 11),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.divider))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (group)
              Padding(
                padding: const EdgeInsets.only(right: 6, top: 1),
                child: Icon(open ? Icons.expand_less : Icons.expand_more, size: 20, color: AppColors.textMuted),
              ),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                HText(row.title, maxLines: 4, style: AppText.body.copyWith(fontWeight: group || depth == 0 ? FontWeight.w600 : FontWeight.w400)),
                if (row.sub != null)
                  Padding(padding: const EdgeInsets.only(top: 2), child: HText(row.sub!, maxLines: 3, style: AppText.meta)),
              ]),
            ),
            const SizedBox(width: 12),
            RightSide(children: [
              if (row.right != null) HText(row.right!, maxLines: 1, style: AppText.amount.copyWith(fontSize: 14, color: row.negative ? AppColors.danger : null)),
              if (row.rightSub != null) Padding(padding: const EdgeInsets.only(top: 2), child: HText(row.rightSub!, maxLines: 1, style: AppText.meta)),
            ]),
          ]),
        ),
      ),
    );
  }
}
