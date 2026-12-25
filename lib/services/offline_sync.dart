import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/access_control.dart';
import '../config/module_registry.dart';
import 'api_service.dart';
import '../widgets/paged_rows.dart';
import 'calm.dart';
import 'comm_api.dart';
import 'mis_api.dart';
import 'offline_store.dart';
import 'record_utils.dart';
import 'report_params.dart';

/// Downloads everything the user can see in the current project so the app
/// works without internet: every module list, the latest records' details,
/// reports and the communication lists. Responses land in [OfflineStore]
/// through the normal [ApiService.get] path.
class OfflineSync extends ChangeNotifier {
  OfflineSync._();
  static final instance = OfflineSync._();

  static const lastSyncKey = 'offline_last_sync';
  static const _autoEvery = Duration(hours: 6);

  /// Details saved per module (newest first).
  static const detailsPerModule = 20;

  bool running = false;
  double progress = 0; // 0..1
  String step = '';
  DateTime? lastSync;
  String? lastError;

  Future<void> loadLastSync() async {
    final prefs = await SharedPreferences.getInstance();
    final t = prefs.getInt('${lastSyncKey}_${ApiService.instance.projectCode}');
    lastSync = t == null ? null : DateTime.fromMillisecondsSinceEpoch(t);
    notifyListeners();
  }

  /// Run in the background when the last sync is old. Details only on Wi-Fi.
  Future<void> autoSync() async {
    if (running || ApiService.instance.projectCode == null) return;
    await loadLastSync();
    if (lastSync != null && DateTime.now().difference(lastSync!) < _autoEvery) return;
    final wifi = await NetworkStatus.instance.isWifi();
    await run(details: wifi);
  }

  Future<void> run({bool details = true}) async {
    if (running) return;
    final api = ApiService.instance;
    final project = api.projectCode;
    if (project == null) return;
    running = true;
    progress = 0;
    lastError = null;
    step = 'Starting…';
    notifyListeners();

    final jobs = <(String, Future<void> Function())>[
      for (final s in allSections)
        for (final m in s.modules)
          if (m.canView && m.available) ...[
            if (_screens(m) case final l when l.isNotEmpty) (m.title, () => _pool(l)),
            // tabs are saved one by one; ledgers that need an account picked first can't be
            for (final v in m.leaves)
              if (v.endpoint != null && v.picker == null)
                (v.title == m.title || m.views.isEmpty ? m.title : '${m.title}, ${v.title}', () => _module(v, details)),
          ],
    ];
    final total = jobs.length + 1;
    var done = 0;
    var failures = 0;
    void tick(String s) {
      done++;
      progress = (done / total).clamp(0, 1);
      step = s;
      notifyListeners();
    }

    try {
      // Communication: chats, people, pings, alerts, notices.
      step = 'Chats & alerts';
      notifyListeners();
      await Future.wait([
        _safe(CommApi.conversations),
        _safe(CommApi.directory),
        _safe(CommApi.receivedPings),
        _safe(CommApi.sentPings),
        _safe(() => CommApi.notificationsPage(1, PagedRows.pageSize)),
        _safe(CommApi.announcements),
        _safe(api.projects),
      ]);
      final convs = await _safe(CommApi.conversations) ?? [];
      await _pool([
        for (final c in convs.take(15))
          if (c['conversationId'] ?? c['id'] case final id?) () => CommApi.messages((id as num).toInt()),
      ]);
      tick('Chats & alerts');
      if (!NetworkStatus.instance.online) throw const OfflineException();

      for (final (title, job) in jobs) {
        if (api.projectCode != project) throw const _Stopped('You switched project, so saving stopped.');
        step = title;
        notifyListeners();
        await Calm.wait(); // never while the user is scrolling
        try {
          await job();
        } on ApiException catch (e) {
          if (e.unreachable) throw const OfflineException();
          if (e.code == 401) throw _Stopped(e.message);
          failures++; // no access to this one — skip
        }
        tick(title);
      }

      lastSync = DateTime.now();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('${lastSyncKey}_$project', lastSync!.millisecondsSinceEpoch);
      step = failures == 0 ? 'Done' : 'Done ($failures skipped)';
      await OfflineStore.instance.prune();
    } on _Stopped catch (e) {
      lastError = e.message;
      step = 'Stopped';
    } on OfflineException {
      lastError = 'No internet, so saving stopped. What was already downloaded is kept.';
      step = 'Stopped';
    } catch (e) {
      lastError = '$e';
      step = 'Stopped';
    } finally {
      running = false;
      progress = 1;
      notifyListeners();
    }
  }

  /// One list or report, asked for exactly like its screen does.
  static Future<void> _module(ErpModule m, bool details) async {
    final api = ApiService.instance;
    if (m.kind == ModuleKind.report || m.kind == ModuleKind.filtered) {
      final project = api.projectCode;
      final params = ReportPeriod.opening(m).params(m, projectCode: project);
      final alias = ReportPeriod.alias(m, project);
      if (m.pageSize == null) {
        await api.get(m.endpoint!, params: params, projectScoped: m.projectScoped, alias: alias);
        return;
      }
      for (var page = 1; page <= 20; page++) {
        final p = await api.getPage(m.endpoint!, params: params, projectScoped: m.projectScoped, page: page, limit: m.pageSize!, alias: alias);
        if (!p.hasNext) break;
      }
      return;
    }
    final data = await api.get(m.endpoint!, params: m.params, projectScoped: m.projectScoped);
    if (!details || m.detail == null) return;
    // only the newest are looked at: no copy of a list of thousands
    final rows = RecordUtils.extractList(data is List ? data.take(detailsPerModule).toList() : data);
    await _pool([
      for (final r in rows.take(detailsPerModule))
        if (r[m.idKey] != null) () => api.get('${m.detail}/${r[m.idKey]}', projectScoped: false),
    ]);
  }

