import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../config/module_registry.dart';
import '../../services/api_service.dart';
import '../../services/offline_store.dart';
import '../../services/pins.dart';
import '../../services/record_changes.dart';
import '../../services/record_tidy.dart';
import '../../services/record_utils.dart';
import '../../theme/app_theme.dart';
import '../../widgets/flow_icons.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/highlight.dart';
import '../../widgets/pp_widgets.dart';
import '../../widgets/timeline.dart';
import '../entry/record_actions.dart';
import 'attachment_view.dart';
import 'print_view_screen.dart';
import 'record_pins.dart';
import 'session.dart';
import 'table_model.dart';
import 'table_screen.dart';

/// One record, laid out like a voucher: what it is and how much at the top,
/// then the line items, the amount breakup, the facts, files and approvals.
/// The list row shows at once; the full record fills in when it arrives.
class DetailScreen extends StatefulWidget {
  final ErpModule module;
  final Map<String, dynamic> record;
  const DetailScreen({super.key, required this.module, required this.record});
  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  late Map<String, dynamic> _data = widget.record;
  bool _loading = false, _fresh = false;
  String? _error;
  DateTime? _savedAt; // set when showing the offline copy
  List<TrailStep>? _trail;
  Object? _partsOf;
  late RowInfo _row;
  late RecordParts _view;
  final _scrolled = ValueNotifier(false); // the record's name left the screen: show it in the bar

  ErpModule get m => widget.module;

  @override
  void initState() {
    super.initState();
    _load();
    NetworkStatus.instance.backOnline.addListener(_load);
    RecordChanges.of(m.key).addListener(_load);
  }

  @override
  void dispose() {
    NetworkStatus.instance.backOnline.removeListener(_load);
    RecordChanges.of(m.key).removeListener(_load);
    _scrolled.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final id = widget.record[m.idKey];
    if (id == null) return;
    _loadTrail(id);
    if (m.detail == null) return;
    setState(() { _loading = true; _error = null; });
    try {
      DateTime? saved;
      final d = await ApiService.instance.get('${m.detail}/$id', projectScoped: false, onCached: (t) => saved = t);
      if (!mounted) return;
      final rec = d is List ? (d.isNotEmpty ? d.first : null) : d;
      setState(() {
        _savedAt = saved;
        _fresh = saved == null && rec is Map;
        if (rec is Map) _data = {...widget.record, ...Map<String, dynamic>.from(rec)};
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 401) return handleSessionExpired(context);
      setState(() => _error = e.message); // the list row stays on screen
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadTrail(Object id) async {
    if (m.history == null) return;
    try {
      final d = await ApiService.instance.get('${m.history}/$id', projectScoped: false);
      final t = TrailStep.fromHistory(d is List && d.isNotEmpty ? d.first : d);
      if (mounted && t.isNotEmpty) setState(() => _trail = t);
    } catch (_) {} // the record's own dates are used instead
  }

  @override
  Widget build(BuildContext context) {
    if (!identical(_partsOf, _data)) {
      _partsOf = _data;
      _row = RowInfo(_data, m);
      _view = RecordParts(tidyRecord(m.key, _data), {m.titleKey, m.subtitleKey, m.dateKey, m.statusKey, 'workflowStatus', 'projectName', ...m.metaKeys}.whereType<String>().toSet());
      // a lone figure that is already the headline is not a breakup
      if (_view.amounts.length == 1 && _view.amounts.first.key == m.amountKey) _view.amounts.clear();
    }
    final row = _row, view = _view;
    final hasPrint = webPrintUrl(m, _data) != null;
    final trail = _trail ?? TrailStep.fromRecord(_data);
    void open() => openDocumentView(context, m, _data, title: '${moduleTitle(m)} ${row.title}');
    return Scaffold(
      appBar: PPAppBar(
        title: moduleTitle(m),
        subtitle: projectLineFor(m, _data),
        scrolledTitle: row.title,
        scrolledSubtitle: [row.amount, row.status].whereType<String>().join(', '),
        scrolled: _scrolled,
        actions: [
          if (pinFor(m, _data, row) case final p?)
            ValueListenableBuilder(
              valueListenable: RecordPins.instance,
              builder: (context, _, __) {
                final on = RecordPins.instance.has(p.module, p.id);
                return IconButton(
                  tooltip: on ? 'Unpin' : 'Pin this record',
                  icon: Icon(on ? Icons.push_pin : Icons.push_pin_outlined, color: Colors.white, size: 21),
                  onPressed: () => toggleRecordPin(context, p),
                );
              },
            ),
          IconButton(
            tooltip: 'PDF, share or print',
            icon: const Icon(Icons.ios_share, color: Colors.white, size: 21),
            onPressed: open,
          ),
        ],
      ),
      // only for the record as the server has it now, never for an offline copy
      bottomNavigationBar: entryBases.containsKey(m.key) && _fresh ? RecordActions(module: m, record: _data) : null,
      body: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.axis == Axis.vertical) _scrolled.value = n.metrics.pixels > 64;
          return false;
        },
        child: RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: SizedBox(height: 2, child: _loading ? const LinearProgressIndicator(minHeight: 2) : null)),
            SliverToBoxAdapter(child: _Head(row: row, module: m, trail: trail, onOpen: hasPrint ? open : null)),
            if (_savedAt != null) SliverToBoxAdapter(child: SavedCopyNote(savedAt: _savedAt!)),
            if (_error != null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                  child: Text('Only the summary could be loaded. $_error', style: AppText.sub.copyWith(color: AppColors.danger)),
                ),
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 8)),
            ...view.slivers(context),
            if (trail.isNotEmpty) SliverToBoxAdapter(child: RecordTrail(trail)),
            SliverToBoxAdapter(child: SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom)),
          ],
        ),
      )),
    );
  }
}

