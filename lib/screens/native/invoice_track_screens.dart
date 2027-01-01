import 'dart:async';
import 'package:flutter/material.dart';
import '../../config/module_registry.dart';
import '../../services/api_service.dart';
import '../../services/invoice_report_pdf.dart';
import '../../services/invoice_track.dart';
import '../../services/offline_store.dart';
import '../../services/record_utils.dart';
import '../../theme/app_theme.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/highlight.dart';
import '../../widgets/paged_rows.dart';
import '../../widgets/pp_widgets.dart';
import '../common/detail_screen.dart';
import '../common/list_screen.dart';
import '../common/period_filter.dart';
import '../common/print_view_screen.dart';
import '../common/session.dart';

typedef TrackFetch = Future<PageData> Function(TrackWords w, TrackQuery q, int page, int limit);

/// Sale / Purchases: the records, and the report of what was paid and what remains.
class InvoiceTabsScreen extends StatelessWidget {
  final ErpModule module;
  const InvoiceTabsScreen({super.key, required this.module});

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: PPAppBar(title: module.title, subtitle: projectLine(module), actions: [PinAction(module)]),
          body: Column(children: [
            PPTabs(['${trackWordsOf(module.key)!.invoice}s', 'Report']),
            Expanded(child: TabBarView(children: [ModuleListBody(module: module), InvoiceTrackBody(words: trackWordsOf(module.key)!)])),
          ]),
        ),
      );
}

Color _tone(dynamic status) => switch (status) {
      'paid' => AppColors.success, 'part' => AppColors.warning, 'waiting' => AppColors.accent, _ => AppColors.danger,
    };

/// Where an invoice stands. Only a settled one has the tick.
class _State extends StatelessWidget {
  final dynamic status;
  final TrackWords words;
  final double size;
  const _State(this.status, this.words, {this.size = 12});

  @override
  Widget build(BuildContext context) => status == 'paid'
      ? StatusBadge(words.status[status]!, color: _tone(status), size: size)
      : HText(words.status[status] ?? '', maxLines: 1, style: TextStyle(color: _tone(status), fontSize: size, height: 1.3, fontWeight: FontWeight.w600));
}

void _openRecord(BuildContext context, (String, Object)? link) {
  final m = link == null ? null : moduleByKey(link.$1);
  if (m == null) return;
  Navigator.push(context, MaterialPageRoute(builder: (_) => DetailScreen(module: m, record: {m.idKey: link!.$2})));
}

/// Searching, filtering and adding up are done by the server, over every invoice; rows come as you scroll.
class InvoiceTrackBody extends StatefulWidget {
  final TrackWords words;
  final TrackFetch fetch;
  const InvoiceTrackBody({super.key, required this.words, this.fetch = fetchTrack});
  @override
  State<InvoiceTrackBody> createState() => _InvoiceTrackBodyState();
}

class _InvoiceTrackBodyState extends State<InvoiceTrackBody> with AutomaticKeepAliveClientMixin, PagedRows<InvoiceTrackBody> {
  final _search = TextEditingController(), _scroll = ScrollController();
  Timer? _debounce;
  TrackQuery _q = const TrackQuery();
  Period? _period;
  Map<String, dynamic> _summary = const {}, _counts = const {};
  Map<String, Map<String, dynamic>> _periods = const {};
  bool _loading = true, _busy = false;
  String? _error;
  DateTime? _savedAt;

