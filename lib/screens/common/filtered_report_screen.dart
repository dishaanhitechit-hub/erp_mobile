import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../config/access_control.dart';
import '../../config/module_registry.dart';
import '../../services/api_service.dart';
import '../../services/offline_store.dart';
import '../../services/record_utils.dart';
import '../../services/report_params.dart';
import '../../theme/app_theme.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/paged_rows.dart';
import '../../widgets/highlight.dart';
import '../../widgets/pp_widgets.dart';
import '../project/project_picker.dart';
import 'list_screen.dart' show projectLine;
import 'profit_loss_view.dart';
import 'report_view.dart';
import 'session.dart';
import 'table_model.dart';
import 'table_screen.dart';

/// Reports and ledgers, with date / month / account filters.
class FilteredReportScreen extends StatelessWidget {
  final ErpModule module;
  const FilteredReportScreen({super.key, required this.module});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: PPAppBar(title: module.title, subtitle: projectLine(module), actions: [PinAction(module)]),
        body: ReportBody(module: module),
      );
}

/// The report itself (also used inside tabs).
class ReportBody extends StatefulWidget {
  final ErpModule module;
  const ReportBody({super.key, required this.module});
  @override
  State<ReportBody> createState() => _ReportBodyState();
}

class _ReportBodyState extends State<ReportBody> with AutomaticKeepAliveClientMixin {
  static final _show = DateFormat('d MMM yy');

  late DateTime _from, _to, _asOf, _month;
  late int _year;
  Map<String, dynamic>? _project = ApiService.instance.currentProject; // null: every project
  late AccountPicker? _picker = m.picker;
  Map<String, dynamic>? _account; // chosen vendor / bank / cost centre
  dynamic _raw;
  ReportData? _data;
  final _open = <ReportRow>{};
  bool _loading = false;
  String? _error;
  String _q = '';
  int _gen = 0;
  DateTime? _savedAt; // set when showing the offline copy

  // reports whose rows the server sends in pages (bank statements, petty cash)
  int _page = 1;
  int? _total;
  bool _hasNext = false, _more = false, _moreFailed = false;