String? projectLineFor(ErpModule m, Map<String, dynamic> r) {
  final code = r['projectCode'] ?? r['project_code'];
  final p = ApiService.instance.currentProject;
  if (code != null && p != null && '${p['projectCode']}' == '$code') return '$code, ${p['projectName'] ?? ''}';
  return code == null ? null : '$code';
}

class _Head extends StatelessWidget {
  final RowInfo row;
  final ErpModule module;
  final List<TrailStep> trail;
  final VoidCallback? onOpen;
  const _Head({required this.row, required this.module, this.trail = const [], this.onOpen});

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.bgCard,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: GestureDetector(
                    onLongPress: () {
                      Clipboard.setData(ClipboardData(text: row.title));
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Copied ${row.title}')));
                    },
                    child: HText(row.title, style: AppText.heading.copyWith(fontSize: 18)),
                  ),
                ),
                if (row.status != null) ...[
                  const SizedBox(width: 12),
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 160), child: StatusBadge(row.status!, size: 13)),
                  ),
                ],
              ]),
              if (row.subtitle != null)
                Padding(padding: const EdgeInsets.only(top: 3), child: HText(row.subtitle!, style: AppText.sub.copyWith(fontSize: 14))),
              if (row.amount != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(row.amount!, style: AppText.hero.copyWith(color: row.negative ? AppColors.danger : null)),
                  ),
                ),
              if (row.meta != null) Padding(padding: const EdgeInsets.only(top: 6), child: HText(row.meta!, style: AppText.meta.copyWith(fontSize: 13))),
              if (trail.length > 1) Padding(padding: const EdgeInsets.only(top: 18), child: _FlowBar(trail)),
            ]),
          ),
          if (onOpen != null) ...[
            Divider(height: 1, color: AppColors.divider),
            InkWell(
              onTap: onOpen,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(children: [
                  Icon(Icons.description_outlined, size: 20, color: AppColors.accent),
                  const SizedBox(width: 12),
                  Expanded(child: Text('View document', style: AppText.title.copyWith(color: AppColors.accent, fontSize: 14.5))),
                  Icon(Icons.chevron_right, size: 20, color: AppColors.accent),
                ]),
              ),
            ),
          ],
        ]),
      );
}

// ── Record body ──────────────────────────────────────────────────────────────

