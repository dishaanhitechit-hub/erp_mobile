import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../config/module_registry.dart';
import '../../services/api_service.dart';
import '../../services/record_utils.dart';
import '../../theme/app_theme.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/pp_widgets.dart';
import 'detail_screen.dart';
import 'session.dart';

/// Reports with filters — Central Accounting (Trial Balance, ledgers, Day
/// Book…), Cash Flow, Bank Statements, Fund Heads, Schedule Compliance.
///
/// Top: filter chips (period · this project / all projects · account).
/// Then the totals as big tiles, then every list in the answer as tappable
/// rows (tree rows such as P&L groups expand in place).
class FilteredReportScreen extends StatefulWidget {
  final ErpModule module;
  const FilteredReportScreen({super.key, required this.module});
  @override
  State<FilteredReportScreen> createState() => _FilteredReportScreenState();
}

class _FilteredReportScreenState extends State<FilteredReportScreen> {
  static final _day = DateFormat('yyyy-MM-dd');
  static final _show = DateFormat('dd MMM yy');

  late DateTime _from, _to, _asOf, _month;
  bool _thisProject = true;
  Map<String, dynamic>? _account; // chosen vendor / bank / cost centre
  dynamic _data;
  bool _loading = false;
  String? _error;
  String _q = '';

  ErpModule get m => widget.module;
  bool get _hasProject => ApiService.instance.projectCode != null;
  bool get _needsAccount => m.picker != null && _account == null;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _to = today;
    _asOf = today;
    _month = DateTime(now.year, now.month);
    _from = m.rangeDefaultsToday ? today : _fyStart(today);
    if (_needsAccount) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _pickAccount());
    } else {
      _load();
    }
  }

  /// Indian financial year: 1 April.
  static DateTime _fyStart(DateTime d) => DateTime(d.month >= 4 ? d.year : d.year - 1, 4, 1);

  Map<String, String> get _params {
    final p = <String, String>{...?m.params};
    switch (m.filter) {
      case ReportFilter.range:
        p[m.fromParam] = _day.format(_from);
        p[m.toParam] = _day.format(_to);
      case ReportFilter.asOf:
        p[m.dateParam] = _day.format(_asOf);
      case ReportFilter.month:
        p[m.dateParam] = m.dateParam == 'month' ? DateFormat('yyyy-MM').format(_month) : _day.format(_month);
      case ReportFilter.none:
        break;
    }
    if (m.projectParam != null && _thisProject && _hasProject) {
      p[m.projectParam!] = ApiService.instance.projectCode!;
    }
    if (m.picker != null && _account != null) {
      p[m.picker!.param] = '${_account![m.picker!.idKey]}';
    }
    return p;
  }

  Future<void> _load() async {
    if (_needsAccount) return;
    setState(() { _loading = true; _error = null; });
    try {
      final d = await ApiService.instance.get(m.endpoint!, params: _params, projectScoped: m.projectScoped);
      if (mounted) setState(() { _data = d; _loading = false; });
    } on ApiException catch (e) {
      if (e.code == 401 && mounted) return handleSessionExpired(context);
      if (mounted) setState(() { _error = e.message; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = '$e'; _loading = false; });
    }
  }

  // ── filter actions ────────────────────────────────────────────────────────

  Future<void> _pickPeriod() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (m.filter) {
      case ReportFilter.range:
        final presets = <String, (DateTime, DateTime)>{
          'Today': (today, today),
          'Yesterday': (today.subtract(const Duration(days: 1)), today.subtract(const Duration(days: 1))),
          'This month': (DateTime(today.year, today.month), today),
          'Last month': (DateTime(today.year, today.month - 1), DateTime(today.year, today.month, 0)),
          'This financial year': (_fyStart(today), today),
          'Last financial year': (DateTime(_fyStart(today).year - 1, 4, 1), DateTime(_fyStart(today).year, 3, 31)),
        };
        final choice = await showModalBottomSheet<String>(
          context: context,
          backgroundColor: AppColors.bgCard,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
          builder: (c) => SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const _SheetHandle(),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
                child: Text('Choose period', style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
              ),
              for (final e in presets.entries)
                ListTile(
                  leading: const Icon(Icons.event_rounded),
                  title: Text(e.key),
                  subtitle: Text('${_show.format(e.value.$1)} – ${_show.format(e.value.$2)}'),
                  onTap: () => Navigator.pop(c, e.key),
                ),
              ListTile(
                leading: const Icon(Icons.edit_calendar_rounded),
                title: const Text('Custom dates…'),
                onTap: () => Navigator.pop(c, '_custom'),
              ),
              const SizedBox(height: 8),
            ]),
          ),
        );
        if (choice == null || !mounted) return;
        if (choice == '_custom') {
          final r = await showDateRangePicker(
            context: context,
            firstDate: DateTime(2018),
            lastDate: today.add(const Duration(days: 365)),
            initialDateRange: DateTimeRange(start: _from, end: _to),
          );
          if (r == null) return;
          setState(() { _from = r.start; _to = r.end; });
        } else {
          final (f, t) = presets[choice]!;
          setState(() { _from = f; _to = t; });
        }
      case ReportFilter.asOf:
        final d = await showDatePicker(context: context, firstDate: DateTime(2018),
            lastDate: today.add(const Duration(days: 365)), initialDate: _asOf, helpText: 'Balances as on');
        if (d == null) return;
        setState(() => _asOf = d);
      case ReportFilter.month:
        final d = await showModalBottomSheet<DateTime>(
          context: context,
          backgroundColor: AppColors.bgCard,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
          builder: (c) => SafeArea(
            child: SizedBox(
              height: 420,
              child: Column(children: [
                const _SheetHandle(),
                Text('Choose month', style: TextStyle(color: AppColors.textPrimary, fontSize: 16, fontWeight: FontWeight.w700)),
                Expanded(
                  child: ListView(children: [
                    for (var i = -2; i < 18; i++)
                      Builder(builder: (_) {
                        final mo = DateTime(today.year, today.month - i);
                        final sel = mo.year == _month.year && mo.month == _month.month;
                        return ListTile(
                          leading: Icon(sel ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                              color: sel ? AppColors.accent : AppColors.textMuted),
                          title: Text(DateFormat('MMMM yyyy').format(mo)),
                          trailing: i == 0 ? const Text('This month') : null,
                          onTap: () => Navigator.pop(c, mo),
                        );
                      }),
                  ]),
                ),
              ]),
            ),
          ),
        );
        if (d == null) return;
        setState(() => _month = d);
      case ReportFilter.none:
        return;
    }
    _load();
  }

  Future<void> _pickAccount() async {
    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bgCard,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _AccountPickerSheet(picker: m.picker!),
    );
    if (!mounted) return;
    if (picked != null) {
      setState(() => _account = picked);
      _load();
    } else {
      setState(() {}); // shows the "choose …" prompt
    }
  }

  String get _periodLabel => switch (m.filter) {
        ReportFilter.range => _from == _to ? _show.format(_from) : '${_show.format(_from)} – ${_show.format(_to)}',
        ReportFilter.asOf => 'As on ${_show.format(_asOf)}',
        ReportFilter.month => DateFormat('MMMM yyyy').format(_month),
        ReportFilter.none => '',
      };

  // ── build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final p = ApiService.instance.currentProject;
    final scope = m.projectParam == null
        ? null
        : (_thisProject && p != null ? '${p['projectCode']} • ${p['projectName'] ?? ''}' : 'All projects');
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: PPAppBar(title: m.title, subtitle: scope),
      body: Column(children: [
        _filterBar(),
        Expanded(child: _body()),
      ]),
    );
  }

  Widget _filterBar() {
    final chips = <Widget>[
      if (m.picker != null)
        _FilterChip(
          icon: Icons.person_search_rounded,
          label: _account == null ? 'Choose ${m.picker!.label}' : _nameOf(_account!),
          highlight: _account == null,
          onTap: _pickAccount,
        ),
      if (m.filter != ReportFilter.none)
        _FilterChip(icon: Icons.calendar_month_rounded, label: _periodLabel, onTap: _pickPeriod),
      if (m.projectParam != null && _hasProject)
        _FilterChip(
          icon: _thisProject ? Icons.apartment_rounded : Icons.public_rounded,
          label: _thisProject ? 'This project' : 'All projects',
          onTap: () { setState(() => _thisProject = !_thisProject); _load(); },
        ),
    ];
    if (chips.isEmpty) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      color: AppColors.bg,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [for (final c in chips) Padding(padding: const EdgeInsets.only(right: 8), child: c)]),
      ),
    );
  }

  Widget _body() {
    if (_needsAccount) {
      return EmptyState(
        icon: Icons.touch_app_rounded,
        title: 'Choose a ${m.picker!.label}',
        message: 'This report shows one ${m.picker!.label} at a time.',
        action: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: AppColors.accent),
          onPressed: _pickAccount,
          icon: const Icon(Icons.search_rounded),
          label: Text('Choose ${m.picker!.label}'),
        ),
      );
    }
    if (_loading && _data == null) {
      return ListView(padding: const EdgeInsets.all(12), children: List.generate(5,
          (_) => const Padding(padding: EdgeInsets.only(bottom: 10), child: ShimmerLoader(height: 80, radius: 16))));
    }
    if (_error != null) {
      return EmptyState(icon: Icons.cloud_off_rounded, title: 'Couldn\'t load ${m.title}', message: _error,
          action: OutlinedButton(onPressed: _load, child: const Text('Try again')));
    }
    final (totals, sections) = _split(_data);
    final rowCount = sections.fold<int>(0, (n, s) => n + s.$2.length);
    final children = <Widget>[
      if (_loading) const LinearProgressIndicator(minHeight: 2),
      if (totals.isNotEmpty) _TotalsGrid(totals: totals),
      if (rowCount > 8)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: TextField(
            onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
            decoration: InputDecoration(
              hintText: 'Search in ${m.title}…',
              prefixIcon: const Icon(Icons.search_rounded),
              isDense: true,
              filled: true,
              fillColor: AppColors.bgCard,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
          ),
        ),
      for (final (title, rows) in sections) _RowsSection(title: title, rows: _filter(rows)),
      if (totals.isEmpty && rowCount == 0)
        const EmptyState(icon: Icons.insert_chart_outlined_rounded, title: 'Nothing for this period',
            message: 'Try another period or "All projects".'),
    ];
    return RefreshIndicator(
      onRefresh: _load,
      color: AppColors.accent,
      child: ListView(padding: const EdgeInsets.fromLTRB(12, 6, 12, 32), children: children),
    );
  }

  List<Map<String, dynamic>> _filter(List<Map<String, dynamic>> rows) {
    if (_q.isEmpty) return rows;
    bool hit(Map<String, dynamic> r) =>
        r.values.any((v) => v is! Map && v is! List && '$v'.toLowerCase().contains(_q)) ||
        (r['children'] is List && RecordUtils.extractList(r['children']).any(hit));
    return rows.where(hit).toList();
  }

  /// Totals (numbers at the top level, or inside "totals"/"summary") and the
  /// lists to show as sections.
  static (List<MapEntry<String, num>>, List<(String, List<Map<String, dynamic>>)>) _split(dynamic d) {
    final totals = <MapEntry<String, num>>[];
    final sections = <(String, List<Map<String, dynamic>>)>[];
    if (d is List) {
      sections.add(('Records', RecordUtils.extractList(d)));
    } else if (d is Map) {
      void addNums(Map src) {
        for (final e in src.entries) {
          final k = '${e.key}';
          final v = e.value;
          if (v is num && !RecordUtils.isInternal(k) && !k.toLowerCase().endsWith('id') && !k.toLowerCase().contains('count')) {
            totals.add(MapEntry(k, v));
          }
        }
      }
      addNums(d);
      for (final e in d.entries) {
        final v = e.value;
        if (v is Map && const {'totals', 'summary', 'total', 'grand'}.contains('${e.key}'.toLowerCase())) {
          addNums(v);
        } else if (v is List && v.isNotEmpty && v.first is Map) {
          sections.add((RecordUtils.humanize('${e.key}'), RecordUtils.extractList(v)));
        }
      }
    }
    return (totals, sections);
  }
}

