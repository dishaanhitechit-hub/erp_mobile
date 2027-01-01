import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../config/access_control.dart';
import '../../config/module_registry.dart';
import '../../services/api_service.dart';
import '../../services/offline_store.dart';
import '../../services/record_changes.dart';
import '../../services/record_utils.dart';
import '../../theme/app_theme.dart';
import '../../theme/icon_styles.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/highlight.dart';
import '../../widgets/paged_rows.dart';
import '../../widgets/pp_widgets.dart';
import '../common/detail_screen.dart';
import '../common/list_screen.dart';
import '../common/module_router.dart';
import '../common/remote_view.dart';
import '../common/session.dart';
import '../entry/record_actions.dart' show entryBases;

// ── Approvals ────────────────────────────────────────────────────────────────

/// Which module holds a document waiting for approval (names used by the
/// server's approval dashboard, matched loosely).
ErpModule? moduleForDoc(String key, String label) {
  final k = key.toLowerCase();
  final direct = moduleByKey(k);
  if (direct != null && direct.detail != null) return direct;
  const alias = {
    'grn': 'goods_received_note', 'gin': 'goods_issue_note', 'srn': 'service_received_note', 'pw_order': 'service_order', 'brr': 'bill_receive_register',
    'purchase_bill': 'purchases', 'sale_bill': 'sale', 'bill_payment': 'payment_list', 'payment_voucher': 'payment_list', 'contra_entry': 'contra',
    'journal': 'journal_entry', 'petty_cash_budget': 'petty_cash_budget', 'petty_cash_docket_voucher': 'petty_cash_docket', 'docket_voucher': 'petty_cash_docket',
    'sale_receipt_billing': 'receipt_billing', 'og_sale_order': 'sale_order', 'budget': 'budget_master', 'uncertain_allocation': 'uncertified_statement',
    'dc': 'delivery_challan', 'logistics_bill': 'logistics_bill_register', 'fund_transfer': 'fund_head_transfer', 'l1': 'l1_schedule', 'monthly': 'monthly_planning',
    'asset_opening': 'am_opening_registration', 'asset_loan_return': 'am_loan_return', 'asset_loan_incident': 'am_loan_incident', 'asset_disposal': 'am_depreciation_disposal',
    'log_book': 'log_book', 'log_entry': 'log_entry',
  };
  final a = alias[k];
  if (a != null) return moduleByKey(a);
  final l = label.toLowerCase();
  for (final s in allSections) {
    for (final m in s.modules) {
      for (final v in m.views.isEmpty ? [m] : m.views) {
        if (v.detail != null && (v.title.toLowerCase() == l || m.title.toLowerCase() == l)) return v;
      }
    }
  }
  return null;
}

/// Is this user an approver in any project? Asked once per start, and only when
/// the open project does not already say so.
Future<void> refreshApprovalAccess() async {
  const key = 'approver_elsewhere';
  try {
    final prefs = await SharedPreferences.getInstance();
    ApprovalAccess.set(prefs.getBool(key) ?? false);
    if (ApprovalAccess.here) return;
    final t = asMap(asMap(await ApiService.instance.get('/workflow/my-dashboard', projectScoped: false))['totals']);
    final yes = [t['approverProjects'], t['pending']].any((n) => n is num && n > 0);
    ApprovalAccess.set(yes);
    await prefs.setBool(key, yes);
  } catch (_) {} // offline: what was known last time
}