/// Sorts a record's fields into line items, amounts, facts, notes and files.
class RecordParts {
  final amounts = <MapEntry<String, num>>[];
  final facts = <MapEntry<String, String>>[];
  final notes = <MapEntry<String, String>>[];
  final files = <MapEntry<String, String>>[];
  final lists = <MapEntry<String, List<Map<String, dynamic>>>>[];
  final maps = <MapEntry<String, RecordParts>>[];

  RecordParts(Map<String, dynamic> data, [Set<String> skip = const {}, int depth = 0]) {
    for (final e in data.entries) {
      final k = e.key, v = e.value;
      if (skip.contains(k) || v == null || RecordUtils.isNoise(k)) continue;
      if (v is Map) {
        if (v.isEmpty || depth > 2) continue;
        final p = RecordParts(Map<String, dynamic>.from(v), const {}, depth + 1);
        if (!p.isEmpty) maps.add(MapEntry(k, p));
      } else if (v is List) {
        if (v.isEmpty) continue;
        final rows = RecordUtils.extractList(v);
        if (rows.isNotEmpty) {
          lists.add(MapEntry(k, rows));
        } else {
          _fact(k, [for (final x in v) RecordUtils.format(k, x)].join(', '));
        }
      } else if (_trailKeys.contains(k)) {
        continue; // shown under Approvals
      } else if (v is String && (v.startsWith('http://') || v.startsWith('https://'))) {
        files.add(MapEntry(k, v));
      } else if (v is num && RecordUtils.isAmount(k, v) && !(k == 'outstanding' && data.containsKey('loanNo'))) {
        if (v != 0) amounts.add(MapEntry(k, v));
      } else {
        // decimals sometimes arrive as text
        final n = v is String && RecordUtils.isMoney(k) ? num.tryParse(v) : null;
        if (n != null) {
          if (n != 0) amounts.add(MapEntry(k, n));
        } else {
          _fact(k, v is num ? RecordUtils.number(v) : RecordUtils.format(k, v).trim());
        }
      }
    }
    // "booked" and "bookedAmount" with the same figure are one fact
    final keys = {for (final a in amounts) a.key: a.value};
    amounts.removeWhere((a) =>
        !a.key.endsWith('Amount') && keys['${a.key}Amount'] == a.value || a.key == 'amount' && keys['totalAmount'] == a.value);
    amounts.sort((a, b) => _amountRank(a.key).compareTo(_amountRank(b.key)));
  }

  static const _trailKeys = {
    'createdBy', 'createdAt', 'submittedBy', 'submittedAt', 'approvedBy', 'finalApprovedAt', 'rejectedBy', 'rejectedAt',
    'updatedBy', 'updatedAt', 'created_by', 'created_at', 'updated_at',
  };

  bool get isEmpty => amounts.isEmpty && facts.isEmpty && notes.isEmpty && files.isEmpty && lists.isEmpty && maps.isEmpty;

  void _fact(String k, String v) {
    if (v.isEmpty) return;
    (v.length > 34 || v.contains('\n') ? notes : facts).add(MapEntry(RecordUtils.humanize(k), v));
  }

  /// Bill order: basic → adjustments → taxes → total.
  static int _amountRank(String key) {
    final k = key.toLowerCase();
    if (k.contains('net') || k.contains('grand')) return 9;
    if (k.contains('total')) return 8;
    if (k.contains('round')) return 6;
    if (k.contains('tds')) return 5;
    if (k.contains('gst')) return 4;
    if (k.contains('discount') || k.contains('deduct')) return 3;
    if (k.contains('basic') || k.contains('taxable')) return 1;
    return 2;
  }

