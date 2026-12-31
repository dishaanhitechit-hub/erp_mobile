import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/pp_widgets.dart';
import '../../widgets/edox.dart';
import '../../services/photo_stamp.dart' show nowIst;
import '../../widgets/action_kit.dart';
import '../../widgets/entry_form.dart' show BottomBar;

/// Planning on mobile (same backend as the web app, /project-mgmt/planning):
///  • Job Achievement — site engineer enters today's done quantities against
///    the live L1 activities, and sees the month's report.
///  • Micro Planning — this month's week targets (view only; planned on web).
/// L1 Schedule, Monthly Plan and Promise Schedule use the generic list/detail.

const _base = '/project-mgmt/planning';

/// Quantity with up to 3 decimals, no trailing zeros.
String fmtQty(dynamic v) {
  if (v == null) return '—';
  final n = v is num ? v : num.tryParse('$v');
  if (n == null) return '—';
  return NumberFormat('#,##0.###', 'en_IN').format(n);
}

/// Parses a typed quantity; null for blank, -1 for invalid / not positive.
double? parseQty(String s) {
  final t = s.trim();
  if (t.isEmpty) return null;
  final v = double.tryParse(t);
  if (v == null || v <= 0) return -1;
  return v;
}

Color planStateColor(String? s) => switch (s) {
      'Completed' => AppColors.success,
      'On track' => AppColors.accent,
      'Behind' => AppColors.accent3,
      _ => AppColors.textMuted,
    };

String _month(DateTime d) => DateFormat('yyyy-MM').format(d);

// ─────────────────────────────────────────────────────────────────────────────
//  JOB ACHIEVEMENT
// ─────────────────────────────────────────────────────────────────────────────
class JobAchievementScreen extends StatelessWidget {
  final bool canEdit;
  const JobAchievementScreen({super.key, this.canEdit = false});

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: PPAppBar(title: 'Job Achievement', subtitle: ApiService.instance.currentProject?['projectName']?.toString()),
          body: Column(children: [
            const PPTabs(['Daily entry', 'Report']),
            Expanded(child: TabBarView(children: [_DayTab(canEdit: canEdit), const _ReportTab()])),
          ]),
        ),
      );
}

class _DayTab extends StatefulWidget {
  final bool canEdit;
  const _DayTab({required this.canEdit});
  @override
  State<_DayTab> createState() => _DayTabState();
}