  TrackWords get w => widget.words;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
    NetworkStatus.instance.backOnline.addListener(_load);
  }

  @override
  void dispose() {
    NetworkStatus.instance.backOnline.removeListener(_load);
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Future<PageData> fetchPage(int page, int limit) => widget.fetch(w, _q, page, limit);

  Future<void> _load({bool fromStart = false}) async {
    setState(() { _error = null; _busy = true; });
    try {
      final p = await reloadRows(fromStart: fromStart);
      if (p == null || !mounted) return; // a newer search has taken over
      final d = p.data is Map ? p.data as Map : const {};
      setState(() {
        _summary = Map<String, dynamic>.from(d['summary'] as Map? ?? {});
        _counts = Map<String, dynamic>.from(d['counts'] as Map? ?? {});
        _periods = {for (final x in trackMaps(d['periods'])) '${x['from']}': x};
        _savedAt = p.savedAt;
        _loading = _busy = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 401) return handleSessionExpired(context);
      setState(() { _error = e.message; _loading = _busy = false; });
    } catch (e) {
      if (mounted) setState(() { _error = '$e'; _loading = _busy = false; });
    }
  }

  void _ask(TrackQuery q) {
    _q = q;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _load(fromStart: true);
  }

  TrackQuery _with({String? search, String? by, (String?,)? status}) => TrackQuery(
      search: search ?? _q.search, by: by ?? _q.by, status: status == null ? _q.status : status.$1, from: _period?.from, to: _period?.to);

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () { if (mounted && v.trim() != _q.search) _ask(_with(search: v.trim())); });
  }

  Future<void> _pickPeriod() async {
    FocusScope.of(context).unfocus();
    final p = await pickPeriod(context, _period, null);
    if (p == null || !mounted) return;
    _period = p.$1;
    _ask(_with());
  }

  void _clear() {
    _debounce?.cancel();
    _search.clear();
    _period = null;
    _ask(TrackQuery(by: _q.by));
  }

  void _share() {
    final q = _q, project = ApiService.instance.projectCode;
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => PdfViewScreen(
        title: w.title, fileName: '${w.title.replaceAll(' ', '_')}.pdf',
        makePdf: () async => buildInvoiceReportPdf(w, q, await fetchWholeTrack(w, q), project: project),
      ),
    ));
  }

  // ── build ──

  String _label(String code) => '${w.status[code]} ${_counts[code] ?? 0}';

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_error != null && rows.isEmpty && !_q.narrows) return LoadFailed(what: w.title, message: _error, onRetry: _load);
    final labels = {for (final k in w.status.keys) if (_counts[k] != null && (_counts[k] != 0 || _q.status == k)) k: _label(k)};
    return Column(children: [
      Material(
        color: AppColors.bgCard,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
            child: Row(children: [
              Expanded(child: SearchField(controller: _search, hint: '${w.invoice}, order, ${w.party.toLowerCase()}, UTR', onChanged: _onSearch, busy: _busy && !_loading)),
              IconButton(
                tooltip: 'Dates',
                visualDensity: VisualDensity.compact,
                onPressed: _loading ? null : _pickPeriod,
                icon: Badge(isLabelVisible: _period != null, smallSize: 7, backgroundColor: AppColors.accent, child: Icon(Icons.calendar_today_outlined, size: 20, color: _period == null ? AppColors.textSecondary : AppColors.accent)),
              ),
              IconButton(
                tooltip: 'PDF, share or print',
                visualDensity: VisualDensity.compact,
                onPressed: rows.isEmpty ? null : _share,
                icon: Icon(Icons.ios_share, size: 21, color: rows.isEmpty ? AppColors.textMuted : AppColors.textSecondary),
              ),
            ]),
          ),
          if (labels.length > 1 || _q.status != null)
            FilterStrip(
              options: labels.values.toList(),
              selected: _q.status == null ? null : labels[_q.status],
              onChanged: (l) => _ask(_with(status: (labels.entries.where((e) => e.value == l).firstOrNull?.key,))),
            ),
          Divider(height: 1, color: AppColors.divider),
        ]),
      ),
      if (_savedAt != null) SavedCopyNote(savedAt: _savedAt!),
      Expanded(
        child: FadeIn(
          when: !_loading,
          before: const SkeletonRows(rows: 12),
          child: () => SearchScope(words: SearchScope.split(_q.search.toLowerCase()), child: _list()),
        ),
      ),
    ]);
  }

  /// Rows already built. Handing the same widget back tells Flutter there is nothing to do, so the next page
  /// only costs its own rows. They stay valid for one theme, search, grouping and text size.
  final _cells = Map<Map<String, dynamic>, Widget>.identity();
  Object? _cellsFor;

  Widget _cell(int i) {
    final r = rows[i], p = _periods['${r['period']}'];
    final row = TrackRow(row: r, words: w, onTap: () => _open(r));
    if (p == null || (i > 0 && rows[i - 1]['period'] == r['period'])) return row;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_PeriodHeading(p, _q.by, w), row]);
  }

  Widget _list() {
    final now = (AppColors.palette.id, _q.search, _q.by, _periods, MediaQuery.textScalerOf(context));
    if (_cellsFor != now) {
      _cellsFor = now;
      _cells.clear();
    }
    return LoadMore(
        onMore: loadMoreRows,
        child: RefreshIndicator(
          onRefresh: _load,
          child: Scrollbar(
            controller: _scroll,
            child: ListView.builder(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
              itemCount: rows.isEmpty ? 2 : rows.length + 2,
              itemBuilder: (context, i) {
                if (i == 0) return _Summary(words: w, sum: _summary, by: _q.by, period: _period?.label, onBy: (by) => _ask(_with(by: by)), onReconcile: _reconcile);
                if (rows.isEmpty) return _empty();
                if (i == rows.length + 1) return moreFooter();
                return _cells[rows[i - 1]] ??= _cell(i - 1);
              },
            ),
          ),
        ),
      );
  }

  Widget _empty() => Padding(
        padding: const EdgeInsets.only(top: 48),
        child: EmptyState(
          icon: _q.narrows ? Icons.search_off_outlined : Icons.inbox_outlined,
          title: _error != null ? 'Could not search' : _q.narrows ? 'No matching ${w.invoice.toLowerCase()}s' : 'No approved ${w.invoice.toLowerCase()}s yet',
          message: _error ?? (_q.narrows ? 'Check the spelling, or clear the search and filters.' : null),
          action: _q.narrows ? TextButton(onPressed: _clear, child: const Text('Show all')) : null,
        ),
      );

  void _open(Map<String, dynamic> r) => Navigator.push(context, MaterialPageRoute(
      builder: (_) => SearchScope(words: SearchScope.split(_q.search.toLowerCase()), child: InvoiceTrackScreen(row: r, words: w))));

  void _reconcile() => Navigator.push(context, MaterialPageRoute(builder: (_) => ReconcileScreen(words: w)));
}