  List<Widget> slivers(BuildContext context) => [
        for (final l in lists) ItemListSliver(title: RecordUtils.humanize(l.key), rows: l.value),
        if (amounts.isNotEmpty) SliverToBoxAdapter(child: _amountSection()),
        if (facts.isNotEmpty || notes.isNotEmpty) SliverToBoxAdapter(child: factSection('Details')),
        for (final e in maps) ...[
          if (!(e.value.facts.isEmpty && e.value.notes.isEmpty && e.value.amounts.isEmpty))
            SliverToBoxAdapter(child: e.value.factSection(RecordUtils.humanize(e.key), withAmounts: true)),
          for (final l in e.value.lists)
            ItemListSliver(title: '${RecordUtils.humanize(e.key)}: ${RecordUtils.humanize(l.key)}', rows: l.value),
          for (final n in e.value.maps) SliverToBoxAdapter(child: n.value.factSection(RecordUtils.humanize(n.key), withAmounts: true)),
        ],
        if (files.isNotEmpty) SliverToBoxAdapter(child: _fileSection(context)),
      ];

  Widget _amountSection() {
    final last = _amountRank(amounts.last.key) >= 8;
    return SectionCard(
      title: 'Amount',
      child: Column(children: [
        for (var i = 0; i < amounts.length; i++) ...[
          if (last && i == amounts.length - 1 && i > 0)
            Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Divider(height: 1, color: AppColors.divider)),
          FactRow(RecordUtils.humanize(amounts[i].key), RecordUtils.money(amounts[i].value), strong: last && i == amounts.length - 1),
        ],
      ]),
    );
  }

  Widget factSection(String title, {bool withAmounts = false}) => SectionCard(
        title: title,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FactGrid(facts),
          if (withAmounts)
            for (final a in amounts) FactRow(RecordUtils.humanize(a.key), RecordUtils.money(a.value)),
          for (final n in notes)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(n.key, style: AppText.sub),
                const SizedBox(height: 2),
                HText(n.value.replaceAll(RegExp(r'<[^>]+>'), ' ').trim(), style: AppText.body),
              ]),
            ),
        ]),
      );

  Widget _fileSection(BuildContext context) => SectionCard(
        title: 'Files',
        padding: const EdgeInsets.only(bottom: 4),
        child: Column(children: [
          for (final f in files)
            ListTile(
              leading: Icon(isImageUrl(f.value) ? Icons.image_outlined : Icons.attach_file, color: AppColors.accent),
              title: Text(RecordUtils.humanize(f.key)),
              subtitle: Text(fileNameOf(f.value), maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: const Icon(Icons.chevron_right, size: 20),
              onTap: () => openAttachment(context, f.value, RecordUtils.humanize(f.key)),
            ),
        ]),
      );
}

/// Line items (bill rows, GRN materials, journal lines…). Built as you scroll,
/// so a 300-line order opens as fast as a 3-line one.
class ItemListSliver extends StatefulWidget {
  final String title;
  final List<Map<String, dynamic>> rows;
  const ItemListSliver({super.key, required this.title, required this.rows});
  @override
  State<ItemListSliver> createState() => _ItemListSliverState();
}

class _ItemListSliverState extends State<ItemListSliver> {
  String get title => widget.title;
  List<Map<String, dynamic>> get rows => widget.rows;

  // worked out once per set of lines, not on every rebuild of the page
  List<num?> _sums = const [];
  num _total = 0;
  bool _share = false, _table = false;
  String _name = '';

  @override
  void initState() {
    super.initState();
    _work();
  }

  @override
  void didUpdateWidget(ItemListSliver old) {
    super.didUpdateWidget(old);
    if (!identical(old.rows, rows)) _work();
  }

  void _work() {
    // shares only mean something when every line counts the same way
    _sums = [for (final r in rows) ItemRow.amountOf(r)];
    final dr = rows.any((r) => (ItemRow._n(r['debitAmount']) ?? 0) != 0), cr = rows.any((r) => (ItemRow._n(r['creditAmount']) ?? 0) != 0);
    _total = _sums.fold<num>(0, (a, v) => a + (v ?? 0));
    _share = rows.length > 1 && _total > 0 && _sums.every((v) => (v ?? 0) >= 0) && !(dr && cr);
    _name = _nameKey;
    _table = TableModel(rows, _name).cols.length > 2;
  }

  /// The field that names each line, for the table's fixed column.
  String get _nameKey {
    for (final k in [...ItemRow._names, ...ItemRow._codes]) { if (rows.any((r) => r[k] is String && '${r[k]}'.trim().isNotEmpty)) return k; }
    return RecordUtils.titleKey(rows.first) ?? rows.first.keys.first;
  }