class ApprovalsScreen extends StatelessWidget {
  const ApprovalsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const PPAppBar(title: 'My Approvals', subtitle: 'All my projects'),
        body: RemoteView(path: '/workflow/my-dashboard', what: 'approvals', reloadOn: _decided, builder: _build),
      );

  static final _decided = Listenable.merge([for (final m in entryBases.keys) RecordChanges.of(m)]);

  static List<Widget> _build(BuildContext context, dynamic raw) {
    final d = asMap(raw), t = asMap(d['totals']), mo = asMap(t['month']);
    return [
      figureSection([
        ('Waiting for me', count(t['pending']), (t['pending'] ?? 0) == 0 ? null : AppColors.warning, null),
        ('Raised by me', count(t['waiting']), null, null),
        ('Done this month', count(t['doneMonth']), null, null),
        ('Approved', count(mo['approved']), AppColors.success, null),
        ('Sent back', count(mo['reback']), null, null),
        ('Rejected', count(mo['rejected']), null, null),
      ]),
      ...rowSection('Waiting for my approval', [for (final x in asRows(d['pendingItems'])) _item(context, x)], empty: 'Nothing is waiting for you.'),
      ...rowSection('Raised by me, still pending', [for (final x in asRows(d['waitingItems'])) _item(context, x)]),
      ...rowSection('By project', [
        for (final p in asRows(d['projects']))
          InfoRow(txt(p['projectName'] ?? p['projectCode']), sub: joinText([p['projectCode'], '${count(p['doneMonth'])} done this month']), value: '${count(p['pending'])} pending'),
      ]),
      ...rowSection('My recent decisions', [
        for (final r in asRows(d['recent']))
          InfoRow(txt(r['label']), sub: joinText([r['projectCode'], RecordUtils.format('createdAt', r['createdTs']), r['comments']]),
              status: switch ('${r['action']}') { 'approved' => 'Approved', 'reback' => 'Sent back (reback)', _ => 'Rejected' }),
      ]),
    ];
  }

  static InfoRow _item(BuildContext context, Map<String, dynamic> x) {
    final m = moduleForDoc(txt(x['key'], ''), txt(x['label'], ''));
    final age = x['ageDays'];
    return InfoRow(
      txt(x['docNo']),
      sub: joinText([x['label'], x['projectCode'], if (x['level'] != null) 'Level ${x['level']}']),
      value: age is num ? (age < 1 ? 'Today' : '${age.floor()} day${age.floor() == 1 ? '' : 's'}') : null,
      valueColor: age is num && age >= 7 ? AppColors.danger : null,
      onTap: m == null
          ? null
          : () => Navigator.push(context, MaterialPageRoute(builder: (_) => DetailScreen(module: m, record: {m.idKey: x['id'], if (m.titleKey != null) m.titleKey!: x['docNo'], 'projectCode': x['projectCode']}))),
    );
  }
}

// ── Inventory ────────────────────────────────────────────────────────────────

