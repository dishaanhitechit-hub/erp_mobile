import 'package:erp_mobile/config/access_control.dart';
import 'package:erp_mobile/config/module_registry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    AccessControl.role = '';
    AccessControl.serverPermissions = {};
  });

  test('rbac on, edit off: only the entry modules are editable', () {
    expect(AccessControl.useRbac, isTrue);
    expect(AccessControl.allowEdit, isFalse);
    AccessControl.role = Roles.user;
    AccessControl.serverPermissions = {'payment.EDIT': true, 'indent.EDIT': true, 'grn.VIEW': true};
    final all = {for (final s in allSections) for (final m in s.modules) m.key: m};
    expect([for (final m in all.values) if (m.canEdit) m.key], ['indent']);
    expect(all['payment']!.canView, isTrue);
    expect(all['contra']!.canView, isFalse);
    expect(all['user_id_password']!.canView, isFalse);
  });

  test('user without project sees Master and their own requests', () {
    AccessControl.role = Roles.user;
    final sections = visibleSections.map((s) => s.key).toList();
    expect(sections, ['master', 'support']);
    final mis = visibleSections.last.visibleModules.map((m) => m.key).toSet();
    expect(mis, {'reback_requests', 'delete_requests'});
  });

  test('new web modules are on mobile and open a screen', () {
    AccessControl.role = Roles.user;
    AccessControl.serverPermissions = {
      'bank_statement.VIEW': true, 'fund_head.VIEW': true, 'cash_flow.VIEW': true,
      'accounting_trial_balance.VIEW': true, 'accounting_vendor_ledger.VIEW': true,
    };
    final all = {for (final s in allSections) for (final m in s.modules) m.key: m};
    expect(all['fund_head']!.canView, isTrue);
    expect(all['fund_head']!.kind, ModuleKind.tabs);
    for (final k in ['bank_statement', 'cash_flow', 'accounting_trial_balance', 'accounting_vendor_ledger']) {
      expect(all[k]!.canView, isTrue, reason: k);
      expect(all[k]!.available, isTrue, reason: k);
      expect(all[k]!.kind, ModuleKind.filtered, reason: k);
    }
    expect(all['accounting_vendor_ledger']!.picker!.param, 'vendor_id');
    expect(all['accounting_day_book']!.canView, isFalse);
  });

  test('Issues & Requests follows the server member check', () {
    final issues = allSections.expand((s) => s.modules).firstWhere((m) => m.key == 'issue_tracker');
    IssueAccess.set(show: false, edit: false);
    expect(issues.canView, isFalse);
    IssueAccess.set(show: true, edit: true);
    expect(issues.canView, isTrue);
    IssueAccess.set(show: false, edit: false);
  });

  test('permission keys match case-insensitively', () {
    AccessControl.role = Roles.user;
    AccessControl.serverPermissions = {'indent.view': true};
    expect(AccessControl.realLevel('indent', 'resources'), AccessLevel.view);
  });

  test('general user follows project permissions', () {
    AccessControl.role = Roles.user;
    AccessControl.serverPermissions = {
      'indent.EDIT': true,
      'grn.VIEW': true,
      'payment.APPROVER': true,
    };
    expect(AccessControl.realLevel('indent', 'resources'), AccessLevel.edit);
    expect(AccessControl.realLevel('grn', 'resources'), AccessLevel.view);
    expect(AccessControl.realLevel('payment', 'finance'), AccessLevel.view);
    expect(AccessControl.realLevel('payroll', 'hr'), AccessLevel.hidden);
    expect(AccessControl.realLevel('user_id_password', 'settings'), AccessLevel.hidden);
    expect(AccessControl.realLevel('ledger_code', 'master'), AccessLevel.view);
  });

  test('admin edits master only; super admin edits settings only', () {
    AccessControl.role = Roles.admin;
    expect(AccessControl.realLevel('ledger_code', 'master'), AccessLevel.edit);
    expect(AccessControl.realLevel('indent', 'resources'), AccessLevel.hidden);
    AccessControl.role = Roles.superAdmin;
    expect(AccessControl.realLevel('company_details', 'settings'), AccessLevel.edit);
    expect(AccessControl.realLevel('ledger_code', 'master'), AccessLevel.view);
    expect(AccessControl.realLevel('indent', 'resources'), AccessLevel.hidden);
  });

  test('every module knows its section; shared keys map to web keys', () {
    final all = [for (final s in allSections) ...s.modules];
    expect(all.every((m) => m.section != null), isTrue);
    final so = all.firstWhere((m) => m.key == 'service_order');
    expect(so.permissionKey, 'order');
  });

  test('entry on mobile: Indent, DLR, DPR and Job Achievement; every other module is view only', () {
    const entry = {'indent', 'dlr', 'daily_progress_report', 'job_achievement'};
    expect(AccessControl.editableOnMobile, entry);
    AccessControl.role = Roles.user;
    final all = {for (final s in allSections) for (final m in s.modules) m.key: m};
    AccessControl.serverPermissions = {for (final k in all.keys) '$k.EDIT': true};
    final editable = {for (final m in all.values) if (m.canEdit) m.key};
    expect(editable, entry);
  });

  test('MIS and HRMS are not in this app, not even with the permission', () {
    AccessControl.role = Roles.user;
    const gone = ['to_do_list', 'task_tracker', 'mis_boards', 'connect_todo', 'my_performance', 'mis_task_dashboard', 'schedule_compliance',
      'hr_dashboard', 'org_structure', 'recruitment', 'employee_management', 'hr_attendance', 'leave', 'payroll', 'fy_kra', 'circular', 'notice'];
    AccessControl.serverPermissions = {for (final k in gone) '$k.EDIT': true};
    for (final k in gone) { expect(moduleByKey(k), isNull, reason: k); }
    expect([for (final s in allSections) s.key], isNot(anyOf(contains('hr'), contains('mis'))));
    expect(moduleByKey('hr_gang_tracker'), isNotNull); // labour contacts, under Resources
  });
}