  @override
  Widget build(BuildContext context) {
    return SliverMainAxisGroup(slivers: [
      // stays while its lines pass by, so the table is always one tap away
      PinnedHeaderSliver(
        child: Material(
          color: AppColors.bgCard,
          child: SectionHeading(
            '$title (${rows.length})',
            actionLabel: _table ? 'Full table' : null,
            onAction: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TableScreen(title: title, rows: rows, nameKey: _name))),
          ),
        ),
      ),
      SliverList.builder(
        itemCount: rows.length,
        itemBuilder: (_, i) => ItemRow(rows[i], no: rows.length > 1 ? i + 1 : null, share: _share ? (_sums[i] ?? 0) / _total : null, last: i == rows.length - 1),
      ),
      if (_share)
        SliverToBoxAdapter(
          child: Material(
            color: AppColors.bgCard,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Row(children: [
                Expanded(child: Text('${rows.length} lines', style: AppText.sub)),
                Text(RecordUtils.money(_total), style: AppText.amount),
              ]),
            ),
          ),
        ),
      const SliverToBoxAdapter(child: SizedBox(height: 8)),
    ]);
  }
}

/// One line. Its lower rule is inked as far as its share of the total, so the
/// lines that make up the bill stand out without another box or column.
class ItemRow extends StatelessWidget {
  final Map<String, dynamic> item;
  final bool last;
  final int? no;
  final double? share;
  const ItemRow(this.item, {super.key, this.last = false, this.no, this.share});

  static num? amountOf(Map<String, dynamic> r) {
    for (final k in _amt) {
      final n = _n(r[k]);
      if (n != null && n != 0) return n;
    }
    return null;
  }

  static const _names = [
    'itemName', 'assetName', 'fullName', 'accountName', 'ccName', 'headName', 'activityName', 'name', 'title', 'label',
    'task_name', 'termType', 'description', 'shortDescription', 'particulars', 'dcNo', 'serviceDescription', 'txnLabel', 'item_name',
  ];
  static const _codes = ['itemCode', 'ccCode', 'accountCode', 'vendorCode', 'manCode', 'assetCode', 'assetDisplayCode', 'unitTag', 'batchNo', 'hsnSac', 'percent', 'category'];
  static const _qty = [
    'currentReceivedQty', 'issueQty', 'currentQty', 'qty', 'quantity', 'requestedQty', 'dispatchedQty', 'claimQty', 'certifiedQty', 'totalWorkingHr', 'qtyReceived',
  ];
  static const _amt = ['amount', 'currentAmount', 'totalAmount', 'basicAmount', 'gstAmount', 'debitAmount', 'creditAmount', 'budgetAmount', 'total', 'net_pay', 'cost'];

  static dynamic _pick(Map<String, dynamic> r, List<String> keys) {
    for (final k in keys) {
      final v = r[k];
      if (v != null && v is! Map && v is! List && '$v'.trim().isNotEmpty) return v;
    }
    return null;
  }

  static num? _n(dynamic v) => v is num ? v : num.tryParse('${v ?? ''}');

