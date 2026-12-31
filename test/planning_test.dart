// Planning on mobile: registry wiring, access (only Job Achievement is
// editable), helpers, and both native screens survive a failed API call
// (in flutter_test every HTTP request answers 400).
import 'package:erp_mobile/config/access_control.dart';
import 'package:erp_mobile/config/module_registry.dart';
import 'package:erp_mobile/screens/common/module_router.dart';
import 'package:erp_mobile/screens/planning/planning_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    AccessControl.role = '';
    AccessControl.serverPermissions = {};
  });

  const keys = ['l1_schedule', 'monthly_planning', 'micro_planning', 'promise_schedule', 'job_achievement'];

  test('every planning module is available and opens a screen', () {
    final all = {for (final s in allSections) for (final m in s.modules) m.key: m};
    for (final k in keys) {
      final m = all[k]!;
      expect(m.available, isTrue, reason: k);
      if (m.kind == ModuleKind.native) expect(nativeScreen(k, m), isNotNull, reason: k);
    }
    expect(all['l1_schedule']!.endpoint, '/project-mgmt/planning/l1/list');
    expect(all['promise_schedule']!.detail, '/project-mgmt/planning/promise');
  });

  test('of planning only Job Achievement is entered on mobile', () {
    AccessControl.role = Roles.user;
    AccessControl.serverPermissions = {for (final k in keys) '$k.EDIT': true};
    final all = {for (final s in allSections) for (final m in s.modules) m.key: m};
    for (final k in keys) {
      expect(all[k]!.canEdit, k == 'job_achievement', reason: k);
      expect(all[k]!.canView, isTrue, reason: k);
    }
  });

  test('qty helpers', () {
    expect(fmtQty(1234.5), '1,234.5');
    expect(fmtQty(8.0), '8');
    expect(fmtQty(null), '—');
    expect(parseQty(''), isNull);
    expect(parseQty('12.5'), 12.5);
    expect(parseQty('0'), -1);
    expect(parseQty('abc'), -1);
  });

  testWidgets('Job Achievement shows both tabs even when the API fails', (t) async {
    await t.pumpWidget(const MaterialApp(home: JobAchievementScreen(canEdit: true)));
    await t.pumpAndSettle();
    expect(find.text('Daily entry'), findsOneWidget);
    expect(find.text('Report'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    await t.tap(find.text('Report'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('Micro Planning shows an error, not a crash', (t) async {
    await t.pumpWidget(const MaterialApp(home: MicroPlanScreen()));
    await t.pumpAndSettle();
    expect(find.text('Micro Planning'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
