import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../config/module_registry.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/highlight.dart';
import '../../widgets/pp_widgets.dart';
import '../common/detail_screen.dart';
import '../common/filtered_report_screen.dart' show FilterCell;
import '../common/list_screen.dart';
import '../common/print_view_screen.dart';
import '../common/remote_view.dart';
import '../project/project_picker.dart';

const _months = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String _time(dynamic iso) {
  final d = DateTime.tryParse('${iso ?? ''}');
  return d == null ? '–' : DateFormat('hh:mm a').format(d);
}

String _dayType(dynamic t) => switch ('$t') { 'Sunday' => 'Weekly off', 'National' => 'National holiday', 'Working' => 'Working day', _ => txt(t) };
String _range(Map r) => r['to_date'] == null || r['to_date'] == r['from_date'] ? day(r['from_date']) : '${day(r['from_date'])} to ${day(r['to_date'])}';

void _openModule(BuildContext context, String key, Map<String, dynamic> r) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => DetailScreen(module: moduleByKey(key)!, record: r)));

// ── HR Dashboard ─────────────────────────────────────────────────────────────

/// The company's HR figures, for every project or one of them.
class _AllEmployees extends StatefulWidget {
  const _AllEmployees();
  @override
  State<_AllEmployees> createState() => _AllEmployeesState();
}

class _AllEmployeesState extends State<_AllEmployees> with AutomaticKeepAliveClientMixin {
  Map<String, dynamic>? _project; // null: every project

  @override
  bool get wantKeepAlive => true;

  static Future<List<Map<String, dynamic>>> _projects() async {
    final d = asMap(await ApiService.instance.get('/hr/dashboard', params: {'view': 'hr'}, projectScoped: false));
    return [for (final p in asRows(d['projects'])) {'id': p['id'], 'projectCode': p['code'], 'projectName': p['name'], 'clientName': '${p['count']} employees'}];
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Column(children: [
      Material(
        color: AppColors.bgCard,
        child: FilterCell('Project', projectPickLabel(_project), () async {
          final v = await pickProjectFilter(context, selected: _project?['projectCode']?.toString(), load: _projects);
          if (v != null && mounted) setState(() => _project = v.project);
        }),
      ),
      Divider(height: 1, color: AppColors.divider),
      Expanded(
        child: RemoteView(
          path: '/hr/dashboard', what: 'HR Dashboard', builder: _HrDashboardScreenState._company,
          params: {'view': 'hr', if (_project != null) 'project_id': '${_project!['id']}'},
        ),
      ),
    ]);
  }
}

/// Own HR page for everyone; HR staff also get the company view.
class HrDashboardScreen extends StatefulWidget {
  const HrDashboardScreen({super.key});
  @override
  State<HrDashboardScreen> createState() => _HrDashboardScreenState();
}

class _HrDashboardScreenState extends State<HrDashboardScreen> {
  bool? _canHr;

  @override
  void initState() {
    super.initState();
    ApiService.instance
        .get('/hr/dashboard', params: {'view': 'self'}, projectScoped: false)
        .then((d) { if (mounted) setState(() => _canHr = asMap(d)['can_hr'] == true); })
        .catchError((_) { if (mounted) setState(() => _canHr = false); });
  }

  static Widget _view(String view) => RemoteView(
        path: '/hr/dashboard', params: {'view': view}, what: 'HR Dashboard',
        builder: _company,
      );

  @override
  Widget build(BuildContext context) {
    final hr = _canHr == true;
    return DefaultTabController(
      key: ValueKey(hr),
      length: hr ? 2 : 1,
      child: Scaffold(
        appBar: const PPAppBar(title: 'HR Dashboard'),
        body: Column(children: [
          if (hr) const PPTabs(['My HR', 'All Employees']),
          Expanded(child: TabBarView(children: [_view('self'), if (hr) const _AllEmployees()])),
        ]),
      ),
    );
  }

  static List<Widget> _company(BuildContext c, dynamic d) => asMap(d)['mode'] == 'hr' ? _hr(c, asMap(d)) : _self(c, asMap(d));