  @override
  Widget build(BuildContext context) {
    final code = _pick(item, _codes);
    var name = '${_pick(item, _names) ?? code ?? RecordUtils.text(item, RecordUtils.titleKey(item))}'.trim();
    if (name.isEmpty) name = '${_pick(item, const ['projectName', 'projectCode', 'note', 'remarks']) ?? RecordUtils.text(item, RecordUtils.dateKey(item))}'.trim();
    if (name.isEmpty) name = 'Entry';
    final qty = _n(_pick(item, _qty)), rate = _n(item['rate']);
    final unit = _pick(item, const ['itemUnit', 'unit', 'uom', 'unitName']);
    num? amt;
    String? side;
    for (final k in _amt) {
      final n = _n(item[k]);
      if (n != null && n != 0) {
        amt = n;
        if (k == 'debitAmount') side = 'Dr';
        if (k == 'creditAmount') side = 'Cr';
        break;
      }
    }
    final q = qty == null ? null : '${RecordUtils.number(qty)}${unit == null ? '' : ' $unit'}';
    final big = share != null && share! >= 0.03; // a smaller share is a speck, not information
    final sub = [
      if (code != null && '$code' != name) '$code',
      if ('${item['reason'] ?? ''}'.trim() case final why when why.isNotEmpty && why != name) why, // why a note is made
      if (q != null && amt != null) rate == null ? q : '$q × ${RecordUtils.money(rate)}',
    ].join(', ');
    return Material(
      color: AppColors.bgCard,
      child: InkWell(
        onTap: () => showRecordSheet(context, item, name),
        child: CustomPaint(
          foregroundPainter: _ShareRule(no == null ? 16 : 44, big ? share : null, share != null || !last ? AppColors.divider : null, AppColors.accent),
          child: Padding(
          padding: EdgeInsets.fromLTRB(no == null ? 16 : 0, 11, 16, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (no != null)
              SizedBox(width: 44, child: Padding(padding: const EdgeInsets.only(left: 16, top: 2), child: Text('$no', maxLines: 1, style: AppText.meta))),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: HText(name.replaceAll(RegExp(r'<[^>]+>'), ' ').trim(), style: AppText.body.copyWith(fontWeight: FontWeight.w500))),
                  const SizedBox(width: 12),
                  if (amt != null)
                    _right(context, '${RecordUtils.money(amt)}${side == null ? '' : ' $side'}')
                  else if (q != null)
                    _right(context, q),
                ]),
                // the second line has the full width, so quantity and rate are never cut
                if (sub.isNotEmpty || big)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: HText(sub, style: AppText.meta)),
                      if (big) Text('${(share! * 100).round()}%', style: AppText.meta),
                    ]),
                  ),
              ]),
            ),
          ]),
        )),
      ),
    );
  }
}

/// The figure at the end of a line: half the width at most, set smaller when it
/// is longer than that, never cut.
Widget _right(BuildContext context, String s) => ConstrainedBox(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.5),
      child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: Text(s, maxLines: 1, style: AppText.amount.copyWith(fontSize: 14))),
    );

class _ShareRule extends CustomPainter {
  final double from;
  final double? share;
  final Color? line;
  final Color ink;
  const _ShareRule(this.from, this.share, this.line, this.ink);

  @override
  void paint(Canvas canvas, Size size) {
    if (line == null) return;
    final y = size.height - 0.5, w = size.width - from - 16;
    canvas.drawLine(Offset(from, y), Offset(size.width, y), Paint()..color = line!..strokeWidth = 1);
    if (share case final v? when v > 0) canvas.drawLine(Offset(from, y - 0.5), Offset(from + w * v.clamp(0.0, 1.0), y - 0.5), Paint()..color = ink..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_ShareRule o) => o.share != share || o.line != line || o.ink != ink || o.from != from;
}

/// All fields of one line, in a bottom sheet.
void showRecordSheet(BuildContext context, Map<String, dynamic> r, String title) {
  final parts = RecordParts(r);
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.bgCard,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.94,
      builder: (context, ctrl) => CustomScrollView(controller: ctrl, slivers: [
        const SliverToBoxAdapter(child: SheetHandle()),
        SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 4), child: Text(title, style: AppText.heading))),
        ...parts.slivers(context),
        SliverToBoxAdapter(child: SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom)),
      ]),
    ),
  );
}

/// Any JSON object as sections (reports without a layout of their own).
class FieldsView extends StatelessWidget {
  final Map<String, dynamic> data;
  final String title;
  const FieldsView({super.key, required this.data, this.title = 'Details'});

  @override
  Widget build(BuildContext context) {
    final p = RecordParts(data);
    return CustomScrollView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      slivers: p.slivers(context),
    );
  }
}

// ── Approvals ────────────────────────────────────────────────────────────────

class TrailStep {
  final String label;
  final String? by, note;
  final DateTime? at;
  final StatusTone tone;
  final bool done;
  final FlowKind kind;
  final int? level;
  const TrailStep(this.label, {this.by, this.at, this.note, this.tone = StatusTone.neutral, this.done = true, this.kind = FlowKind.edited, this.level});