/// What remains, and where the rest went.
class _Summary extends StatelessWidget {
  final TrackWords words;
  final Map<String, dynamic> sum;
  final String by;
  final String? period;
  final ValueChanged<String> onBy;
  final VoidCallback onReconcile;
  const _Summary({required this.words, required this.sum, required this.by, this.period, required this.onBy, required this.onReconcile});

  @override
  Widget build(BuildContext context) {
    String money(String k) => RecordUtils.money(trackNum(sum[k]));
    return Material(
      color: AppColors.bgCard,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FittedBox(fit: BoxFit.scaleDown, child: Text(money('remaining'), style: AppText.hero)),
            const SizedBox(height: 2),
            Text([words.remaining, words.count(trackNum(sum['count'])), if (period != null) period!].join(', '), style: AppText.meta),
          ]),
        ),
        Divider(height: 1, color: AppColors.divider),
        FigureStrip(columns: 2, [
          ('Total', money('total'), null, null), (words.paid, money('paid'), null, null),
          ('Notes, TDS, advances', money('adjusted'), null, null), ('Waiting approval', money('waiting'), null, null),
        ]),
        Divider(height: 1, color: AppColors.divider),
        Row(children: [
          const SizedBox(width: 6),
          for (final (v, l) in const [('month', 'Monthly'), ('week', 'Weekly')])
            Semantics(
              selected: v == by,
              child: TextButton(
                onPressed: v == by ? () {} : () => onBy(v),
                style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10), minimumSize: const Size(48, 44)),
                child: Text(l, style: TextStyle(fontSize: 13.5, fontWeight: v == by ? FontWeight.w700 : FontWeight.w500, color: v == by ? AppColors.textPrimary : AppColors.textMuted)),
              ),
            ),
          const Spacer(),
          TextButton(
            onPressed: onReconcile,
            style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 16), minimumSize: const Size(48, 44), textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
            child: const Text('Reconcile'),
          ),
        ]),
      ]),
    );
  }
}

class _PeriodHeading extends StatelessWidget {
  final Map<String, dynamic> p;
  final String by;
  final TrackWords w;
  const _PeriodHeading(this.p, this.by, this.w);

  @override
  Widget build(BuildContext context) {
    final style = AppText.meta.copyWith(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textSecondary);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: Text('${periodName(p, by)}, ${w.count(trackNum(p['count']))}', style: style)),
        const SizedBox(width: 12),
        Text(RecordUtils.money(trackNum(p['remaining'])), style: style),
      ]),
    );
  }
}

/// One invoice. The line under it is inked as far as it is settled.
class TrackRow extends StatelessWidget {
  final Map<String, dynamic> row;
  final TrackWords words;
  final VoidCallback? onTap;
  const TrackRow({super.key, required this.row, required this.words, this.onTap});