class InventoryScreen extends StatelessWidget {
  const InventoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final code = ApiService.instance.projectCode ?? '';
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: PPAppBar(title: 'Inventory', subtitle: projectLine(const ErpModule(key: 'x', title: ''))),
        body: Column(children: [
          const PPTabs(['Materials', 'Assets', 'Closing Stock']),
          Expanded(
            child: TabBarView(children: [
              _StockTab(key: const ValueKey('m'), params: {'project_code': code, 'item_category': 'MAT_001', 'page': '1', 'limit': '1000'}),
              const ModuleListBody(
                module: ErpModule(key: 'am_reg_assets', title: 'assets', endpoint: '/asset-management/register', idKey: 'assetCode', titleKey: 'assetName',
                    subtitleKey: 'categoryName', metaKeys: ['assetDisplayCode', 'trackingMode']),
              ),
              ModuleListBody(
                module: ErpModule(key: 'closing_stock', title: 'closing stock', endpoint: '/resource/stock/closing-stock/list', detail: '/resource/stock/closing-stock',
                    params: {'project_code': code}, dateKey: 'closingDate', titleKey: 'fyCode', amountKey: 'totalValue', statusKey: 'status'),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Stock grouped by cost centre, searchable, built as you scroll.
class _StockTab extends StatefulWidget {
  final Map<String, String> params;
  const _StockTab({super.key, required this.params});
  @override
  State<_StockTab> createState() => _StockTabState();
}

class _StockTabState extends State<_StockTab> {
  String _q = '';

  @override
  Widget build(BuildContext context) => Column(children: [
        Material(
          color: AppColors.bgCard,
          child: Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 10), child: SearchField(hint: 'Search item or code', onChanged: (v) => setState(() => _q = v.trim().toLowerCase()))),
        ),
        Divider(height: 1, color: AppColors.divider),
        Expanded(child: SearchScope(words: SearchScope.split(_q), child: RemoteView(path: '/resource/stock/list', params: widget.params, what: 'stock', builder: _build))),
      ]);

  List<Widget> _build(BuildContext context, dynamic raw) {
    final groups = raw is Map ? asRows(raw['data']) : asRows(raw);
    var total = 0.0;
    final out = <Widget>[];
    for (final g in groups) {
      total += (g['totalStockAmount'] as num? ?? 0).toDouble();
      final items = [
        for (final i in asRows(g['items']))
          if (_q.isEmpty || SearchScope.hits('${i['itemName']} ${i['itemCode']} ${g['ccName']}', _q)) i,
      ];
      if (items.isEmpty) continue;
      out.addAll(rowSection(txt(g['ccName'] ?? g['ccCode'], 'Other items'), [
        for (final i in items)
          InfoRow(
            txt(i['itemName'] ?? i['itemCode']),
            sub: joinText([i['itemCode'], if (i['rate'] != null) '@ ${money(i['rate'])}']),
            value: '${count(i['stockQty'])} ${txt(i['unit'], '')}'.trim(),
            valueColor: (i['stockQty'] as num? ?? 0) < 0 ? AppColors.danger : null,
            onTap: () => _movements(context, i),
          ),
      ]));
    }
    return [
      if (_q.isEmpty) figureSection(columns: 2, [('Stock value', money(total), total < 0 ? AppColors.danger : null, null), ('Cost centres', '${groups.length}', null, null)]),
      if (out.isEmpty) SliverToBoxAdapter(child: EmptyState(icon: Icons.inventory_2_outlined, title: _q.isEmpty ? 'No stock yet' : 'No matching item')),
      ...out,
    ];
  }

  void _movements(BuildContext context, Map<String, dynamic> i) => Navigator.push(
      context, MaterialPageRoute(builder: (_) => StockMovementsScreen(project: widget.params['project_code']!, item: i)));
}

/// Receipts and issues of one item, newest first, with the stock left after each. More rows load while
/// scrolling, as far back as there are any.
class StockMovementsScreen extends StatefulWidget {
  final String project;
  final Map<String, dynamic> item;
  final Future<PageData> Function(int page, int limit)? fetch;
  const StockMovementsScreen({super.key, required this.project, required this.item, this.fetch});
  @override
  State<StockMovementsScreen> createState() => _StockMovementsScreenState();
}

class _StockMovementsScreenState extends State<StockMovementsScreen> with PagedRows<StockMovementsScreen> {
  Map<String, dynamic> _sum = const {};
  bool _loading = true;
  int? _total;
  String? _error;
  DateTime? _savedAt;

  Map<String, dynamic> get i => widget.item;

  @override
  void initState() {
    super.initState();
    _load();
    NetworkStatus.instance.backOnline.addListener(_load);
  }

  @override
  void dispose() {
    NetworkStatus.instance.backOnline.removeListener(_load);
    super.dispose();
  }

  @override
  Future<PageData> fetchPage(int page, int limit) => widget.fetch?.call(page, limit) ?? ApiService.instance.getPage('/resource/stock/item-movements',
      params: {'project_code': widget.project, 'item_code': '${i['itemCode']}', 'is_asset': '${i['isAsset'] == true}'}, projectScoped: false, page: page, limit: limit);

  Future<void> _load() async {
    try {
      final p = await reloadRows();
      if (p == null || !mounted) return;
      setState(() { _sum = asMap(asMap(p.data)['summary']); _total = p.total; _savedAt = p.savedAt; _error = null; _loading = false; });
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 401) return handleSessionExpired(context);
      setState(() { _error = e.message; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = '$e'; _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: PPAppBar(title: txt(i['itemName'] ?? i['itemCode']), subtitle: 'Stock movements'),
        body: _error != null && rows.isEmpty
            ? LoadFailed(what: 'movements', message: _error, onRetry: _load)
            : FadeIn(
                when: !_loading,
                before: const SkeletonRows(rows: 12),
                child: () => LoadMore(
                  onMore: loadMoreRows,
                  child: RefreshIndicator(
                    onRefresh: _load,
                    child: ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
                      itemCount: rows.length + 2,
                      itemBuilder: (c, n) => n == 0 ? _head() : n == rows.length + 1 ? moreFooter() : _row(c, rows[n - 1]),
                    ),
                  ),
                ),
              ),
      );

  Widget _head() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_savedAt != null) SavedCopyNote(savedAt: _savedAt!),
        Material(
          color: AppColors.bgCard,
          child: FigureStrip([
            ('Received', count(_sum['totalReceivedQty']), null, null),
            ('Issued', count(_sum['totalIssuedQty']), null, null),
            ('In stock', '${count(_sum['stockQty'])} ${txt(_sum['unit'], '')}'.trim(), (_sum['stockQty'] as num? ?? 0) < 0 ? AppColors.danger : null, null),
          ]),
        ),
        const SizedBox(height: 8),
        if (rows.isEmpty)
          const Padding(padding: EdgeInsets.only(top: 40), child: EmptyState(icon: Icons.inventory_2_outlined, title: 'No movements yet'))
        else
          Material(color: AppColors.bgCard, child: SectionHeading(_total == null ? 'Movements' : 'Movements (${count(_total)})')),
      ]);

  Widget _row(BuildContext c, Map<String, dynamic> e) {
    final received = e['type'] == 'GRN';
    return InfoRow(
      txt(e['no']),
      sub: joinText([day(e['date']), received ? 'Received' : 'Issued', e['storeLocation'] ?? e['useLocation'], 'Stock left ${count(e['balQty'])}']),
      value: received ? '+${count(e['qtyIn'])}' : '−${count(e['qtyOut'])}',
      onTap: () => showRecordSheet(c, e, txt(e['no'])),
    );
  }
}

// ── Asset dashboards ─────────────────────────────────────────────────────────

class AssetDashboardScreen extends StatelessWidget {
  final bool company;
  const AssetDashboardScreen({super.key, this.company = false});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: PPAppBar(title: company ? 'Company Assets' : 'Asset Dashboard', subtitle: company ? 'All projects' : projectLine(const ErpModule(key: 'x', title: ''))),
        body: RemoteView(
          path: company ? '/asset-management/org-dashboard' : '/asset-management/dashboard',
          projectScoped: !company, what: 'the dashboard', builder: company ? _org : _site),
      );

  static List<Widget> _org(BuildContext context, dynamic raw) {
    final d = asMap(raw), t = asMap(d['totals']);
    return [
      figureSection([('Owned', count(t['owned']), null, null), ('Lent out', count(t['lentOut']), null, null), ('Value', money(t['ownedValue']), null, null)]),
      ...rowSection('Projects', [
        for (final p in asRows(d['projects']))
          InfoRow(txt(p['projectName'] ?? p['projectCode']), sub: joinText(['At site ${count(p['atSite'])}', 'Borrowed ${count(p['borrowed'])}', 'Lent ${count(p['lentOut'])}']), value: money(p['ownedValue'])),
      ]),
      ...rowSection('Loans between projects', [
        for (final l in asRows(d['loanPairs'])) InfoRow('${txt(l['lender'] ?? l['from'])} → ${txt(l['borrower'] ?? l['to'])}', value: count(l['qty'] ?? l['outstanding'])),
      ]),
      ...rowSection('Maintenance and disposal by month', [
        for (final m in asRows(d['months']).reversed)
          if ((m['maintenanceCost'] ?? 0) != 0 || (m['disposedValue'] ?? 0) != 0)
            InfoRow(RecordUtils.format('month', m['month']), sub: 'Disposed ${money(m['disposedValue'])}', value: money(m['maintenanceCost'])),
      ]),
    ];
  }

  static List<Widget> _site(BuildContext context, dynamic raw) {
    final d = asMap(raw), k = asMap(d['kpis']), t = asMap(d['tiles']);
    void go(String key) { final m = moduleByKey(key); if (m != null) openModule(context, m); }
    (String, String, Color?, VoidCallback?) attn(String l, String f, String key, {bool bad = false}) =>
        (l, count(t[f]), (t[f] ?? 0) == 0 ? null : bad ? AppColors.danger : AppColors.warning, () => go(key));
    return [
      figureSection([
        ('At site', count(k['atSite']), null, null), ('Owned', count(k['owned']), null, null), ('Available', count(k['available']), null, null),
        ('In use', count(k['in_use']), null, null), ('Lent out', count(k['lentOut']), null, null), ('Borrowed', count(k['borrowed']), null, null),
      ]),
      figureSection(columns: 2, [('Value at site', money(k['atSiteValue']), null, null), ('Value owned', money(k['ownedValue']), null, null)]),
      figureSection(title: 'Needs attention', columns: 4, [
        attn('Receipts to confirm', 'receiptsToConfirm', 'am_asset_receipt'), attn('Units to tag', 'unitsToTag', 'am_tag_units'),
        attn('Overdue custody', 'overdueCustody', 'am_daily_issue_return', bad: true), attn('Service due', 'serviceDue', 'am_maintenance_repair'),
        attn('Overdue lent', 'overdueLent', 'am_asset_loans', bad: true), attn('Overdue borrowed', 'overdueBorrowed', 'am_asset_loans', bad: true),
        attn('Under repair', 'openMaintenance', 'am_maintenance_repair'), attn('Disposals pending', 'disposalsPending', 'am_depreciation_disposal'),
      ]),
      ...rowSection('Alerts', [for (final a in asRows(d['alerts'])) InfoRow(txt(a['title'] ?? a['message']), sub: a['title'] == null ? null : txt(a['message'], ''))]),
      ...rowSection('With people', [for (final c in asRows(d['custodians'])) InfoRow(txt(c['custodianName'] ?? c['name']), value: count(c['qty'] ?? c['outstanding']))]),
      ...rowSection('With other projects', [for (final c in asRows(d['counterparties'])) InfoRow(txt(c['projectCode'] ?? c['counterparty']), value: count(c['qty'] ?? c['outstanding']))]),
      ...rowSection('Assets', [
        for (final a in asRows(d['byAsset']))
          InfoRow(txt(a['assetName'] ?? a['assetCode']), sub: joinText([a['assetCode'], for (final b in asMap(a['buckets']).entries) '${RecordUtils.humanize(b.key)} ${count(b.value)}']), value: count(a['atSite'])),
      ]),
    ];
  }
}

// ── Central Accounting: dashboard and health ─────────────────────────────────

class AccountingDashboardScreen extends StatelessWidget {
  const AccountingDashboardScreen({super.key});

  static const _groups = {
    'Ledger and statements': ['accounting_ledger', 'accounting_trial_balance', 'accounting_profit_loss', 'accounting_balance_sheet'],
    'Subsidiary ledgers': ['accounting_vendor_ledger', 'accounting_customer_ledger', 'accounting_bank_ledger', 'accounting_cc_ledger', 'accounting_group_ledger'],
    'Registers and books': ['accounting_day_book', 'accounting_voucher_register', 'accounting_project_summary'],
    'Outstanding and GST': ['accounting_outstanding_payables', 'accounting_outstanding_receivables', 'accounting_gst_summary'],
    'Administration': ['accounting_financial_year', 'accounting_health', 'accounting_opening_balance'],
  };

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const PPAppBar(title: 'Central Accounting'),
        body: CustomScrollView(slivers: [
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
          for (final g in _groups.entries)
            ...rowSection(g.key, [
              for (final k in g.value)
                if (moduleByKey(k) case final m? when m.canView)
                  InfoRow(m.title, sub: m.about, leading: Icon(styled(m.icon), size: 22, color: AppColors.accent), onTap: () => openModule(context, m)),
            ]),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ]),
      );
}

class AccountingHealthScreen extends StatelessWidget {
  const AccountingHealthScreen({super.key});