  static const _labels = {
    'CREATE': 'Created', 'DRAFT': 'Draft saved', 'SUBMIT': 'Submitted', 'RESUBMIT': 'Submitted again', 'APPROVE': 'Approved',
    'FINAL_APPROVE': 'Final approval', 'REJECT': 'Rejected', 'REBACK': 'Sent back', 'EDIT': 'Edited', 'UPDATE': 'Edited', 'CANCEL': 'Cancelled',
    'REBACK_REQUEST': 'Reback requested', 'REBACK_REQUEST_ACCEPTED': 'Reback request accepted', 'REBACK_REQUEST_DECLINED': 'Reback request declined',
    'REBACK_REQUEST_CANCELLED': 'Reback request cancelled',
  };

  static StatusTone _toneOf(String a) => a.contains('APPROVE') || a == 'REBACK_REQUEST_ACCEPTED'
      ? StatusTone.good
      : a == 'REJECT' || a == 'REBACK' || a == 'CANCEL' || a == 'REBACK_REQUEST_DECLINED'
          ? StatusTone.bad
          : StatusTone.neutral;

  /// `{history: [{action, level, comments, actionBy, createdAt}], approvalSteps: [...]}`
  static List<TrailStep> fromHistory(dynamic d) {
    if (d is! Map) return const [];
    final out = <TrailStep>[];
    for (final h in RecordUtils.extractList(d['history'])) {
      final a = '${h['action'] ?? ''}'.toUpperCase();
      final level = h['level'];
      out.add(TrailStep(
        '${_labels[a] ?? RecordUtils.humanize(a.toLowerCase())}${a == 'APPROVE' && level != null ? ', level $level' : ''}',
        by: _s(h['actionBy'] ?? h['by']), at: RecordUtils.parseStamp(h['createdAt'] ?? h['at']), note: _s(h['comments']), tone: _toneOf(a), kind: FlowKind.ofAction(a)));
    }
    out.sort((a, b) => (a.at ?? DateTime(0)).compareTo(b.at ?? DateTime(0)));
    final status = '${d['workflowStatus'] ?? ''}'.toLowerCase();
    if (status == 'submitted' || status.contains('progress') || status.contains('pending')) {
      for (final s in RecordUtils.extractList(d['approvalSteps'])) {
        final st = '${s['status'] ?? ''}'.toLowerCase();
        if (st == 'pending' || st == 'not reached' || st == 'not_reached' || st.isEmpty) {
          out.add(TrailStep(st == 'pending' ? 'Waiting for level ${s['level'] ?? ''}' : 'Level ${s['level'] ?? ''}',
              by: _s(s['approver'] is Map ? s['approver']['username'] : s['approver']), tone: StatusTone.waiting, done: false, kind: FlowKind.waiting, level: s['level'] is num ? (s['level'] as num).toInt() : int.tryParse('${s['level']}')));
        }
      }
    }
    return out;
  }

  /// From createdBy / submittedAt / … when there is no history.
  static List<TrailStep> fromRecord(Map<String, dynamic> r) {
    DateTime? at(String k) => RecordUtils.parseStamp(r[k]);
    String? by(String k) { final v = _s(r[k]); return v != null && int.tryParse(v) != null ? null : v; }
    final st = '${r['workflowStatus'] ?? ''}'.toLowerCase();
    return [
      if (at('createdAt') != null || by('createdBy') != null) TrailStep('Created', by: by('createdBy'), at: at('createdAt'), kind: FlowKind.created),
      if (at('submittedAt') != null) TrailStep('Submitted', by: by('submittedBy'), at: at('submittedAt'), kind: FlowKind.submitted),
      if (st == 'approved' && at('finalApprovedAt') != null) TrailStep('Final approval', by: by('approvedBy'), at: at('finalApprovedAt'), tone: StatusTone.good, kind: FlowKind.finalApproved),
      if ((st == 'rejected' || st == 'reback') && at('rejectedAt') != null)
        TrailStep(st == 'reback' ? 'Sent back' : 'Rejected', by: by('rejectedBy'), at: at('rejectedAt'), tone: StatusTone.bad, kind: st == 'reback' ? FlowKind.sentBack : FlowKind.rejected),
    ];
  }