  @override
  Widget build(BuildContext context) {
    final total = trackNum(row['total']), settled = trackNum(row['paid']) + trackNum(row['adjusted']), days = trackNum(row['days']);
    return Material(
      color: AppColors.bgCard,
      child: InkWell(
        onTap: onTap,
        child: CustomPaint(
          foregroundPainter: _PaidRule(total > 0 ? settled / total : 0, AppColors.divider, AppColors.success),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 13),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    HText('${row['invoiceNo'] ?? ''}', maxLines: 2, style: AppText.title),
                    Padding(padding: const EdgeInsets.only(top: 2), child: HText('${row['partyName'] ?? ''}', maxLines: 2, style: AppText.sub)),
                  ]),
                ),
                const SizedBox(width: 12),
                RightSide(children: [
                  HText(RecordUtils.money(trackNum(row[row['status'] == 'paid' ? 'total' : 'remaining'])), maxLines: 1, style: AppText.amount),
                  Padding(padding: const EdgeInsets.only(top: 4), child: _State(row['status'], words)),
                ]),
              ]),
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: HText([trackMeta(row, words), if (days > 0) '$days days'].join(', '), maxLines: 2, style: AppText.meta),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _PaidRule extends CustomPainter {
  final double share;
  final Color line, ink;
  const _PaidRule(num share, this.line, this.ink) : share = share + 0.0;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height - 0.5;
    canvas.drawLine(Offset(16, y), Offset(size.width, y), Paint()..color = line..strokeWidth = 1);
    if (share > 0) canvas.drawLine(Offset(16, y - 0.5), Offset(16 + (size.width - 32) * share.clamp(0.0, 1.0), y - 0.5), Paint()..color = ink..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(_PaidRule o) => o.share != share || o.line != line || o.ink != ink;
}

/// One invoice: every document that settled it, from which account, and what remains.
class InvoiceTrackScreen extends StatelessWidget {
  final Map<String, dynamic> row;
  final TrackWords words;
  const InvoiceTrackScreen({super.key, required this.row, required this.words});

  @override
  Widget build(BuildContext context) {
    final entries = [for (final e in trackMaps(row['entries'])) TrackEntry(e, words)], order = trackMaps(row['orders']).firstOrNull;
    String money(String k) => RecordUtils.money(trackNum(row[k]));
    String both(dynamic no, dynamic day) => [if (no != null && '$no'.isNotEmpty) '$no', trackDay(day)].where((x) => x.isNotEmpty).join(', ');
    final numbers = [
      ('${words.invoice} No', both(row['invoiceNo'], row['invoiceDate'])), ('Order No', both(trackOrders(row), order?['orderDate'])),
      if (words.isSale) ...[('Sale Order (ERP)', '${row['erpOrderNo'] ?? ''}'), ('Certified Bill No', '${row['sourceNo'] ?? ''}')]
      else ...[('System Bill No', both(row['erpNo'], row['erpDate'])), ('BRR No', '${row['sourceNo'] ?? ''}')],
    ];
    return Scaffold(
      appBar: PPAppBar(title: '${words.invoice} ${row['invoiceNo'] ?? ''}', subtitle: '${row['partyName'] ?? ''}'),
      body: ListView(padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom), children: [
        Material(
          color: AppColors.bgCard,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  FittedBox(fit: BoxFit.scaleDown, child: Text(money('remaining'), style: AppText.hero)),
                  const SizedBox(height: 2),
                  Text('${words.remaining} of ${money('total')}', style: AppText.meta),
                ]),
              ),
              const SizedBox(width: 12),
              Padding(padding: const EdgeInsets.only(top: 8), child: _State(row['status'], words, size: 13)),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        SectionCard(
          title: 'How it was settled',
          padding: EdgeInsets.zero,
          child: entries.isEmpty
              ? Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: Text('Nothing ${words.paid.toLowerCase()} yet.', style: AppText.sub))
              : Column(children: [
                  for (final (i, e) in entries.indexed) _EntryRow(e, last: i == entries.length - 1, onTap: e.link == null ? null : () => _openRecord(context, e.link)),
                ]),
        ),
        SectionCard(
          title: 'Amount',
          child: Column(children: [
            FactRow('${words.invoice} amount', money('total')),
            FactRow(words.paid, money('paid')),
            if (trackNum(row['adjusted']) != 0) FactRow('Notes, TDS, advances', money('adjusted')),
            if (trackNum(row['waiting']) != 0) FactRow('Waiting approval', money('waiting')),
            FactRow('Remaining', money('remaining'), strong: true),
          ]),
        ),
        SectionCard(
          title: 'Details',
          actionLabel: 'Open ${words.invoice.toLowerCase()}',
          onAction: () => _openRecord(context, (words.isSale ? 'sale' : 'purchases', row['id'] as Object)),
          child: Column(children: [for (final (l, v) in numbers) if (v.isNotEmpty) FactRow(l, v)]),
        ),
      ]),
    );
  }
}