// ── pieces ───────────────────────────────────────────────────────────────────

/// Best display name for a vendor / bank / cost-centre record.
String _nameOf(Map<String, dynamic> r) {
  for (final e in r.entries) {
    final k = e.key.toLowerCase();
    if (k.endsWith('name') && !k.contains('project') && !k.contains('created') && !k.contains('user') &&
        e.value != null && '${e.value}'.trim().isNotEmpty) {
      return '${e.value}';
    }
  }
  final k = RecordUtils.titleKey(r);
  return k == null ? '—' : RecordUtils.text(r, k);
}

String? _codeOf(Map<String, dynamic> r) {
  for (final e in r.entries) {
    final k = e.key.toLowerCase();
    if ((k.endsWith('code') && k != 'projectcode') || k == 'accountno' || k == 'accountnumber') {
      if (e.value != null && '${e.value}'.trim().isNotEmpty) return '${e.value}';
    }
  }
  return null;
}

class _SheetHandle extends StatelessWidget {
  const _SheetHandle();
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(vertical: 10),
        width: 40, height: 4,
        decoration: BoxDecoration(color: AppColors.glassBorder, borderRadius: BorderRadius.circular(2)),
      );
}

class _FilterChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool highlight;
  const _FilterChip({required this.icon, required this.label, required this.onTap, this.highlight = false});

  @override
  Widget build(BuildContext context) => Material(
        color: highlight ? AppColors.accent : AppColors.bgCard,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: highlight ? AppColors.accent : AppColors.divider),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 16, color: highlight ? Colors.white : AppColors.accent),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 220),
                child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: highlight ? Colors.white : AppColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 13)),
              ),
              const SizedBox(width: 2),
              Icon(Icons.arrow_drop_down_rounded, size: 18, color: highlight ? Colors.white : AppColors.textMuted),
            ]),
          ),
        ),
      );
}

