import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../config/access_control.dart';
import '../../config/module_registry.dart';
import '../../services/api_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/icon_styles.dart';
import '../../widgets/glass_card.dart';
import '../../widgets/open_route.dart';
import '../../widgets/pp_widgets.dart';
import '../project/project_picker.dart';
import '../dpr/dpr_screens.dart';
import '../issues/issues_screen.dart';
import '../mis/followups_screen.dart';
import '../mis/my_tasks_screen.dart';
import '../mis/performance_screen.dart';
import '../mis/sprint_board_screen.dart';
import '../native/hr_screens.dart';
import '../native/ops_screens.dart';
import '../native/trace_screens.dart';
import '../planning/planning_screens.dart';
import 'filtered_report_screen.dart';
import 'list_screen.dart';
import 'tabs_screen.dart';

/// Hand-built screens for [ModuleKind.native] modules, by module key.
Widget? nativeScreen(String key, [ErpModule? m]) => switch (key) {
      'to_do_list' when AccessControl.tasksOnMobile => const MyTasksScreen(),
      'task_tracker' when AccessControl.tasksOnMobile => const FollowupsScreen(),
      'mis_boards' when AccessControl.tasksOnMobile => const SprintBoardScreen(),
      'my_performance' when AccessControl.tasksOnMobile => const MyPerformanceScreen(),
      'issue_tracker' => const IssuesScreen(),
      'job_achievement' => JobAchievementScreen(canEdit: m?.canEdit ?? false),
      'micro_planning' => const MicroPlanScreen(),
      'my_approvals' => const ApprovalsScreen(),
      'stock_report' => const InventoryScreen(),
      'am_dashboard' => const AssetDashboardScreen(),
      'am_asset_reports_org' => const AssetDashboardScreen(company: true),
      'accounting_dashboard' => const AccountingDashboardScreen(),
      'accounting_health' => const AccountingHealthScreen(),
      'roles_and_user_assignment' => const RolesScreen(),
      'traceability_workbench' => const TraceabilityScreen(),
      'hr_dashboard' => const HrDashboardScreen(),
      'hr_attendance' => AttendanceScreen(module: m ?? moduleByKey(key)!),
      'leave' => LeaveScreen(module: m ?? moduleByKey(key)!),
      'org_structure' => const OrgStructureScreen(),
      _ => null,
    };

/// The screen for a module, whatever its kind. null → nothing to open.
Widget? moduleScreen(ErpModule m) => !m.available ? null : switch (m.kind) {
      ModuleKind.native => nativeScreen(m.key, m),
      ModuleKind.dpr => DprScreen(module: m),
      ModuleKind.tabs => TabsScreen(module: m),
      ModuleKind.list => ListScreen(module: m),
      ModuleKind.report || ModuleKind.filtered => FilteredReportScreen(module: m),
    };

/// Single entry point for opening any module — checks access and project
/// selection before navigating.
Future<void> openModule(BuildContext context, ErpModule m) async {
  if (m.canView && !m.available) return showComingSoon(context, m);
  final screen = m.canView ? moduleScreen(m) : null;
  if (screen == null) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('You don\'t have access to ${m.title}')));
    return;
  }
  if (m.projectScoped && ApiService.instance.projectCode == null) {
    final picked = await showProjectPicker(context);
    if (!picked || !context.mounted) return;
  }
  if (!context.mounted) return;
  final from = OpenFromRoute.rectOf(context);
  RecentModules.instance.add(m.key);
  Navigator.push(context, OpenFromRoute(settings: RouteSettings(name: m.key), from: from, builder: (_) => screen));
}

/// A module that is in the menu but not built yet.
Future<void> showComingSoon(BuildContext context, ErpModule m) => showModalBottomSheet(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SheetHandle(),
            const SizedBox(height: 8),
            Row(children: [
              Icon(styled(m.icon), color: AppColors.accent, size: 26),
              const SizedBox(width: 12),
              Expanded(child: Text(m.title, style: AppText.heading)),
              const StatusBadge('Coming soon', size: 13),
            ]),
            const SizedBox(height: 10),
            Text('This module is still being built. It will open from here once it is ready.', style: AppText.sub.copyWith(fontSize: 14)),
            const SizedBox(height: 18),
            FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK')),
          ]),
        ),
      ),
    );

/// The modules this user opens most recently, for the top of Home.
class RecentModules extends ValueNotifier<List<String>> {
  RecentModules._() : super(const []);
  static final instance = RecentModules._();
  static const _key = 'recent_modules';

  Future<void> load() async {
    try {
      value = (await SharedPreferences.getInstance()).getStringList(_key) ?? const [];
    } catch (_) {}
  }

  Future<void> add(String key) async {
    value = [key, ...value.where((k) => k != key)].take(8).toList();
    try {
      await (await SharedPreferences.getInstance()).setStringList(_key, value);
    } catch (_) {}
  }

  Future<void> clear() async {
    value = const [];
    try {
      await (await SharedPreferences.getInstance()).remove(_key);
    } catch (_) {}
  }
}