  static List<Widget> _self(BuildContext context, Map<String, dynamic> d) {
    final e = asMap(d['employee']);
    if (e.isEmpty) {
      return [
        const SliverToBoxAdapter(
          child: EmptyState(icon: Icons.person_off_outlined, title: 'No employee record',
              message: 'Your login is not linked to an employee, so attendance, leave and payslips are not available. Ask HR to link it.'),
        ),
        ..._holidays(d),
      ];
    }
    final t = asMap(d['today_record']), ms = asMap(d['month_summary']), ap = asMap(d['approvals']);
    final waiting = ((ap['leave'] ?? 0) as num) + ((ap['comp_off'] ?? 0) as num);
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: AppColors.bgCard,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(txt(e['full_name']), style: AppText.heading.copyWith(fontSize: 18)),
                const SizedBox(height: 2),
                Text(joinText([e['designation'], e['department'], e['emp_code']]), style: AppText.sub),
                const SizedBox(height: 10),
                FactRow('Reports to', txt(e['manager'])),
                FactRow('Joined', day(e['date_of_joining'])),
                if (waiting > 0) FactRow('Requests waiting for you', '$waiting', valueColor: AppColors.warning),
              ]),
            ),
          ),
        ),
      ),
      figureSection(title: 'Today, ${_dayType(d['day_type']).toLowerCase()}', columns: 3, [
        ('Checked in', _time(t['check_in_at']), null, null),
        ('Checked out', _time(t['check_out_at']), null, null),
        ('Hours', count(t['work_hours']), null, null),
      ]),
      figureSection(title: 'This month', columns: 5, [
        ('Present', count(ms['P'] ?? 0), AppColors.success, null),
        ('Half day', count(ms['HD'] ?? 0), null, null),
        ('Absent', count(ms['A'] ?? 0), (ms['A'] ?? 0) == 0 ? null : AppColors.danger, null),
        ('Leave', count(ms['L'] ?? 0), null, null),
        ('Holiday', count(ms['H'] ?? 0), null, null),
      ]),
      ...rowSection('Leave balance', [
        for (final b in asRows(d['balances']))
          InfoRow(txt(b['name']), sub: 'Taken ${count(b['taken'])} of ${count(b['credited'])}', value: '${count(b['available'] ?? b['balance'])} left'),
      ]),
      ...rowSection('My payslips', [
        for (final p in asRows(d['payslips']))
          InfoRow('${_months[(p['month'] as num?)?.toInt() ?? 0]} ${p['year']}', sub: 'Gross ${money(p['gross'])}', value: money(p['net_pay']), status: p['status']?.toString(),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PayslipScreen(id: p['id'], title: '${_months[(p['month'] as num?)?.toInt() ?? 0]} ${p['year']}')))),
      ]),
      ...rowSection('My leave requests', [for (final r in asRows(d['requests'])) _leaveRow(context, r)]),
      ...rowSection('My letters', [
        for (final l in asRows(d['letters']))
          InfoRow('${txt(l['letter_type'])[0].toUpperCase()}${txt(l['letter_type']).substring(1)} letter', sub: joinText([l['ref_no'], day(l['letter_date'])]), status: l['status']?.toString(),
              onTap: () => openDocumentView(context, moduleByKey('offer_letter')!, l, title: txt(l['ref_no'], 'Letter'))),
      ]),
      ...rowSection('My team today', [for (final p in asRows(d['team'])) _person(p)]),
      ..._holidays(d),
    ];
  }

  static InfoRow _person(Map<String, dynamic> p, [VoidCallback? onTap]) => InfoRow(txt(p['full_name']),
      sub: joinText([p['designation'], p['site'], if (p['check_in'] != null) 'In ${_time(p['check_in'])}']),
      status: '${p['today'] ?? ''}' == '-' || p['today'] == null ? null : p['leave'] != null ? 'On leave' : '${p['today']}', onTap: onTap);

  static List<Widget> _holidays(Map<String, dynamic> d) => rowSection('Upcoming holidays', [
        for (final h in asRows(d['holidays'])) InfoRow(txt(h['name']), sub: h['type']?.toString(), value: day(h['date'])),
      ]);

  static List<Widget> _hr(BuildContext context, Map<String, dynamic> d) {
    final f = asMap(d['figures']), p = asMap(d['pending']), pay = asMap(d['payroll']), st = asMap(d['statutory']);
    return [
      figureSection(title: 'Today', [
        ('Employees', count(f['headcount']), null, null),
        ('Present', count(f['present']), AppColors.success, null),
        ('On leave', count(f['on_leave']), null, null),
        ('Not marked', count(f['not_marked']), (f['not_marked'] ?? 0) == 0 ? null : AppColors.warning, null),
        ('Joined this month', count(f['joined_this_month']), null, null),
        ('On notice', count(f['on_notice']), null, null),
      ]),
      ...rowSection('Waiting for action', [
        InfoRow('Leave requests', value: count(p['leave'])),
        InfoRow('Comp-off claims', value: count(p['comp_off'])),
        InfoRow('Onboarding not finished', value: count(p['onboarding'])),
        InfoRow('Exits and settlements open', value: count(p['exits'])),
      ]),
      if (pay.isNotEmpty)
        ...rowSection('Payroll, ${_months[(pay['month'] as num?)?.toInt() ?? 0]} ${pay['year']}', [
          InfoRow('Net pay', sub: '${count(pay['employees'])} employee${pay['employees'] == 1 ? '' : 's'}', value: money(pay['net'])),
          InfoRow('Paid', value: count(pay['paid'])),
          InfoRow('Not paid', value: count(pay['pending'])),
        ]),
      if (st.isNotEmpty)
        ...rowSection('Statutory', [
          InfoRow('Still to pay', value: money(st['due'])),
          InfoRow('Overdue', value: count(st['overdue']), valueColor: (st['overdue'] ?? 0) == 0 ? null : AppColors.danger),
        ]),
      ...rowSection('By department', [
        for (final r in asRows(d['departments_today']))
          InfoRow(txt(r['department']), sub: '${count(r['present'])} present, ${count(r['on_leave'])} on leave', value: count(r['headcount'])),
      ]),
      ...rowSection('On leave this week', [
        for (final r in asRows(d['on_leave_week'])) InfoRow(txt(r['employee_name']), sub: joinText([r['department'], r['leave_name'] ?? r['leave_code']]), value: _range(r)),
      ]),
      ...rowSection('Coming up', [
        for (final x in asRows(d['probation'])) InfoRow(txt(x['full_name']), sub: x['overdue'] == true ? 'Probation ended, confirm' : 'Probation ends', value: day(x['date'])),
        for (final x in asRows(d['birthdays'])) InfoRow(txt(x['full_name']), sub: 'Birthday', value: day(x['date'])),
        for (final x in asRows(d['anniversaries'])) InfoRow(txt(x['full_name']), sub: '${x['years']} years with us', value: day(x['date'])),
      ]),
      ..._holidays(d),
      ...rowSection('Employees', [
        for (final e in asRows(d['people'])) _person(e, () => _openModule(context, 'employee_management', e)),
      ]),
    ];
  }
}