  static String? _s(dynamic v) => v == null || '$v'.trim().isEmpty ? null : '$v'.trim();
}

/// How far the document has come: one bar per step, and where it is now.
class _FlowBar extends StatelessWidget {
  final List<TrailStep> steps;
  const _FlowBar(this.steps);

  @override
  Widget build(BuildContext context) {
    final next = steps.where((s) => !s.done).firstOrNull;
    final now = next ?? steps.last;
    final c = next != null ? AppColors.warning : now.tone == StatusTone.neutral ? AppColors.textSecondary : toneColor(now.tone);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        for (final (i, s) in steps.take(12).indexed) ...[
          if (i > 0) const SizedBox(width: 3),
          Expanded(
            child: Container(
              height: 4,
              color: identical(s, next) ? AppColors.warning : !s.done ? AppColors.divider : s.tone == StatusTone.bad ? AppColors.danger : AppColors.success,
            ),
          ),
        ],
      ]),
      const SizedBox(height: 7),
      Text([now.label, if (now.by != null) now.by!, if (next == null && now.at != null) RecordUtils.format('date', now.at!.toIso8601String())].join(', '),
          maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.meta.copyWith(color: c, fontWeight: FontWeight.w600)),
    ]);
  }
}

/// Short facts two to a row, label above value; long ones across the page.
class FactGrid extends StatelessWidget {
  final List<MapEntry<String, String>> facts;
  const FactGrid(this.facts, {super.key});

  @override
  Widget build(BuildContext context) {
    final big = MediaQuery.textScalerOf(context).scale(10) > 12; // large text: one per row
    final rows = <List<MapEntry<String, String>>>[];
    for (final f in facts) {
      final short = !big && f.value.length <= 18 && f.key.length <= 22;
      if (short && rows.isNotEmpty && rows.last.length == 1 && rows.last.first.value.length <= 18 && rows.last.first.key.length <= 22) {
        rows.last.add(f);
      } else {
        rows.add([f]);
      }
    }
    Widget cell(MapEntry<String, String> f) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(f.key, style: AppText.meta),
            const SizedBox(height: 2),
            HText(f.value, style: AppText.body.copyWith(fontWeight: FontWeight.w500, height: 1.3)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final r in rows)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final f in r) Expanded(child: cell(f)),
          if (r.length == 1 && r.first.value.length <= 18 && !big) const Expanded(child: SizedBox()),
        ]),
    ]);
  }
}

/// Approvals and other events of a record.
class RecordTrail extends StatelessWidget {
  final List<TrailStep> steps;
  const RecordTrail(this.steps, {super.key});

  /// The whole story in one line: "Approved in 2 days 4 h".
  (String, Color)? get _summary {
    final first = steps.first.at, last = steps.lastWhere((s) => s.done, orElse: () => steps.first);
    final next = steps.where((s) => !s.done).firstOrNull;
    if (next != null) {
      return ('${next.label}${next.by == null ? '' : ' with ${next.by}'}${last.at == null ? '' : ', ${spanText(DateTime.now().difference(last.at!))}'}', AppColors.warning);
    }
    if (steps.length < 2 || first == null || last.at == null || last.tone == StatusTone.neutral) return null;
    return ('${last.tone == StatusTone.good ? 'Approved' : last.label} in ${spanText(last.at!.difference(first))}', toneColor(last.tone));
  }

  @override
  Widget build(BuildContext context) => SectionCard(
        title: steps.any((s) => s.label != 'Created') ? 'Approvals' : 'History',
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_summary case final s?)
            Padding(padding: const EdgeInsets.only(bottom: 14), child: Text(s.$1, style: AppText.title.copyWith(color: s.$2))),
          Timeline([for (final s in steps) TimelineEntry(s.label, by: s.by, at: s.at, note: s.note, done: s.done, kind: s.kind, level: s.level)]),
        ]),
      );
}
