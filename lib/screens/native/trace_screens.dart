import 'dart:async';
import 'package:flutter/material.dart';
import '../../services/api_service.dart';
import '../../services/record_utils.dart';
import '../../theme/app_theme.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/highlight.dart';
import '../../widgets/pp_widgets.dart';
import '../common/detail_screen.dart';
import '../common/filtered_report_screen.dart' show FilterCell;
import '../common/remote_view.dart';
import '../project/project_picker.dart';

/// Find any document, then follow it from requisition to payment.
class TraceabilityScreen extends StatefulWidget {
  const TraceabilityScreen({super.key});
  @override
  State<TraceabilityScreen> createState() => _TraceabilityScreenState();
}

class _TraceabilityScreenState extends State<TraceabilityScreen> {
  String _q = '';
  Map<String, dynamic>? _project; // null: every project
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const PPAppBar(title: 'Traceability'),
        body: Column(children: [
          Material(
            color: AppColors.bgCard,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: SearchField(
                hint: 'Document number, item or party',
                onChanged: (v) {
                  _t?.cancel();
                  _t = Timer(const Duration(milliseconds: 350), () { if (mounted) setState(() => _q = v.trim()); });
                },
              ),
            ),
          ),
          Divider(height: 1, color: AppColors.divider),
          Material(
            color: AppColors.bgCard,
            child: FilterCell('Project', projectPickLabel(_project), () async {
              final v = await pickProjectFilter(context, selected: _project?['projectCode']?.toString(), load: _projects);
              if (v != null && mounted) setState(() => _project = v.project);
            }),
          ),
          Divider(height: 1, color: AppColors.divider),
          Expanded(
            child: SearchScope(
              words: SearchScope.split(_q),
              child: RemoteView(path: '/traceability/workbench/search', params: {'q': _q, if (_project != null) 'projectCode': '${_project!['projectCode']}'}, what: 'documents', builder: _results),
            ),
          ),
        ]),
      );

  /// The projects whose documents this user may trace.
  static Future<List<Map<String, dynamic>>> _projects() async {
    final d = asMap(await ApiService.instance.get('/traceability/workbench/context', projectScoped: false));
    return [for (final p in asRows(d['projects'])) {'projectCode': p['code'], 'projectName': p['name']}];
  }

  List<Widget> _results(BuildContext context, dynamic raw) {
    final rows = asRows(raw);
    if (rows.isEmpty) return const [SliverToBoxAdapter(child: EmptyState(icon: Icons.search_off_outlined, title: 'No document found', message: 'Try the document number, an item name or a party.'))];
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final r in rows) { groups.putIfAbsent(txt(r['typeLabel']), () => []).add(r); }
    return [
      if (_q.isEmpty) SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 4), child: Text('Newest documents', style: AppText.sub))),
      for (final g in groups.entries)
        ...rowSection(g.key, [
          for (final r in g.value)
            InfoRow(txt(r['itemName'] ?? r['docNo']), sub: joinText([if (r['itemName'] != null) r['docNo'], day(r['date']), r['party'], r['projectCode']]), status: r['status']?.toString().replaceAll('_', ' '),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TraceFlowScreen(type: '${r['docType']}', id: r['docId'], title: txt(r['docNo']))))),
        ]),
    ];
  }
}