  ErpModule get m => widget.module;
  bool get _needsAccount => _picker != null && _account == null;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    NetworkStatus.instance.backOnline.removeListener(_load);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    final p = ReportPeriod.opening(m);
    _from = p.from;
    _to = p.to;
    _asOf = p.asOf;
    _month = p.month;
    _year = p.year;
    NetworkStatus.instance.backOnline.addListener(_load);
    if (!_needsAccount) _load();
  }

  static DateTime _fyStart(DateTime d) => ReportPeriod.fyStart(d);

  ReportPeriod get _period => ReportPeriod(from: _from, to: _to, asOf: _asOf, month: _month, year: _year);
  String? get _scope => _project?['projectCode']?.toString();

  Map<String, String> get _params => {
        ..._period.params(m, projectCode: _scope),
        if (_picker != null && _account != null) ...{_picker!.param: '${_account![_picker!.idKey]}', ..._picker!.extra},
      };

  /// Set while the report shows what it opens with (see [ReportPeriod.alias]).
  String? get _alias {
    if (_picker != null) return null;
    final open = ReportPeriod.opening(m).params(m, projectCode: ApiService.instance.projectCode);
    return '$open' == '$_params' ? ReportPeriod.alias(m, ApiService.instance.projectCode) : null;
  }

  Future<void> _load() async {
    if (_needsAccount) return;
    final gen = ++_gen;
    setState(() { _loading = true; _error = null; });
    try {
      final paged = m.pageSize == null
          ? null
          : await ApiService.instance.getPage(m.endpoint!, params: _params, projectScoped: m.projectScoped, page: 1, limit: m.pageSize!, alias: _alias);
      DateTime? saved = paged?.savedAt;
      final d = paged != null
          ? paged.data
          : await ApiService.instance.get(m.endpoint!, params: _params, projectScoped: m.projectScoped, alias: _alias, onCached: (t) => saved = t);
      if (!mounted || gen != _gen) return;
      setState(() {
        _savedAt = saved;
        _page = 1;
        _total = paged?.total;
        _hasNext = paged?.hasNext ?? false;
        _more = _moreFailed = false;
        _raw = d;
        _data = ReportData(d);
        _open.clear();
        // short statements open one level deep, long ones stay folded
        if (_data!.rowCount <= 6) for (final s in _data!.sections) { _open.addAll(s.$2.where((r) => r.children.isNotEmpty)); }
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted || gen != _gen) return;
      if (e.code == 401) return handleSessionExpired(context);
      setState(() { _error = e.message; _loading = false; });
    } catch (e) {
      if (mounted && gen == _gen) setState(() { _error = '$e'; _loading = false; });
    }
  }

  /// Next page of the main rows. While searching it goes on to the end, so
  /// the search covers everything.
  Future<void> _next() async {
    if (!_hasNext || _more || _moreFailed || _loading) return;
    final gen = _gen;
    setState(() => _more = true);
    try {
      final p = await ApiService.instance
          .getPage(m.endpoint!, params: _params, projectScoped: m.projectScoped, page: _page + 1, limit: m.pageSize!, alias: _alias);
      if (!mounted || gen != _gen) return;
      setState(() {
        _data!.append(ReportData(p.data));
        _page++;
        _hasNext = p.hasNext;
        _more = false;
      });
      if (_q.isNotEmpty) _next();
    } catch (_) {
      if (mounted && gen == _gen) setState(() { _more = false; _moreFailed = true; });
    }
  }

  /// The main rows when they are a plain list, not groups inside groups.
  List<Map<String, dynamic>>? _flat(ReportData d) {
    if (identical(_flatOf, d) && _flatRows == d.rowCount) return _flatList;
    _flatOf = d;
    _flatRows = d.rowCount;
    _flatList = null;
    for (final (_, list) in d.sections) {
      if (list.length > 2 && list.every((r) => r.children.isEmpty)) {
        final rows = [for (final r in list) r.raw];
        if (TableModel(rows, _nameOf(rows)).cols.length > 2) _flatList = rows;
        break;
      }
    }
    return _flatList;
  }

  ReportData? _flatOf;
  int _flatRows = 0;
  List<Map<String, dynamic>>? _flatList;

  static String _nameOf(List<Map<String, dynamic>> rows) {
    for (final k in const ['voucherNo', 'docNo', 'accountName', 'vendorName', 'ledgerName', 'ccName', 'headName', 'assetName', 'name', 'full_name', 'label', 'title', 'particular', 'referenceNo']) {
      if (rows.every((r) => r[k] is String && '${r[k]}'.trim().isNotEmpty)) return k;
    }
    return RecordUtils.titleKey(rows.first) ?? rows.first.keys.first;
  }

  void _table(List<Map<String, dynamic>> rows) => Navigator.push(context, MaterialPageRoute(
        builder: (_) => TableScreen(
          title: m.title, rows: rows, nameKey: _nameOf(rows), complete: !_hasNext,
          subtitle: _hasNext ? 'First ${rows.length}${_total == null ? '' : ' of $_total'} rows' : '${rows.length} rows',
        ),
      ));

  // ── filter actions ────────────────────────────────────────────────────────

  Future<T?> _choose<T>(String title, List<(T, String, String?)> options, T? selected) => showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        builder: (c) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.7),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SheetHandle(),
              Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: Text(title, style: AppText.heading)),
              Flexible(
                child: ListView(shrinkWrap: true, children: [
                  for (final (v, label, sub) in options)
                    ListTile(
                      title: Text(label),
                      subtitle: sub == null ? null : Text(sub),
                      trailing: v == selected ? Icon(Icons.check, color: AppColors.accent) : null,
                      onTap: () => Navigator.pop(c, v),
                    ),
                ]),
              ),
              const SizedBox(height: 8),
            ]),
          ),
        ),
      );

  Future<void> _pickPeriod() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (m.filter) {
      case ReportFilter.range:
        final fy = _fyStart(today);
        final presets = <(DateTime, DateTime), String>{
          (today, today): 'Today',
          (DateTime(today.year, today.month, today.day - 1), DateTime(today.year, today.month, today.day - 1)): 'Yesterday',
          (DateTime(today.year, today.month), today): 'This month',
          (DateTime(today.year, today.month - 1), DateTime(today.year, today.month, 0)): 'Last month',
          (fy, today): 'This financial year',
          (DateTime(fy.year - 1, 4, 1), DateTime(fy.year, 3, 31)): 'Last financial year',
        };
        final custom = (DateTime(1900), DateTime(1900));
        final c = await _choose<(DateTime, DateTime)>('Choose period', [
          for (final e in presets.entries) (e.key, e.value, '${_show.format(e.key.$1)} to ${_show.format(e.key.$2)}'),
          (custom, 'Choose dates', null),
        ], (_from, _to));
        if (c == null || !mounted) return;
        if (c == custom) {
          final r = await showDateRangePicker(
            context: context,
            firstDate: DateTime(2018),
            lastDate: today.add(const Duration(days: 365)),
            initialDateRange: DateTimeRange(start: _from, end: _to),
          );
          if (r == null || !mounted) return;
          setState(() { _from = r.start; _to = r.end; });
        } else {
          setState(() { _from = c.$1; _to = c.$2; });
        }
      case ReportFilter.asOf:
        final d = await showDatePicker(context: context, firstDate: DateTime(2018),
            lastDate: today.add(const Duration(days: 365)), initialDate: _asOf, helpText: 'Balances as on');
        if (d == null || !mounted) return;
        setState(() => _asOf = d);
      case ReportFilter.month:
        final f = DateFormat('MMMM yyyy');
        final d = await _choose<DateTime>('Choose month', [
          for (var i = -2; i < 24; i++) (DateTime(today.year, today.month - i), f.format(DateTime(today.year, today.month - i)), i == 0 ? 'This month' : null),
        ], _month);
        if (d == null || !mounted) return;
        setState(() => _month = d);
      case ReportFilter.year:
        final y = await _choose<int>('Choose year', [for (var i = 0; i < 6; i++) (today.year - i, '${today.year - i}', null)], _year);
        if (y == null || !mounted) return;
        setState(() => _year = y);
      case ReportFilter.none:
        return;
    }
    _load();
  }

  Future<void> _pickAccount() async {
    if (m.morePickers.isNotEmpty) {
      final p = await _choose<AccountPicker>('Which kind of account?', [
        for (final x in [m.picker!, ...m.morePickers]) (x, '${x.label[0].toUpperCase()}${x.label.substring(1)}', null),
      ], _picker);
      if (p == null || !mounted) return;
      if (p != _picker) setState(() { _picker = p; _account = null; _raw = null; _data = null; });
    }
    if (!mounted) return;
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AccountPickerSheet(picker: _picker!),
    );
    if (!mounted || picked == null) return;
    setState(() => _account = picked);
    _load();
  }

  String get _periodLabel => switch (m.filter) {
        ReportFilter.range => _from == _to ? _show.format(_from) : '${_show.format(_from)} – ${_show.format(_to)}',
        ReportFilter.asOf => _show.format(_asOf),
        ReportFilter.month => DateFormat('MMMM yyyy').format(_month),
        ReportFilter.year => '$_year',
        ReportFilter.none => '',
      };

  // ── build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(children: [
      _filterBar(),
      SizedBox(height: 2, child: _loading && _data != null ? const LinearProgressIndicator(minHeight: 2) : null),
      Expanded(child: _body()),
    ]);
  }

  Widget _filterBar() {
    final account = _picker == null
        ? null
        : FilterCell(_picker!.label, _account == null ? 'Choose ${_picker!.label}' : accountName(_account!), _pickAccount, highlight: _account == null);
    final cells = <Widget>[
      if (m.filter != ReportFilter.none) FilterCell(m.filter == ReportFilter.asOf ? 'As on' : 'Period', _periodLabel, _pickPeriod),
      if (m.projectParam != null)
        // beside the period there is room for the code only
        FilterCell('Project', m.filter != ReportFilter.none && _project != null ? '$_scope' : projectPickLabel(_project), () async {
          final v = await pickProjectFilter(context, selected: _scope,
              withAll: m.key != 'cash_flow' || const {'admin', 'super_admin'}.contains(AccessControl.role)); // the company's cash flow is for admins
          if (v == null || !mounted || v.project?['projectCode'] == _scope) return;
          setState(() => _project = v.project);
          _load();
        }),
    ];
    if (account == null && cells.isEmpty) return const SizedBox.shrink();
    return Material(
      color: AppColors.bgCard,
      child: Column(children: [
        if (account != null) ...[account, Divider(height: 1, color: AppColors.divider)],
        if (cells.isNotEmpty)
          IntrinsicHeight(
            child: Row(children: [
              for (var i = 0; i < cells.length; i++) ...[
                if (i > 0) VerticalDivider(width: 1, color: AppColors.divider),
                Expanded(flex: i == 0 ? 4 : 3, child: cells[i]),
              ],
            ]),
          ),
        Divider(height: 1, color: AppColors.divider),
      ]),
    );
  }

  Widget _body() {
    if (_needsAccount) {
      return EmptyState(
        icon: Icons.manage_search_outlined,
        title: 'Choose a ${_picker!.label}',
        message: 'This report shows one account at a time.',
        action: FilledButton(onPressed: _pickAccount, child: Text('Choose ${_picker!.label}')),
      );
    }
    if (_error != null) return LoadFailed(what: m.title, message: _error, onRetry: _load);
    if (_data == null) return const SkeletonRows(rows: 12);
    if (m.key == 'profit_loss') return ProfitLossView(data: _raw, onRefresh: _load);
    final d = _data!;
    return SearchScope(words: _q.isEmpty ? const [] : [_q], child: RefreshIndicator(
      onRefresh: _load,
      child: LoadMore(onMore: _next, child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (_savedAt != null) SliverToBoxAdapter(child: SavedCopyNote(savedAt: _savedAt!)),
          const SliverToBoxAdapter(child: SizedBox(height: 6)),
          if (d.rowCount > 8)
            SliverToBoxAdapter(
              child: Material(
                color: AppColors.bgCard,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: Row(children: [Expanded(child: SearchField(
                    hint: 'Search ${_total ?? d.rowCount} rows',
                    busy: _q.isNotEmpty && _more,
                    onChanged: (v) {
                      setState(() => _q = v.trim().toLowerCase());
                      if (_q.isNotEmpty) _next();
                    },
                  )),
                    if (_flat(d) case final rows?)
                      IconButton(tooltip: 'Full table', icon: Icon(Icons.table_chart_outlined, color: AppColors.textSecondary), onPressed: () => _table(rows)),
                  ]),
                ),
              ),
            ),
          ...reportSlivers(context, d, open: _open, query: _q, toggle: (r) => setState(() => _open.contains(r) ? _open.remove(r) : _open.add(r))),
          // totals alone are an answer too; say "nothing" only when they are all zero
          if (d.rowCount == 0 && d.figures.every((f) => f.value == 0))
            SliverToBoxAdapter(
              child: EmptyState(
                icon: Icons.insert_chart_outlined,
                title: 'Nothing for this period',
                message: m.filter == ReportFilter.none ? null : 'Choose another period${m.projectParam != null ? ', or show all projects' : ''}.',
              ),
            ),
          if (_hasNext) SliverToBoxAdapter(child: MoreFooter(busy: true, failed: _moreFailed, onRetry: () { setState(() => _moreFailed = false); _next(); })),
          SliverToBoxAdapter(child: SizedBox(height: 16 + MediaQuery.paddingOf(context).bottom)),
        ],
      )),
    ));
  }
}