class _DayTabState extends State<_DayTab> with AutomaticKeepAliveClientMixin {
  final _api = ApiService.instance;
  DateTime _day = nowIst(); // the server counts days in India time
  Map<String, dynamic>? _data;
  String? _err;
  bool _loading = true, _saving = false, _onlyToday = true;
  DateTime? _savedAt; // set when this is the offline copy
  final _qty = <String, TextEditingController>{};
  final _loc = <String, TextEditingController>{};

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [..._qty.values, ..._loc.values]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Pulling down must not throw away what was typed.
  Future<void> _refresh() async {
    if (_typed().isNotEmpty && !await confirmAction(context, title: 'Discard the quantities you typed?', yes: 'Discard', danger: true)) return;
    if (mounted) await _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      DateTime? saved;
      final d = await _api.get('$_base/achievement/day-sheet', params: {'date': isoDay(_day)}, onCached: (t) => saved = t);
      for (final c in [..._qty.values, ..._loc.values]) {
        c.dispose();
      }
      _qty.clear();
      _loc.clear();
      if (!mounted) return;
      setState(() {
        _savedAt = saved;
        _data = d is Map ? Map<String, dynamic>.from(d) : {};
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _err = e.message);
    } catch (e) {
      if (mounted) setState(() => _err = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _rows {
    final r = _data?['rows'];
    return r is List ? [for (final x in r) Map<String, dynamic>.from(x as Map)] : [];
  }

  TextEditingController _c(Map<String, TextEditingController> m, String k) => m.putIfAbsent(k, TextEditingController.new);

  Future<void> _pickDay() async {
    final now = nowIst();
    final d = await showDatePicker(context: context, initialDate: _day, firstDate: DateTime(now.year - 1), lastDate: now);
    if (d == null || !mounted) return;
    if (_typed().isNotEmpty && !await confirmAction(context, title: 'Discard the quantities you typed?', yes: 'Discard', danger: true)) return;
    if (!mounted) return;
    setState(() => _day = d);
    _load();
  }

  /// activityKey → typed qty (only filled rows).
  Map<String, double> _typed() => {
        for (final e in _qty.entries)
          if (parseQty(e.value.text) != null) e.key: parseQty(e.value.text)!,
      };

  Future<void> _save() async {
    final typed = _typed();
    if (typed.isEmpty) return;
    if (typed.values.any((v) => v < 0)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Quantities must be numbers above 0')));
      return;
    }
    setState(() => _saving = true);
    List warnings = const [];
    final ok = await runAction(context, () async {
      final dynamic r;
      try {
        r = await _api.post('$_base/achievement/entries', body: {
        'projectCode': _api.projectCode,
        'entryDate': isoDay(_day),
        'entries': [
          for (final e in typed.entries)
            {'activityKey': e.key, 'qty': e.value, if (_c(_loc, e.key).text.trim().isNotEmpty) 'location': _c(_loc, e.key).text.trim()},
        ],
      });
      } on ApiException catch (e) {
        // a second save would count the quantities twice
        throw e.code == 408 ? ApiException('No answer from the server. Pull down to see whether it was saved before trying again.', 408) : e;
      }
      if (r is Map && r['warnings'] is List) warnings = r['warnings'] as List;
    }, 'Saved');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      if (warnings.isNotEmpty) {
        showDialog(context: context, builder: (c) => AlertDialog(
          title: const Text('Please check'),
          content: Text(warnings.join('\n\n')),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
        ));
      }
      _load();
    }
  }

  Future<void> _deleteEntry(Map e) async {
    if (!await confirmAction(context, title: 'Delete ${fmtQty(e['qty'])} entered on ${fmtDate(e['entryDate'])}?', yes: 'Delete', danger: true)) return;
    if (!mounted) return;
    if (await runAction(context, () => _api.delete('$_base/achievement/entries/${e['id']}'), 'Deleted')) _load();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final rows = _rows;
    // the web's rule: planned now, or with a target for this week or month
    final shown = _onlyToday
        ? rows.where((r) => r['inPlanToday'] == true || (r['monthTarget'] ?? 0) != 0 || (r['weekTarget'] ?? 0) != 0 || (r['entries'] as List? ?? []).isNotEmpty || (_qty['${r['activityKey']}']?.text.isNotEmpty ?? false)).toList()
        : rows;
    final canType = widget.canEdit && _savedAt == null, typed = _typed().length;
    return PopScope(
      canPop: typed == 0 && !_saving,
      onPopInvokedWithResult: (done, _) async {
        if (done || _saving) return;
        final nav = Navigator.of(context);
        if (await confirmAction(context, title: 'Leave without saving?', message: 'The quantities you typed will be lost.', yes: 'Leave', danger: true)) nav.pop();
      },
      child: Column(children: [
      Material(
        color: AppColors.bgCard,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: SizedBox(width: double.infinity, child: Wrap(spacing: 8, runSpacing: 4, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
            OutlinedButton.icon(
              onPressed: _loading ? null : _pickDay,
              icon: const Icon(Icons.event_outlined, size: 18),
              label: Text(DateFormat('EEE, d MMM yyyy').format(_day)),
            ),
            FilterChip(
              label: const Text('Planned now'),
              selected: _onlyToday,
              onSelected: (v) => setState(() => _onlyToday = v),
            ),
          ])),
        ),
      ),
      if (_savedAt != null) SavedCopyNote(savedAt: _savedAt!),
      Expanded(
        child: _loading
            ? const EdoxLoader()
            : _err != null
                ? LoadError(_err!, onRetry: _load)
                : RefreshIndicator(
                    onRefresh: _refresh,
                    child: shown.isEmpty
                        ? ListView(children: [
                            Padding(
                              padding: const EdgeInsets.all(32),
                              child: Text(
                                rows.isEmpty
                                    ? 'No approved L1 Schedule for this project yet.'
                                    : 'Nothing planned for this day. Turn off "Planned now" to see every activity.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: AppColors.textSecondary),
                              ),
                            ),
                          ])
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(0, 8, 0, 96),
                            itemCount: shown.length,
                            itemBuilder: (_, i) => _row(shown[i]),
                          ),
                  ),
      ),
      if (canType && rows.isNotEmpty)
        BottomBar(
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _saving || typed == 0 ? null : _save,
                icon: _saving
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.save_outlined),
                label: Text(typed == 0 ? 'Type a quantity to save' : 'Save $typed ${typed == 1 ? 'quantity' : 'quantities'}'),
              ),
            ),
        ),
    ]));
  }

  Widget _row(Map<String, dynamic> r) {
    final key = '${r['activityKey']}';
    final unit = r['unit'] ?? '';
    final entries = (r['entries'] as List? ?? []).cast<Map>();
    final planned = (r['plannedQty'] as num?) ?? 0;
    final doneTotal = ((r['doneBeforeToday'] as num?) ?? 0) + entries.fold<num>(0, (s, e) => s + ((e['qty'] as num?) ?? 0));
    final muted = TextStyle(color: AppColors.textSecondary, fontSize: 12);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${r['itemName'] ?? key}', style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text('Planned ${fmtQty(planned)} $unit, done ${fmtQty(doneTotal)}'
              '${planned > 0 ? ' (${(doneTotal * 100 / planned).toStringAsFixed(1)}%)' : ''}', style: muted),
          Text('Month target ${fmtQty(r['monthTarget'])}, done ${fmtQty(r['doneThisMonth'])}'
              '   Week target ${fmtQty(r['weekTarget'])}, done ${fmtQty(r['doneThisWeek'])}', style: muted),
          for (final e in entries)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(children: [
                Icon(Icons.check_circle, size: 16, color: AppColors.success),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('${fmtQty(e['qty'])} $unit${e['location'] != null ? ', ${e['location']}' : ''}'
                      '${e['createdBy'] != null ? ', ${e['createdBy']}' : ''}', style: const TextStyle(fontSize: 13)),
                ),
                if (widget.canEdit && _savedAt == null)
                  IconButton(
                    tooltip: 'Delete entry',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.delete_outline_outlined, size: 20, color: AppColors.accent3),
                    onPressed: () => _deleteEntry(e),
                  ),
              ]),
            ),
          if (widget.canEdit && _savedAt == null) ...[
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _c(_qty, key),
                  onChanged: (_) => setState(() {}), // the button counts them
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(isDense: true, labelText: 'Done today', suffixText: '$unit'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _c(_loc, key),
                  decoration: InputDecoration(isDense: true, labelText: 'Location', hintText: r['location']?.toString()),
                ),
              ),
            ]),
          ],
        ]),
      ),
    );
  }
}