class _TotalsGrid extends StatelessWidget {
  final List<MapEntry<String, num>> totals;
  const _TotalsGrid({required this.totals});

  bool _isMoney(String k) {
    final s = k.toLowerCase();
    return !(s.contains('percent') || s.contains('pct') || s.contains('rate') || s.contains('score') ||
        s.contains('days') || s.contains('qty') || s.contains('hours') || s.endsWith('count'));
  }

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: 'Summary',
      margin: const EdgeInsets.only(bottom: 12),
      child: LayoutBuilder(builder: (context, c) {
        final w = (c.maxWidth - 10) / 2;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (final e in totals)
            Container(
              width: w,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.accent.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(RecordUtils.humanize(e.key), maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 11.5, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _isMoney(e.key) ? RecordUtils.money(e.value) : NumberFormat.decimalPattern('en_IN').format(e.value),
                    style: TextStyle(
                        color: e.value < 0 ? Colors.red.shade700 : AppColors.textPrimary,
                        fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
              ]),
            ),
        ]);
      }),
    );
  }
}

class _RowsSection extends StatelessWidget {
  final String title;
  final List<Map<String, dynamic>> rows;
  const _RowsSection({required this.title, required this.rows});

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    return SectionCard(
      title: '$title · ${rows.length}',
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(children: [
        for (var i = 0; i < rows.length; i++) _ReportRow(row: rows[i], last: i == rows.length - 1),
      ]),
    );
  }
}