  static const _label = {'ok': 'OK', 'info': 'For information', 'warn': 'Check: pending', 'error': 'Error'};

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const PPAppBar(title: 'Accounting Health'),
        body: RemoteView(
          path: '/finance/accounting/posting-audit', what: 'the health check',
          builder: (c, raw) {
            final d = asMap(raw), s = asMap(d['summary']);
            String val(dynamic v) => v is Map ? [for (final e in v.entries) '${RecordUtils.humanize('${e.key}')} ${e.value is num ? RecordUtils.number(e.value) : e.value}'].join(', ') : v is num ? RecordUtils.number(v) : txt(v, '');
            List<Widget> table(String title, dynamic rows) => rowSection(title, [
                  for (final r in asRows(rows))
                    InfoRow(txt(r.values.firstWhere((v) => v is String, orElse: () => '–')), onTap: () => showRecordSheet(c, r, title)),
                ]);
            return [
              figureSection(columns: 4, [
                ('Errors', count(s['error'] ?? 0), (s['error'] ?? 0) == 0 ? null : AppColors.danger, null),
                ('To check', count(s['warn'] ?? 0), (s['warn'] ?? 0) == 0 ? null : AppColors.warning, null),
                ('Info', count(s['info'] ?? 0), null, null),
                ('OK', count(s['ok'] ?? 0), AppColors.success, null),
              ]),
              ...rowSection('Checks', [
                for (final x in asRows(d['checks']))
                  InfoRow(txt(x['title']), sub: joinText([val(x['value']), if (x['status'] != 'ok') x['hint']]), status: _label['${x['status']}'] ?? txt(x['status']),
                      onTap: asRows(x['detail']).isEmpty ? null : () => showRecordSheet(c, {'detail': x['detail']}, txt(x['title']))),
              ]),
              ...table('Sales pipeline', d['salesPipeline']),
              ...table('Purchase pipeline', d['purchasePipeline']),
            ];
          },
        ),
      );
}