InfoRow _leaveRow(BuildContext context, Map<String, dynamic> r, {bool who = false}) => InfoRow(
      who ? txt(r['employee_name']) : txt(r['leave_name'] ?? r['leave_code']),
      sub: joinText([if (who) r['leave_name'] ?? r['leave_code'], _range(r), '${count(r['days'])} days']),
      status: txt(r['status']),
      onTap: () => showRecordSheet(context, r, txt(r['request_no'], 'Leave request')),
    );

class PayslipScreen extends StatelessWidget {
  final dynamic id;
  final String title;
  const PayslipScreen({super.key, required this.id, required this.title});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: PPAppBar(title: 'Payslip', subtitle: title),
        body: RemoteView(
          path: '/hr/dashboard/my-payslip/$id', what: 'the payslip',
          builder: (c, raw) {
            final d = asMap(raw);
            Widget part(String t, List<(String, String)> keys, String total, String totalKey) => SliverToBoxAdapter(
                  child: SectionCard(title: t, child: Column(children: [
                    for (final (l, k) in keys) FactRow(l, money(d[k])),
                    Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Divider(height: 1, color: AppColors.divider)),
                    FactRow(total, money(d[totalKey]), strong: true),
                  ])),
                );
            return [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: AppColors.bgCard,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Net pay', style: AppText.sub),
                        const SizedBox(height: 2),
                        Text(money(d['net_pay']), style: AppText.hero),
                        const SizedBox(height: 6),
                        Text('Paid for ${count(d['days_worked'])} of ${count(d['working_days'])} days', style: AppText.meta.copyWith(fontSize: 13)),
                      ]),
                    ),
                  ),
                ),
              ),
              part('Earnings', const [('Basic', 'basic'), ('HRA', 'hra'), ('Special allowance', 'special_allowance'), ('Other allowances', 'other_allowances'), ('Bonus', 'bonus')], 'Gross', 'gross'),
              part('Deductions', const [('Provident fund', 'pf'), ('ESI', 'esi'), ('Professional tax', 'pt'), ('TDS', 'tds'), ('Loss of pay', 'lop')], 'Total deductions', 'total_deductions'),
            ];
          },
        ),
      );
}