class _ReportRow extends StatelessWidget {
  final Map<String, dynamic> row;
  final bool last;
  final int depth;
  const _ReportRow({required this.row, this.last = false, this.depth = 0});

  static const _amountKeys = [
    'closingBalance', 'balance', 'net', 'netAmount', 'amount', 'total', 'totalAmount',
    'available', 'outstanding', 'netPayable', 'debit', 'credit', 'totalDebit', 'totalCredit',
  ];

  String? get _amountKey {
    for (final k in _amountKeys) {
      if (row[k] is num) return k;
    }
    final k = RecordUtils.amountKey(row);
    return k != null && row[k] is num ? k : null;
  }

  String get _title {
    for (final k in ['name', 'accountName', 'vendorName', 'ledgerName', 'groupName', 'headName', 'label', 'title', 'narration', 'particulars']) {
      final v = row[k];
      if (v != null && '$v'.trim().isNotEmpty) return '$v';
    }
    final k = RecordUtils.titleKey(row);
    return k == null ? '—' : RecordUtils.text(row, k);
  }

  String get _subtitle {
    final bits = <String>[];
    final dk = RecordUtils.dateKey(row);
    if (dk != null && row[dk] != null) bits.add(RecordUtils.text(row, dk));
    for (final k in ['voucherNo', 'docNo', 'code', 'accountCode', 'vendorCode', 'sourceType', 'type', 'status']) {
      final v = row[k];
      if (v != null && '$v'.trim().isNotEmpty && '$v' != _title) bits.add('$v');
      if (bits.length >= 2) break;
    }
    if (row['debit'] is num && row['credit'] is num && _amountKey != 'debit') {
      bits.add('Dr ${RecordUtils.money(row['debit'])} · Cr ${RecordUtils.money(row['credit'])}');
    }
    return bits.join(' • ');
  }