class TraceFlowScreen extends StatelessWidget {
  final String type, title;
  final dynamic id;
  const TraceFlowScreen({super.key, required this.type, required this.id, required this.title});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: PPAppBar(title: title, subtitle: 'Document flow'),
        body: RemoteView(path: '/traceability/workbench/flow', params: {'type': type, 'id': '$id', 'mode': 'LINEAGE'}, what: 'the flow', builder: _flow),
      );

  static List<Widget> _flow(BuildContext context, dynamic raw) {
    final d = asMap(raw), nodes = asRows(d['nodes']), ex = asRows(d['exceptions']);
    final stages = [for (final s in asRows(d['stages'])) if (nodes.any((n) => n['stage'] == s['key'])) s];
    return [
      if (ex.isNotEmpty)
        ...rowSection('Needs attention', [
          for (final e in ex) InfoRow(txt(e['message']), leading: Icon(e['severity'] == 'error' ? Icons.error : Icons.warning_amber, size: 20, color: e['severity'] == 'error' ? AppColors.danger : AppColors.warning)),
        ]),
      if (stages.isEmpty) const SliverToBoxAdapter(child: EmptyState(icon: Icons.route_outlined, title: 'Nothing linked yet')),
      for (final (i, s) in stages.indexed)
        SliverToBoxAdapter(
          child: _Stage(
            label: txt(s['label']), first: i == 0, last: i == stages.length - 1,
            nodes: [for (final n in nodes) if (n['stage'] == s['key']) n],
          ),
        ),
    ];
  }
}

/// One stage of the flow on a running line.
class _Stage extends StatelessWidget {
  final String label;
  final List<Map<String, dynamic>> nodes;
  final bool first, last;
  const _Stage({required this.label, required this.nodes, required this.first, required this.last});

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.bgCard,
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: 44,
              child: Column(children: [
                Container(width: 1.5, height: 17, color: first ? Colors.transparent : AppColors.divider),
                Icon(Icons.radio_button_checked, size: 16, color: AppColors.accent),
                Expanded(child: Container(width: 1.5, color: last ? Colors.transparent : AppColors.divider)),
              ]),
            ),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(padding: const EdgeInsets.fromLTRB(0, 15, 16, 4), child: Text(label, style: AppText.sub.copyWith(fontWeight: FontWeight.w600, color: AppColors.accent))),
                for (final n in nodes)
                  InkWell(
                    onTap: n['restricted'] == true ? null : () => showRecordSheet(context, n, '${txt(n['typeLabel'])} ${txt(n['docNo'], '')}'),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(0, 8, 16, 10),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(n['restricted'] == true ? txt(n['typeLabel']) : txt(n['docNo']), style: AppText.title.copyWith(fontSize: 14.5, fontWeight: n['isStart'] == true ? FontWeight.w700 : FontWeight.w500)),
                            Text(n['restricted'] == true ? 'You don\'t have access to this document' : joinText([n['typeLabel'], day(n['date']), n['party']]), style: AppText.meta),
                          ]),
                        ),
                        const SizedBox(width: 12),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 140),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            if (n['amount'] is num) Text(money(n['amount']), style: AppText.amount.copyWith(fontSize: 14)),
                            if (n['status'] != null) StatusBadge('${n['status']}'.replaceAll('_', ' ')),
                          ]),
                        ),
                      ]),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
      );
}

// ── 360° view of a vendor or item ────────────────────────────────────────────

class SubjectScreen extends StatelessWidget {
  final String kind, name;
  final dynamic id;
  const SubjectScreen({super.key, required this.kind, required this.id, required this.name});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: PPAppBar(title: name, subtitle: RecordUtils.humanize(kind)),
        body: RemoteView(
          path: '/search/360/$kind/$id', what: 'the record',
          builder: (c, raw) {
            final d = asMap(raw), p = asMap(d['profile']);
            return [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: AppColors.bgCard,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(txt(p['name']), style: AppText.heading.copyWith(fontSize: 18)),
                        const SizedBox(height: 4),
                        Row(children: [
                          Expanded(child: Text(joinText([p['code'], p['typeLabel']]), style: AppText.sub)),
                          if (p['status'] != null) StatusBadge('${p['status']}', size: 13),
                        ]),
                        const SizedBox(height: 8),
                        for (final f in (p['fields'] is List ? p['fields'] as List : const []))
                          if (f is List && f.length > 1 && txt(f[1], '').isNotEmpty) FactRow('${f[0]}', RecordUtils.format('${f[0]}', f[1])),
                      ]),
                    ),
                  ),
                ),
              ),
              ...rowSection('Records', empty: 'Nothing you can open here.', [
                for (final t in asRows(d['tabs']))
                  InfoRow(txt(t['label']), onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => _SubjectTab(kind: kind, id: id, name: name, tab: t)))),
              ]),
            ];
          },
        ),
      );
}