// ── pieces ───────────────────────────────────────────────────────────────────

/// Best display name for a vendor / bank / cost-centre record.
String accountName(Map<String, dynamic> r) {
  for (final k in const ['ledgerName', 'bankName', 'ccName', 'vendorName', 'name', 'headName']) {
    final v = r[k];
    if (v != null && '$v'.trim().isNotEmpty) return '$v';
  }
  final k = RecordUtils.titleKey(r);
  return k == null ? '—' : RecordUtils.text(r, k);
}

String? _codeOf(Map<String, dynamic> r) {
  for (final k in const ['ledgerCode', 'bankCode', 'ccCode', 'vendorCode', 'code']) {
    final v = r[k];
    if (v != null && '$v'.trim().isNotEmpty) return '$v';
  }
  return null;
}

/// Small label over the chosen value; tap to change.
/// One filter under a screen's title: what it is, and what it is set to.
class FilterCell extends StatelessWidget {
  final String label, value;
  final VoidCallback onTap;
  final bool highlight;
  const FilterCell(this.label, this.value, this.onTap, {super.key, this.highlight = false});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 9, 10, 9),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${label[0].toUpperCase()}${label.substring(1)}', style: AppText.meta),
                const SizedBox(height: 1),
                Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: AppText.title.copyWith(fontSize: 14, color: highlight ? AppColors.accent : null)),
              ]),
            ),
            Icon(Icons.keyboard_arrow_down, size: 20, color: AppColors.textMuted),
          ]),
        ),
      );
}