  void _details(BuildContext context) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: AppColors.bg,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (_) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          maxChildSize: 0.95,
          builder: (_, ctrl) => ListView(
            controller: ctrl,
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
            children: [const Center(child: _SheetHandle()), FieldsView(data: row, title: _title)],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final kids = row['children'] is List ? RecordUtils.extractList(row['children']) : const <Map<String, dynamic>>[];
    final ak = _amountKey;
    final amount = ak == null ? null : row[ak] as num;
    final sub = _subtitle;
    final tile = Row(children: [
      if (kids.isNotEmpty) Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.textMuted),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_title, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: AppColors.textPrimary, fontWeight: depth == 0 ? FontWeight.w600 : FontWeight.w500, fontSize: 14)),
          if (sub.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
            ),
        ]),
      ),
      if (amount != null) ...[
        const SizedBox(width: 10),
        Text(RecordUtils.money(amount),
            style: TextStyle(color: amount < 0 ? Colors.red.shade700 : AppColors.textPrimary, fontWeight: FontWeight.w700, fontSize: 14)),
      ],
    ]);

    final border = last ? null : Border(bottom: BorderSide(color: AppColors.divider));
    if (kids.isEmpty) {
      return InkWell(
        onTap: () => _details(context),
        child: Container(
          padding: EdgeInsets.fromLTRB(depth * 14.0, 11, 0, 11),
          decoration: BoxDecoration(border: border),
          child: tile,
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(border: border),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.only(left: depth * 14.0),
          childrenPadding: EdgeInsets.zero,
          showTrailingIcon: false,
          title: tile,
          children: [
            for (var i = 0; i < kids.length; i++) _ReportRow(row: kids[i], depth: depth + 1, last: i == kids.length - 1),
          ],
        ),
      ),
    );
  }
}

/// Searchable list of vendors / bank accounts / cost centres.
class _AccountPickerSheet extends StatefulWidget {
  final AccountPicker picker;
  const _AccountPickerSheet({required this.picker});
  @override
  State<_AccountPickerSheet> createState() => _AccountPickerSheetState();
}

class _AccountPickerSheetState extends State<_AccountPickerSheet> {
  List<Map<String, dynamic>> _all = [];
  bool _loading = true;
  String? _error;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await ApiService.instance.get(widget.picker.endpoint, projectScoped: false);
      if (mounted) setState(() { _all = RecordUtils.extractList(d); _loading = false; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _error = e.message; _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _q.isEmpty
        ? _all
        : _all.where((r) => r.values.any((v) => v is! Map && v is! List && '$v'.toLowerCase().contains(_q))).toList();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (_, ctrl) => Column(children: [
        const _SheetHandle(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: TextField(
            autofocus: true,
            onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
            decoration: InputDecoration(
              hintText: 'Search ${widget.picker.label}…',
              prefixIcon: const Icon(Icons.search_rounded),
              isDense: true,
              filled: true,
              fillColor: AppColors.bg,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? EmptyState(icon: Icons.cloud_off_rounded, title: 'Couldn\'t load list', message: _error)
                  : items.isEmpty
                      ? const EmptyState(icon: Icons.search_off_rounded, title: 'No match')
                      : ListView.separated(
                          controller: ctrl,
                          itemCount: items.length,
                          separatorBuilder: (_, __) => Divider(height: 1, color: AppColors.divider),
                          itemBuilder: (_, i) {
                            final r = items[i];
                            final code = _codeOf(r);
                            return ListTile(
                              title: Text(_nameOf(r), maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: code == null ? null : Text(code, maxLines: 1, overflow: TextOverflow.ellipsis),
                              onTap: () => Navigator.pop(context, r),
                            );
                          },
                        ),
        ),
      ]),
    );
  }
}