// ── Roles & user assignment ──────────────────────────────────────────────────

class RolesScreen extends StatelessWidget {
  const RolesScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const PPAppBar(title: 'Roles & Users', subtitle: 'Choose a project'),
        body: RemoteView(
          path: '/setting/project-list', what: 'projects',
          builder: (c, raw) => [
            const SliverToBoxAdapter(child: SizedBox(height: 8)),
            ...rowSection('', empty: 'No projects.', [
              for (final p in asRows(raw))
                InfoRow(txt(p['projectName']), sub: joinText([p['projectCode'], p['clientName']]),
                    onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => _ProjectRoles(code: '${p['projectCode']}', name: txt(p['projectName'])))))
            ]),
          ],
        ),
      );
}

class _ProjectRoles extends StatelessWidget {
  final String code, name;
  const _ProjectRoles({required this.code, required this.name});

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: PPAppBar(title: name, subtitle: code),
          body: Column(children: [
            const PPTabs(['Designations', 'Approvers']),
            Expanded(
              child: TabBarView(children: [
                RemoteView(
                  path: '/setting/project-designations/${Uri.encodeComponent(code)}', what: 'designations',
                  builder: (c, raw) {
                    final d = asMap(raw), teams = {for (final t in asRows(d['teams'])) t['id']: txt(t['name'])};
                    return rowSection('', empty: 'No designations on this project.', [
                      for (final n in asRows(d['nodes']))
                        InfoRow(txt(n['name']),
                            sub: joinText([teams[n['teamId']], [for (final p in asRows(n['people'])) txt(p['name'])].join(', ')]),
                            value: '${count(n['viewCount'])} view', status: (n['editCount'] ?? 0) == 0 ? null : '${count(n['editCount'])} edit'),
                    ]);
                  },
                ),
                RemoteView(
                  path: '/setting/approval-path/list', params: {'projectCode': code}, what: 'approvers',
                  builder: (c, raw) {
                    final rows = raw is Map ? [for (final v in raw.values) ...asRows(v)] : asRows(raw);
                    return rowSection('', empty: 'No approval path is set for this project.', [
                      for (final r in rows)
                        InfoRow(RecordUtils.humanize(txt(r['moduleName'] ?? r['moduleCode'])),
                            sub: joinText([for (final a in asRows(r['approverUsers'])) 'L${a['level'] ?? ''} ${txt(a['userName'])}']),
                            onTap: () => showRecordSheet(c, r, RecordUtils.humanize(txt(r['moduleName'] ?? r['moduleCode'])))),
                    ]);
                  },
                ),
              ]),
            ),
          ]),
        ),
      );
}