class _SubjectTab extends StatelessWidget {
  final String kind, name;
  final dynamic id;
  final Map<String, dynamic> tab;
  const _SubjectTab({required this.kind, required this.id, required this.name, required this.tab});

  @override
  Widget build(BuildContext context) {
    final k = '${tab['kind']}', key = '${tab['key']}';
    final base = '/search/360/$kind/$id';
    return Scaffold(
      appBar: PPAppBar(title: txt(tab['label']), subtitle: name),
      body: RemoteView(
        path: k == 'ledger' ? '$base/ledger' : k == 'table' ? '$base/table' : '$base/docs',
        params: k == 'ledger' ? null : k == 'table' ? {'key': key} : {'type': key, 'limit': '300'},
        what: txt(tab['label']),
        builder: (c, raw) {
          final d = asMap(raw), rows = asRows(d['rows'] ?? d['entries'] ?? raw);
          final cols = asRows(d['columns']);
          if (rows.isEmpty) return const [SliverToBoxAdapter(child: EmptyState(icon: Icons.inbox_outlined, title: 'No records'))];
          return [
            if (d['closingBalance'] is num || d['summary'] is Map)
              figureSection([
                for (final e in (d['summary'] is Map ? asMap(d['summary']) : d).entries)
                  if (e.value is num && RecordUtils.isMoney(e.key)) (RecordUtils.humanize(e.key), money(e.value), null, null),
              ]),
            const SliverToBoxAdapter(child: SizedBox(height: 8)),
            ...rowSection('', [
              for (final r in rows)
                if (cols.isNotEmpty)
                  InfoRow(txt(r[cols.first['accessor']]), sub: joinText([for (final x in cols.skip(1).take(3)) RecordUtils.format('${x['accessor']}', r[x['accessor']])]), onTap: () => showRecordSheet(c, r, txt(r[cols.first['accessor']])))
                else
                  InfoRow(txt(r['docNo'] ?? r['voucherNo'] ?? r['particular']), sub: joinText([day(r['date']), r['projectCode'], if (r['qty'] != null) 'Qty ${count(r['qty'])}']),
                      value: r['amount'] is num ? money(r['amount']) : r['debit'] is num && r['debit'] != 0 ? '${money(r['debit'])} Dr' : r['credit'] is num ? '${money(r['credit'])} Cr' : null,
                      status: r['status']?.toString().replaceAll('_', ' '), onTap: () => showRecordSheet(c, r, txt(r['docNo'] ?? r['voucherNo']))),
            ]),
            if (d['hasMore'] == true)
              SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.all(16), child: Text('Showing the newest ${rows.length}. Open the module to see older ones.', textAlign: TextAlign.center, style: AppText.meta))),
          ];
        },
      ),
    );
  }
}

/// Documents of any kind by number, item or party.
Future<List<Map<String, dynamic>>> findDocuments(String q) async {
  try {
    final rows = asRows(await ApiService.instance.get('/traceability/workbench/search', params: {'q': q}, projectScoped: false));
    return [for (final r in rows) if (r['docId'] != null) r].take(8).toList();
  } catch (_) {
    return const []; // same as below
  }
}

/// Vendors or items whose name or code matches.
Future<List<Map<String, dynamic>>> quickSearch(String type, String q) async {
  try {
    return asRows(await ApiService.instance.get('/search/quick', params: {'type': type, 'q': q, 'limit': '8'}, projectScoped: false));
  } catch (_) {
    return const []; // no right to search masters, or offline: modules still show
  }
}