class _EntryRow extends StatelessWidget {
  final TrackEntry e;
  final bool last;
  final VoidCallback? onTap;
  const _EntryRow(this.e, {required this.last, this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(left: 16),
          padding: const EdgeInsets.fromLTRB(0, 11, 16, 12),
          decoration: last ? null : BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.divider))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: HText(e.title, maxLines: 2, style: AppText.body.copyWith(fontWeight: FontWeight.w600, color: onTap == null ? null : AppColors.accent))),
              const SizedBox(width: 12),
              RightSide(children: [Text(RecordUtils.money(e.amount), maxLines: 1, style: AppText.amount.copyWith(fontSize: 14, color: e.approved ? null : AppColors.textMuted))]),
            ]),
            if (e.money.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: HText(e.money, maxLines: 3, style: AppText.sub)),
            if (e.why.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: HText(e.why, maxLines: 3, style: AppText.sub)),
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: HText(e.meta, maxLines: 2, style: AppText.meta.copyWith(color: e.notInBank ? AppColors.danger : null)),
            ),
          ]),
        ),
      );
}

/// Each party: what its invoices say against its ledger account, and the documents that make a difference.
class ReconcileScreen extends StatefulWidget {
  final TrackWords words;
  final Future<dynamic> Function(TrackWords w)? fetch;
  const ReconcileScreen({super.key, required this.words, this.fetch});
  @override
  State<ReconcileScreen> createState() => _ReconcileScreenState();
}

class _ReconcileScreenState extends State<ReconcileScreen> {
  List<Map<String, dynamic>>? _rows;
  String? _error;
  Object? _open;
  DateTime? _savedAt;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      DateTime? saved;
      final d = await (widget.fetch?.call(widget.words) ?? ApiService.instance.get(reconcilePath, params: {'type': widget.words.type}, onCached: (t) => saved = t));
      if (mounted) setState(() { _rows = trackMaps(d is Map ? d['rows'] : null); _error = null; _savedAt = saved; });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 401) return handleSessionExpired(context);
      setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      appBar: PPAppBar(title: 'Reconcile', subtitle: widget.words.title),
      body: _error != null && rows == null
          ? LoadFailed(what: 'Reconcile', message: _error, onRetry: _load)
          : Column(children: [
              if (_savedAt != null) SavedCopyNote(savedAt: _savedAt!),
              Expanded(
                child: FadeIn(
                  when: rows != null,
                  before: const SkeletonRows(rows: 10),
                  child: () => RefreshIndicator(
                    onRefresh: _load,
                    child: rows!.isEmpty
                        ? ListView(children: const [SizedBox(height: 60), EmptyState(icon: Icons.inbox_outlined, title: 'Nothing to reconcile yet')])
                        : ListView.builder(
                            padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
                            itemCount: rows.length,
                            itemBuilder: (_, i) => _party(rows[i]),
                          ),
                  ),
                ),
              ),
            ]),
    );
  }

  Widget _party(Map<String, dynamic> r) {
    final gaps = [for (final x in trackMaps(r['differences'])) TrackGap(x)], open = gaps.isNotEmpty && _open == r['partyId'];
    String money(String k) => RecordUtils.money(trackNum(r[k]));
    return Material(
      color: AppColors.bgCard,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          onTap: gaps.isEmpty ? null : () => setState(() => _open = open ? null : r['partyId']),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${r['partyName'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis, style: AppText.title),
                  const SizedBox(height: 3),
                  Text('${widget.words.invoice}s ${money('expected')}', style: AppText.meta),
                  Text('Accounts ${money('ledger')}', style: AppText.meta),
                ]),
              ),
              const SizedBox(width: 12),
              RightSide(children: [
                if (gaps.isEmpty) StatusBadge('Matches', color: AppColors.success) else ...[
                  Text(money('difference'), maxLines: 1, style: AppText.amount.copyWith(color: AppColors.danger)),
                  Text('difference', style: AppText.meta),
                ],
              ]),
            ]),
          ),
        ),
        if (open)
          for (final g in gaps)
            InkWell(
              onTap: g.link == null ? null : () => _openRecord(context, g.link),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(32, 8, 16, 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(g.title, style: AppText.body.copyWith(fontWeight: FontWeight.w500, color: g.link == null ? null : AppColors.accent)),
                      Text(g.meta, style: AppText.meta),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  RightSide(children: [Text(RecordUtils.money(g.amount), maxLines: 1, style: AppText.amount.copyWith(fontSize: 14))]),
                ]),
              ),
            ),
        const RowLine(),
      ]),
    );
  }
}