class _ReportTab extends StatefulWidget {
  const _ReportTab();
  @override
  State<_ReportTab> createState() => _ReportTabState();
}

class _ReportTabState extends State<_ReportTab> with AutomaticKeepAliveClientMixin {
  DateTime _month0 = DateTime(DateTime.now().year, DateTime.now().month);
  Map<String, dynamic>? _data;
  String? _err;
  bool _loading = true;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      final d = await ApiService.instance.get('$_base/achievement/summary', params: {'month': _month(_month0)});
      if (mounted) setState(() => _data = d is Map ? Map<String, dynamic>.from(d) : {});
    } on ApiException catch (e) {
      if (mounted) setState(() => _err = e.message);
    } catch (e) {
      if (mounted) setState(() => _err = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _shift(int by) {
    setState(() => _month0 = DateTime(_month0.year, _month0.month + by));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final now = DateTime.now();
    final atLatest = _month0.year == now.year && _month0.month == now.month;
    return Column(children: [
      _MonthBar(month: _month0, onPrev: () => _shift(-1), onNext: atLatest ? null : () => _shift(1)),
      Expanded(
        child: _loading
            ? const EdoxLoader()
            : _err != null
                ? LoadError(_err!, onRetry: _load)
                : RefreshIndicator(onRefresh: _load, child: _body()),
      ),
    ]);
  }

  Widget _body() {
    final t = Map<String, dynamic>.from((_data?['totals'] as Map?) ?? {});
    final rows = [for (final x in (_data?['rows'] as List? ?? [])) Map<String, dynamic>.from(x as Map)];
    final rupee = NumberFormat.compactCurrency(locale: 'en_IN', symbol: '₹');
    num v(String k) => (t[k] as num?) ?? 0;
    String pctOf(num a, num b) => b > 0 ? '${(a * 100 / b).toStringAsFixed(1)}%' : '—';
    return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Wrap(spacing: 18, runSpacing: 10, children: [
            _stat('Done (value)', rupee.format(v('doneValue')), pctOf(v('doneValue'), v('plannedValue'))),
            _stat('Plan to date', rupee.format(v('planToDateValue')), null),
            _stat('This month', rupee.format(v('monthDoneValue')), pctOf(v('monthDoneValue'), v('monthTargetValue'))),
            _stat('Month target', rupee.format(v('monthTargetValue')), null),
          ]),
        ),
      ),
      if (_data?['monthlyNo'] == null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
          child: Text('No approved monthly plan for this month — month targets are blank.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        ),
      if (rows.isEmpty)
        Padding(
          padding: const EdgeInsets.all(32),
          child: Text('No approved L1 Schedule for this project yet.',
              textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
        ),
      for (final r in rows)
        Card(
          margin: const EdgeInsets.only(top: 8),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('${r['itemName']}', style: const TextStyle(fontWeight: FontWeight.w600))),
                Pill('${r['state']}', planStateColor(r['state']?.toString())),
              ]),
              const SizedBox(height: 6),
              _bar(r['overallPct']),
              const SizedBox(height: 4),
              Text('Done ${fmtQty(r['doneQty'])} of ${fmtQty(r['plannedQty'])} ${r['unit'] ?? ''}'
                  ', plan to date ${fmtQty(r['planToDateQty'])}', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              Text('Month ${fmtQty(r['monthDoneQty'])} / ${fmtQty(r['monthTargetQty'])}'
                  '${r['monthPct'] != null ? ' (${r['monthPct']}%)' : ''}'
                  ', ${fmtDate(r['plannedStart'])} → ${fmtDate(r['plannedFinish'])}',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ]),
          ),
        ),
    ]);
  }

  Widget _stat(String label, String value, String? sub) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
        Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        if (sub != null) Text(sub, style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
      ]);

  Widget _bar(dynamic pct) {
    final p = ((pct as num?) ?? 0).clamp(0, 100) / 100;
    return Row(children: [
      Expanded(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(value: p.toDouble(), minHeight: 7, backgroundColor: AppColors.divider),
        ),
      ),
      const SizedBox(width: 8),
      Text(pct == null ? '—' : '$pct%', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
    ]);
  }
}