  /// What the hand-built screens ask for when they open.
  static List<Future<dynamic> Function()> _screens(ErpModule m) {
    final api = ApiService.instance, mis = MisApi.instance;
    final code = api.projectCode ?? '';
    final now = DateTime.now();
    final month = DateFormat('yyyy-MM').format(now), today = DateFormat('yyyy-MM-dd').format(now);
    Future<dynamic> Function() own(String path, [Map<String, String>? params]) => () => api.get(path, params: params, projectScoped: false);
    Future<dynamic> Function() site(String path, [Map<String, String>? params]) => () => api.get(path, params: params);
    const size = PagedRows.pageSize;
    return switch (m.key) {
      'to_do_list' when AccessControl.tasksOnMobile => [
          () => mis.myTasksPage(status: 'To Do,In Progress,On Hold', scope: 'my_all', page: 1, limit: size),
          () => mis.taskStats(),
        ],
      'task_tracker' when AccessControl.tasksOnMobile => [
          () => mis.followupsPage('mine', page: 1, limit: size),
          () => mis.followupsPage('supervised', boardStatus: 'Review', page: 1, limit: size),
          () => mis.followupsPage('involved', page: 1, limit: size),
        ],
      'mis_boards' when AccessControl.tasksOnMobile => [
          () async {
            final sprints = await mis.openSprints('all'); // the board covers every project
            if (sprints.isNotEmpty) await mis.sprintTree('all', (sprints.first['id'] as num).toInt());
          },
        ],
      'issue_tracker' => [own('/issue-tracker/items', {'status': 'open'})],
      'daily_progress_report' => [
          () => api.getPage('/project-mgmt/dpr/list', page: 1, limit: size),
          site('/project-mgmt/dpr/day', {'date': today}),
        ],
      'micro_planning' => [site('/project-mgmt/planning/micro/by-month', {'month': month})],
      'job_achievement' => [
          site('/project-mgmt/planning/achievement/day-sheet', {'date': today}),
          site('/project-mgmt/planning/achievement/summary', {'month': month}),
        ],
      'my_approvals' => [own('/workflow/my-dashboard')],
      'stock_report' => [
          own('/resource/stock/list', {'project_code': code, 'item_category': 'MAT_001', 'page': '1', 'limit': '1000'}),
          site('/asset-management/register'),
          site('/resource/stock/closing-stock/list', {'project_code': code}),
        ],
      'am_dashboard' => [site('/asset-management/dashboard')],
      'am_asset_reports_org' => [own('/asset-management/org-dashboard')],
      'accounting_health' => [own('/finance/accounting/posting-audit')],
      'roles_and_user_assignment' => [own('/setting/project-list')],
      'traceability_workbench' => [own('/traceability/workbench/search', {'q': ''})],
      'hr_dashboard' => [own('/hr/dashboard', {'view': 'self'})],
      'hr_attendance' => [
          own('/hr/attendance/me', {'month': month}),
          if (m.hasPermission) own('/hr/attendance/day', {'date': today}),
          if (m.hasPermission) own('/hr/attendance/register', {'month': month}),
        ],
      'leave' => [
          own('/hr/leave/me'),
          if (m.hasPermission) own('/hr/leave/requests', {'scope': 'all'}),
          if (m.hasPermission) own('/hr/leave/balances', {'year': '${now.year}'}),
        ],
      'org_structure' => [own('/hr/org-structure')],
      _ => const [],
    };
  }

  /// Saved copies were removed (logout, Clear): download again next time.
  Future<void> forget() async {
    final prefs = await SharedPreferences.getInstance();
    for (final k in prefs.getKeys().where((k) => k.startsWith(lastSyncKey)).toList()) {
      await prefs.remove(k);
    }
    lastSync = null;
    lastError = null;
    notifyListeners();
  }

  static Future<T?> _safe<T>(Future<T> Function() f) async {
    try {
      return await f();
    } catch (_) {
      return null;
    }
  }

  /// Run calls 4 at a time.
  static Future<void> _pool(List<Future<dynamic> Function()> jobs, {int width = 3}) async {
    var i = 0;
    Future<void> worker() async {
      while (i < jobs.length) {
        await Calm.wait();
        if (i >= jobs.length) return;
        final job = jobs[i++];
        await Calm.wait(); // never while the user is scrolling
        try {
          await job();
        } on ApiException catch (e) {
          if (e.unreachable || e.code == 401) rethrow; // others: no access to this one
        }
      }
    }

    await Future.wait([for (var w = 0; w < width; w++) worker()]);
  }
}

/// Saving ended early for a reason worth telling.
class _Stopped implements Exception {
  final String message;
  const _Stopped(this.message);
}