// ── Attendance ───────────────────────────────────────────────────────────────

/// My month as a calendar. People with Attendance rights also see everyone.
class AttendanceScreen extends StatefulWidget {
  final ErpModule module;
  const AttendanceScreen({super.key, required this.module});
  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _day = DateTime.now();
  static final _ym = DateFormat('yyyy-MM'), _ymd = DateFormat('yyyy-MM-dd');

  Widget _stepper(String label, VoidCallback back, VoidCallback? next, {VoidCallback? onTap}) => Material(
        color: AppColors.bgCard,
        child: SizedBox(
          height: 48,
          child: Row(children: [
            IconButton(tooltip: 'Previous', onPressed: back, icon: Icon(Icons.chevron_left, color: AppColors.accent)),
            Expanded(child: InkWell(onTap: onTap, child: Center(child: Text(label, style: AppText.title)))),
            IconButton(tooltip: 'Next', onPressed: next, icon: Icon(Icons.chevron_right, color: next == null ? AppColors.divider : AppColors.accent)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final all = widget.module.hasPermission;
    final now = DateTime.now();
    return DefaultTabController(
      length: all ? 3 : 1,
      child: Scaffold(
        appBar: const PPAppBar(title: 'Attendance'),
        body: Column(children: [
          if (all) const PPTabs(['Mine', 'By Day', 'Register']),
          Expanded(
            child: TabBarView(children: [
              _monthView('/hr/attendance/me', _mine, now),
              if (all)
                Column(children: [
                  _stepper(DateFormat('EEE, dd MMM yyyy').format(_day), () => setState(() => _day = DateTime(_day.year, _day.month, _day.day - 1)),
                      _ymd.format(_day) == _ymd.format(now) ? null : () => setState(() => _day = DateTime(_day.year, _day.month, _day.day + 1)),
                      onTap: () async {
                    final d = await showDatePicker(context: context, firstDate: DateTime(2020), lastDate: now, initialDate: _day);
                    if (d != null && mounted) setState(() => _day = d);
                  }),
                  Divider(height: 1, color: AppColors.divider),
                  Expanded(child: RemoteView(path: '/hr/attendance/day', params: {'date': _ymd.format(_day)}, what: 'attendance', builder: _byDay)),
                ]),
              if (all) _monthView('/hr/attendance/register', _register, now),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _monthView(String path, List<Widget> Function(BuildContext, dynamic) b, DateTime now) => Column(children: [
        _stepper(DateFormat('MMMM yyyy').format(_month), () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
            _month.year == now.year && _month.month == now.month ? null : () => setState(() => _month = DateTime(_month.year, _month.month + 1))),
        Divider(height: 1, color: AppColors.divider),
        Expanded(child: RemoteView(path: path, params: {'month': _ym.format(_month)}, what: 'attendance', builder: b)),
      ]);

  static Color _codeColor(String c) => switch (c) {
        'P' => AppColors.success,
        'A' => AppColors.danger,
        'HD' => AppColors.warning,
        'L' || 'CO' => AppColors.accent,
        _ => AppColors.textMuted,
      };

  List<Widget> _mine(BuildContext context, dynamic raw) {
    final d = asMap(raw), s = asMap(d['summary']);
    final days = asRows(d['days']);
    if (asMap(d['employee']).isEmpty) {
      return const [SliverToBoxAdapter(child: EmptyState(icon: Icons.person_off_outlined, title: 'No employee record', message: 'Your login is not linked to an employee. Ask HR to link it.'))];
    }
    return [
      figureSection(columns: 5, [
        ('Present', count(s['P'] ?? 0), AppColors.success, null),
        ('Half day', count(s['HD'] ?? 0), null, null),
        ('Absent', count(s['A'] ?? 0), (s['A'] ?? 0) == 0 ? null : AppColors.danger, null),
        ('Leave', count(s['L'] ?? 0), null, null),
        ('Off', count(((s['H'] ?? 0) as num) + ((s['WO'] ?? 0) as num)), null, null),
      ]),
      SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.only(bottom: 8), child: _calendar(context, days))),
      ...rowSection('Check-ins', [
        for (final x in days.reversed)
          if (asMap(x['record']) case final r when r['check_in_at'] != null)
            InfoRow(day(x['date']), sub: txt(r['check_in_site'], ''), value: '${_time(r['check_in_at'])} – ${_time(r['check_out_at'])}',
                onTap: () => showRecordSheet(context, r, day(x['date']))),
      ]),
    ];
  }

  Widget _calendar(BuildContext context, List<Map<String, dynamic>> days) {
    final lead = days.isEmpty ? 0 : (DateTime.tryParse('${days.first['date']}')?.weekday ?? 1) - 1;
    final cells = <Widget>[
      for (var i = 0; i < lead; i++) const SizedBox(),
      for (final x in days) _cell(context, x),
    ];
    while (cells.length % 7 != 0) { cells.add(const SizedBox()); }
    return Material(
      color: AppColors.bgCard,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
        child: Column(children: [
          Row(children: [for (final w in const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']) Expanded(child: Center(child: Text(w, style: AppText.meta)))]),
          const SizedBox(height: 6),
          for (var r = 0; r < cells.length; r += 7) Row(children: [for (var c = 0; c < 7; c++) Expanded(child: cells[r + c])]),
        ]),
      ),
    );
  }

  Widget _cell(BuildContext context, Map<String, dynamic> x) {
    final d = DateTime.tryParse('${x['date']}'), code = txt(x['code'], ''), n = DateTime.now();
    final today = d != null && d.year == n.year && d.month == n.month && d.day == n.day;
    return Semantics(
      label: '${day(x['date'])} $code',
      child: Container(
        height: 50,
        margin: const EdgeInsets.all(1),
        decoration: today ? BoxDecoration(border: Border.all(color: AppColors.accent, width: 1.4), borderRadius: BorderRadius.circular(6)) : null,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('${d?.day ?? ''}', style: AppText.body.copyWith(height: 1.2, fontWeight: today ? FontWeight.w700 : FontWeight.w400)),
          Text(code.isEmpty || code == '-' ? ' ' : code, style: TextStyle(color: _codeColor(code), fontSize: 11.5, height: 1.3, fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }

  List<Widget> _byDay(BuildContext context, dynamic raw) {
    final d = asMap(raw), rows = asRows(d['rows']);
    final present = rows.where((r) => asMap(r['record'])['check_in_at'] != null).length;
    return [
      figureSection([
        ('Staff', '${rows.length}', null, null),
        ('Checked in', '$present', AppColors.success, null),
        ('On leave', '${rows.where((r) => r['leave'] != null).length}', null, null),
      ]),
      ...rowSection(_dayType(d['day_type']), [
        for (final r in rows)
          if (asMap(r['record']) case final rec)
            InfoRow(txt(r['full_name']), sub: joinText([r['designation'], rec['check_in_site']]),
                value: rec['check_in_at'] == null ? null : '${_time(rec['check_in_at'])} – ${_time(rec['check_out_at'])}',
                status: r['leave'] != null ? 'On leave' : rec['check_in_at'] == null ? 'Not marked' : txt(rec['status'], 'Present')),
      ]),
    ];
  }

  List<Widget> _register(BuildContext context, dynamic raw) => rowSection('', empty: 'No employees.', [
        for (final r in asRows(asMap(raw)['rows']))
          if (asMap(r['totals']) case final t)
            InfoRow(txt(r['full_name']), sub: joinText([r['emp_code'], r['department']]),
                value: joinText(['P ${count(t['P'] ?? 0)}', 'A ${count(t['A'] ?? 0)}', 'L ${count(t['L'] ?? 0)}'])),
      ]);
}

// ── Leave ────────────────────────────────────────────────────────────────────

class LeaveScreen extends StatelessWidget {
  final ErpModule module;
  const LeaveScreen({super.key, required this.module});

  @override
  Widget build(BuildContext context) {
    final all = module.hasPermission;
    return DefaultTabController(
      length: all ? 3 : 1,
      child: Scaffold(
        appBar: const PPAppBar(title: 'Leave'),
        body: Column(children: [
          if (all) const PPTabs(['Mine', 'Requests', 'Balances']),
          Expanded(
            child: TabBarView(children: [
              const RemoteView(path: '/hr/leave/me', what: 'leave', builder: _mine),
              if (all)
                const ModuleListBody(
                  module: ErpModule(key: 'leave_requests', title: 'requests', endpoint: '/hr/leave/requests', params: {'scope': 'all'}, projectScoped: false,
                      titleKey: 'employee_name', subtitleKey: 'leave_name', dateKey: 'from_date', statusKey: 'status', metaKeys: ['request_no', 'department']),
                ),
              if (all) RemoteView(path: '/hr/leave/balances', params: {'year': '${DateTime.now().year}'}, what: 'balances', builder: _balances),
            ]),
          ),
        ]),
      ),
    );
  }

  static List<Widget> _mine(BuildContext context, dynamic raw) {
    final d = asMap(raw);
    if (asMap(d['employee']).isEmpty) {
      return const [SliverToBoxAdapter(child: EmptyState(icon: Icons.person_off_outlined, title: 'No employee record', message: 'Your login is not linked to an employee. Ask HR to link it.'))];
    }
    return [
      ...rowSection('Balance', [
        for (final b in asRows(d['balances']))
          InfoRow(txt(b['name']), sub: joinText(['Taken ${count(b['taken'])}', 'Credited ${count(b['credited'])}', if ((b['pending'] ?? 0) != 0) '${count(b['pending'])} waiting']),
              value: '${count(b['available'] ?? b['balance'])} left'),
      ]),
      ...rowSection('My requests', [for (final r in asRows(d['requests'])) _leaveRow(context, r)], empty: 'You have not asked for leave yet.'),
      ...rowSection('Comp-off', [
        for (final c in asRows(d['comp_offs'])) InfoRow(day(c['att_date']), sub: txt(c['comp_off_leave'], ''), value: '${count(c['comp_off_days'])} days', status: txt(c['comp_off_status'])),
      ]),
      ...rowSection('Holidays', [for (final h in asRows(d['holidays'])) InfoRow(txt(h['name']), sub: h['type']?.toString(), value: day(h['date'] ?? h['holiday_date']))]),
    ];
  }

  static List<Widget> _balances(BuildContext context, dynamic raw) {
    final d = asMap(raw);
    final types = {for (final t in asRows(d['types'])) '${t['id']}': txt(t['name'])};
    num avail(dynamic b) => b is num ? b : b is Map ? (b['available'] ?? b['balance'] ?? 0) as num : 0;
    return rowSection('', empty: 'No employees.', [
      for (final r in asRows(d['rows']))
        if (asMap(r['balances']) case final b)
          InfoRow(txt(r['full_name']), sub: joinText([r['emp_code'], r['department']]), value: '${count(b.values.fold<num>(0, (a, x) => a + avail(x)))} days',
              onTap: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => DraggableScrollableSheet(
                      expand: false,
                      builder: (_, ctrl) => ListView(controller: ctrl, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
                        const SheetHandle(),
                        Text(txt(r['full_name']), style: AppText.heading),
                        const SizedBox(height: 8),
                        for (final e in b.entries) FactRow(types[e.key] ?? e.key, count(avail(e.value))),
                      ]),
                    ),
                  )),
    ]);
  }
}

// ── Organisation structure ───────────────────────────────────────────────────

class OrgStructureScreen extends StatefulWidget {
  const OrgStructureScreen({super.key});
  @override
  State<OrgStructureScreen> createState() => _OrgStructureScreenState();
}

class _OrgStructureScreenState extends State<OrgStructureScreen> {
  String _q = '';
  Map<String, dynamic>? _project = ApiService.instance.currentProject; // null: every project

  static Future<List<Map<String, dynamic>>> _projects() async {
    final d = asMap(await ApiService.instance.get('/hr/org-structure', projectScoped: false));
    return [for (final p in asRows(d['projects'])) {'projectCode': p['code'] ?? p['projectCode'], 'projectName': p['name'] ?? p['projectName']}];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const PPAppBar(title: 'Organization Structure'),
        body: Column(children: [
          Material(color: AppColors.bgCard, child: Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 10), child: SearchField(hint: 'Search post or person', onChanged: (v) => setState(() => _q = v.trim().toLowerCase())))),
          Material(
            color: AppColors.bgCard,
            child: FilterCell('Project', projectPickLabel(_project), () async {
              final v = await pickProjectFilter(context, selected: _project?['projectCode']?.toString(), load: _projects);
              if (v != null && mounted) setState(() => _project = v.project);
            }),
          ),
          Divider(height: 1, color: AppColors.divider),
          Expanded(child: SearchScope(words: _q.isEmpty ? const [] : [_q], child: RemoteView(path: '/hr/org-structure', what: 'the chart', builder: _chart))),
        ]),
      );

  List<Widget> _chart(BuildContext context, dynamic raw) {
    final d = asMap(raw);
    final teams = {for (final t in asRows(d['teams'])) t['id']: txt(t['name'])};
    final code = _project?['projectCode']?.toString();
    final pid = asRows(d['projects']).where((p) => '${p['code']}' == code).map((p) => p['id']).firstOrNull;
    final rows = <Widget>[];
    for (final p in asRows(d['positions'])) {
      final dept = p['departmentId'] == null;
      final people = {
        for (final x in asRows(p['people'])) if (x['projectId'] == null || pid == null || x['projectId'] == pid) txt(x['name'] ?? x['username']),
      }.toList();
      if (_q.isNotEmpty && !'${p['title']} ${people.join(' ')}'.toLowerCase().contains(_q)) continue;
      final level = ((p['level'] as num?)?.toInt() ?? 1).clamp(1, 7);
      rows.add(Material(
        color: AppColors.bgCard,
        child: Container(
          margin: EdgeInsets.only(left: 16 + (_q.isEmpty ? (level - 1) * 14.0 : 0)),
          padding: const EdgeInsets.fromLTRB(0, 10, 16, 10),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.divider))),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 44, child: Text(txt(p['number'], ''), style: AppText.meta)),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                HText(txt(p['title']), style: AppText.body.copyWith(fontWeight: dept ? FontWeight.w600 : FontWeight.w500)),
                HText(people.isEmpty ? (dept ? teams[p['teamId']] ?? '' : 'Vacant') : people.join(', '),
                    style: AppText.meta.copyWith(color: people.isEmpty && !dept ? AppColors.warning : null)),
              ]),
            ),
          ]),
        ),
      ));
    }
    return [
      if (rows.isEmpty) const SliverToBoxAdapter(child: EmptyState(icon: Icons.search_off_outlined, title: 'Nothing found'))
      else SliverList.builder(itemCount: rows.length, itemBuilder: (_, i) => rows[i]),
    ];
  }
}