class _MonthBar extends StatelessWidget {
  final DateTime month;
  final VoidCallback? onPrev, onNext;
  const _MonthBar({required this.month, this.onPrev, this.onNext});
  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.bgCard,
        child: Row(children: [
          IconButton(onPressed: onPrev, icon: const Icon(Icons.chevron_left_outlined), tooltip: 'Previous month'),
          Expanded(
            child: Text(DateFormat('MMMM yyyy').format(month),
                textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
          IconButton(onPressed: onNext, icon: const Icon(Icons.chevron_right), tooltip: 'Next month'),
        ]),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
//  MICRO PLANNING (view)
// ─────────────────────────────────────────────────────────────────────────────
Widget _note(Widget child) => Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: child);

class MicroPlanScreen extends StatefulWidget {
  const MicroPlanScreen({super.key});
  @override
  State<MicroPlanScreen> createState() => _MicroPlanScreenState();
}

class _MicroPlanScreenState extends State<MicroPlanScreen> {
  DateTime _month0 = DateTime(DateTime.now().year, DateTime.now().month);
  Map<String, dynamic>? _data;
  String? _err;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      final d = await ApiService.instance.get('$_base/micro/by-month', params: {'month': _month(_month0)});
      if (mounted) setState(() => _data = d is Map ? Map<String, dynamic>.from(d) : {});
    } on ApiException catch (e) {
      if (mounted) setState(() => _err = e.message);
    } catch (e) {
      if (mounted) setState(() => _err = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _shift(int by) {
    setState(() => _month0 = DateTime(_month0.year, _month0.month + by));
    _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: PPAppBar(title: 'Micro Planning', subtitle: ApiService.instance.currentProject?['projectName']?.toString()),
        body: Column(children: [
          _MonthBar(month: _month0, onPrev: () => _shift(-1), onNext: () => _shift(1)),
          Expanded(
            child: _loading
                ? const EdoxLoader()
                : _err != null
                    ? LoadError(_err!, onRetry: _load)
                    : RefreshIndicator(onRefresh: _load, child: _body()),
          ),
        ]),
      );

  Widget _body() {
    final items = [for (final x in (_data?['items'] as List? ?? [])) Map<String, dynamic>.from(x as Map)];
    final muted = TextStyle(fontSize: 12, color: AppColors.textSecondary);
    // The server answers 404 when the month has no approved monthly plan.
    if (_data?['monthlyId'] == null) {
      return ListView(children: [
        Padding(
          padding: const EdgeInsets.all(32),
          child: Text('No approved monthly plan for ${DateFormat('MMM yyyy').format(_month0)} yet.',
              textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
        ),
      ]);
    }
    return ListView(padding: const EdgeInsets.fromLTRB(0, 10, 0, 24), children: [
      _note(Text('Monthly plan ${_data?['monthlyNo'] ?? ''}, ${_data?['workflowStatus'] ?? ''}'
          '${_data?['editable'] == true ? '' : ' (not the live plan)'}', style: muted)),
      _note(Text('Week targets are set on the web.', style: muted)),
      for (final w in (_data?['warnings'] as List? ?? []))
        Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 0), child: Text('$w', style: TextStyle(fontSize: 12, color: AppColors.accent3))),
      if (items.isEmpty)
        Padding(padding: const EdgeInsets.all(32), child: Text('No activities in this plan.', textAlign: TextAlign.center, style: muted)),
      for (final it in items)
        Card(
          margin: const EdgeInsets.only(top: 8),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${it['itemName']}', style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('Month target ${fmtQty(it['monthTarget'])} ${it['unit'] ?? ''}, weeks ${fmtQty(it['weekTotal'])}', style: muted),
              const SizedBox(height: 6),
              for (final w in (it['weeks'] as List? ?? []).cast<Map>())
                if (w['targetQty'] != null || ((w['achievedQty'] as num?) ?? 0) > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Row(children: [
                      SizedBox(width: 92, child: Text('Wk ${DateFormat('d MMM').format(DateTime.parse('${w['weekStart']}'))}',
                          style: const TextStyle(fontSize: 13))),
                      Expanded(
                        child: Text('${fmtQty(w['achievedQty'])} / ${fmtQty(w['targetQty'])}'
                            '${w['responsibleName'] != null ? ', ${w['responsibleName']}' : ''}'
                            '${w['location'] != null ? ', ${w['location']}' : ''}',
                            style: TextStyle(
                                fontSize: 13,
                                color: w['targetQty'] != null && ((w['achievedQty'] as num?) ?? 0) >= (w['targetQty'] as num)
                                    ? AppColors.success
                                    : AppColors.textPrimary)),
                      ),
                    ]),
                  ),
            ]),
          ),
        ),
    ]);
  }
}