/// Searchable list of vendors / bank accounts / cost centres.
class _AccountPickerSheet extends StatefulWidget {
  final AccountPicker picker;
  const _AccountPickerSheet({required this.picker});
  @override
  State<_AccountPickerSheet> createState() => _AccountPickerSheetState();
}

class _AccountPickerSheetState extends State<_AccountPickerSheet> {
  List<(String, String?, Map<String, dynamic>)> _all = [];
  bool _loading = true;
  String? _error;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final d = await ApiService.instance.get(widget.picker.endpoint, projectScoped: false);
      if (mounted) setState(() { _all = [for (final r in RecordUtils.extractList(d)) (accountName(r), _codeOf(r), r)]; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _error = e.message; _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _q.isEmpty ? _all : [for (final x in _all) if ('${x.$1} ${x.$2 ?? ''}'.toLowerCase().contains(_q)) x];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.8,
        maxChildSize: 0.94,
        builder: (_, ctrl) => Column(children: [
          const SheetHandle(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: SearchField(hint: 'Search ${widget.picker.label}', onChanged: (v) => setState(() => _q = v.trim().toLowerCase())),
          ),
          Expanded(
            child: _loading
                ? const SkeletonRows(rows: 10, rowHeight: 68)
                : _error != null
                    ? LoadFailed(what: 'the list', message: _error, onRetry: _load)
                    : items.isEmpty
                        ? const EmptyState(icon: Icons.search_off_outlined, title: 'No match')
                        : SearchScope(words: _q.isEmpty ? const [] : [_q], child: ListView.separated(
                            controller: ctrl,
                            itemCount: items.length,
                            separatorBuilder: (_, __) => const RowLine(),
                            itemBuilder: (_, i) => ListTile(
                              title: HText(items[i].$1, maxLines: 1),
                              subtitle: items[i].$2 == null ? null : HText(items[i].$2!, maxLines: 1),
                              onTap: () => Navigator.pop(context, items[i].$3),
                            ),
                          )),
          ),
        ]),
      ),
    );
  }
}
