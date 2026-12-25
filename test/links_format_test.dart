import 'package:erp_mobile/config/access_control.dart';
import 'package:erp_mobile/config/module_registry.dart';
import 'package:erp_mobile/config/web_paths.dart';
import 'package:erp_mobile/screens/common/notification_links.dart';
import 'package:erp_mobile/screens/home/home_screen.dart' show firstName;
import 'package:erp_mobile/screens/profile/live_modules_screen.dart';
import 'package:erp_mobile/services/comm_api.dart';
import 'package:erp_mobile/services/record_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    AccessControl.role = 'user';
    AccessControl.serverPermissions = {'am_asset_register.VIEW': true, 'indent.VIEW': true, 'daily_progress_report.VIEW': true};
  });
  tearDown(() {
    AccessControl.role = '';
    AccessControl.serverPermissions = {};
    ApprovalAccess.set(false);
  });

  test('every web address the ERP puts in a notification finds its module', () {
    expect(moduleForLink('/hr-management/admin/leave?tab=approvals')!.key, 'leave');
    expect(moduleForLink('/hr-management/admin/attendance?tab=compoff')!.key, 'hr_attendance');
    expect(moduleForLink('/hr-management/reports/fy-kra')!.key, 'fy_kra');
    expect(moduleForLink('/hr-management/employee/recruitment')!.key, 'recruitment');
    expect(moduleForLink('/hr-management/circular')!.key, 'circular');
    expect(moduleForLink('/hr-management/notice')!.key, 'notice');
    expect(moduleForLink('/asset-management/dashboard')!.key, 'am_dashboard');
    expect(moduleForLink('/asset-management/loans')!.key, 'am_asset_loans');
    expect(moduleForLink('/nowhere'), isNull);
    expect(moduleForLink(null), isNull);
  });

  test('a notification opens its record, module or tab, and nothing the user may not see', () {
    NotifTarget of(String t, Map d) => NotifTarget.of(t, d);
    expect(of('mis_task', {'taskId': 7, 'link': '/task-management/todo?task=x'}), isA<NoTarget>()); // the task app's
    expect(of('chat', {'conversationId': 3, 'title': 'Site'}), isA<PageTarget>());
    expect((of('asset_alert', {'link': '/asset-management/dashboard'}) as ModuleTarget).module.key, 'am_dashboard');
    expect((of('dpr', {'id': 2}) as ModuleTarget).module.key, 'daily_progress_report');
    expect(of('ping', {'contextModule': 'INDENT', 'contextRecordId': 5, 'contextRecordRef': 'IND-5'}), isA<PageTarget>());
    expect(of('ping', {'contextModule': 'ORDER', 'contextRecordId': 5}), isA<TabTarget>()); // no right to orders
    expect((of('announcement', const {}) as TabTarget).tab, CommTab.notices);
    AccessControl.serverPermissions = {};
    expect(of('asset_alert', {'link': '/asset-management/dashboard'}), isA<NoTarget>());
    expect(of('something_new', const {}), isA<NoTarget>());
  });

  test('Approvals show only to an approver, here or in another project', () {
    final m = moduleByKey('my_approvals')!;
    expect(m.canView, isFalse);
    AccessControl.serverPermissions = {'indent.APPROVER': true};
    expect(m.canView, isTrue);
    AccessControl.serverPermissions = {'indent.APPROVER': false, 'indent.VIEW': true};
    expect(m.canView, isFalse);
    ApprovalAccess.set(true);
    expect(m.canView, isTrue);
    // own requests stay reachable for everyone
    ApprovalAccess.set(false);
    expect(moduleByKey('reback_requests')!.canView, isTrue);
  });

  test('system words are written for people, names and codes are left alone', () {
    expect(RecordUtils.format('workflowStatus', 'Pending_L2'), 'Pending L2');
    expect(RecordUtils.format('workflowStatus', 'In_Progress'), 'In Progress');
    expect(RecordUtils.format('category', 'WORK_ORDER'), 'Work order');
    expect(RecordUtils.format('itemCategory', 'plant_machinery'), 'Plant machinery');
    expect(RecordUtils.format('itemCode', 'MAT_001'), 'MAT_001');
    expect(RecordUtils.format('userName', 'ravi_kumar'), 'ravi_kumar');
    expect(RecordUtils.format('vendorName', 'KMDA'), 'KMDA');
    expect(RecordUtils.tidy('SALE_BILL'), 'Sale bill');
    expect(RecordUtils.tidy('DHT-101'), 'DHT-101');
  });

  test('people are greeted by the name they go by', () {
    expect(firstName('Rahul Sharma'), 'Rahul');
    expect(firstName('Md. Asif Khan'), 'Asif');
    expect(firstName('S K Roy'), 'S K Roy');
    expect(firstName('ravi_kumar'), 'Ravi');
    expect(firstName(''), '');
  });

  test('live and coming-soon counts add up to the whole menu', () {
    expect(LiveModules.live + LiveModules.soon.length, LiveModules.all.length);
    expect(LiveModules.soon.length, 5);
    expect(LiveModules.mine, lessThanOrEqualTo(LiveModules.live));
  });

  test('moments are shown in local time, plain dates never shift', () {
    final local = DateTime.utc(2026, 11, 25, 8, 30).toLocal();
    expect(RecordUtils.parseStamp('2026-11-25 08:30:00'), local);
    expect(RecordUtils.parseStamp('2026-11-25T08:30:00Z'), local);
    expect(RecordUtils.parseDate('Wed, 25 Nov 2026 08:30:00 GMT'), local);
    expect(RecordUtils.format('submittedAt', '2026-11-25T08:30:00'), RecordUtils.format('finalApprovedAt', '2026-11-25T08:30:00Z'));
    expect(RecordUtils.parseStamp('2026-11-25'), DateTime(2026, 11, 25));
    expect(RecordUtils.format('orderDate', 'Wed, 25 Nov 2026 00:00:00 GMT'), '25 Nov 2026');
    expect(RecordUtils.format('dueAt', '2026-11-25T18:00:00'), '25 Nov 2026, 06:00 PM'); // typed by a person
    expect(CommApi.clock('2026-11-25 00:05:00'), '12:05 AM');
    expect(CommApi.clock('2026-11-25 14:05:00'), '2:05 PM');
  });
}
