import 'package:erp_mobile/config/access_control.dart';
import 'package:erp_mobile/config/module_registry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() {
    AccessControl.role = '';
    AccessControl.serverPermissions = {};
  });

  test('rbac on, edit off: nothing is editable', () {
    expect(AccessControl.useRbac, isTrue);
    expect(AccessControl.allowEdit, isFalse);
    AccessControl.role = Roles.user;
    AccessControl.serverPermissions = {'indent.EDIT': true, 'grn.VIEW': true};
    final all = {for (final s in allSections) for (final m in s.modules) m.key: m};
    expect(all.values.any((m) => m.canEdit), isFalse);
    expect(all['indent']!.canView, isTrue);
    expect(all['payroll']!.canView, isFalse);
    expect(all['user_id_password']!.canView, isFalse);
  });

  test('user without project sees Master and their own work (HR self-service, requests)', () {
    AccessControl.role = Roles.user;
    final sections = visibleSections.map((s) => s.key).toList();
    expect(sections, ['master', 'hr', 'support']);
    final hr = visibleSections.firstWhere((s) => s.key == 'hr').visibleModules.map((m) => m.key).toSet();
    // same as the web's selfService pages: everyone opens their own
    expect(hr, {'hr_dashboard', 'hr_attendance', 'leave', 'fy_kra', 'circular', 'notice'});
    final mis = visibleSections.last.visibleModules.map((m) => m.key).toSet();
    expect(mis, {'reback_requests', 'delete_requests'}); // tasks have their own app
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
    expect(all['to_do_list'], isNull); // in the task app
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

  test('entry on mobile is only DPR (+ MIS tasks); every other module is view only', () {
    expect(AccessControl.editableOnMobile, {'daily_progress_report'});
    expect(AccessControl.misActionsOnMobile, isTrue);
    AccessControl.role = Roles.user;
    final all = {for (final s in allSections) for (final m in s.modules) m.key: m};
    AccessControl.serverPermissions = {for (final k in all.keys) '$k.EDIT': true};
    final editable = {for (final m in all.values) if (m.canEdit) m.key};
    expect(editable, {'daily_progress_report'});
  });

  test('admin 2 opens the organisation structure and nothing else', () {
    AccessControl.role = Roles.admin2;
    AccessControl.serverPermissions = {};
    expect([for (final s in visibleSections) for (final m in s.visibleModules) m.key], ['org_structure']);
  });

  test('tabs that show other people need the real permission', () {
    AccessControl.role = Roles.user;
    AccessControl.serverPermissions = {};
    final kra = moduleByKey('fy_kra')!;
    expect(kra.canView, isTrue);
    expect(kra.visibleViews.map((v) => v.key), ['fy_kra_mine', 'fy_kra_team']);
    AccessControl.serverPermissions = {'fy_kra.VIEW': true};
    expect(kra.visibleViews.map((v) => v.key), ['fy_kra_mine', 'fy_kra_team', 'fy_kra_all']);
  });
}
