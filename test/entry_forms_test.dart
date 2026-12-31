// The entry forms: sums, what is asked for before saving, and who sees which
// buttons. (In flutter_test every HTTP request answers 400.)
import 'dart:io';
import 'package:erp_mobile/config/access_control.dart';
import 'package:erp_mobile/config/api.dart';
import 'package:erp_mobile/config/module_registry.dart';
import 'package:erp_mobile/screens/entry/dlr_form.dart';
import 'package:erp_mobile/screens/entry/indent_form.dart';
import 'package:erp_mobile/screens/dpr/dpr_edit_screen.dart';
import 'package:erp_mobile/services/record_changes.dart';
import 'package:erp_mobile/widgets/entry_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    AccessControl.role = '';
    AccessControl.serverPermissions = {};
  });

  test('the version in Profile is the one that is built', () {
    final v = RegExp(r'^version: ([\d.]+)', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1);
    expect(ApiConfig.appVersion, v);
  });

  test('hours are worked out like the web and the server do', () {
    const t = WorkTime();
    expect((t.worked, t.total, t.problem), (7.0, 7.0, null));
    expect(t.copy(finish: '18:30', lunch: 0.5, bonus: 1.25).total, 10.25);
    expect(t.copy(finish: '08:00').problem, isNotNull);
    expect(t.copy(finish: '08:00').worked, 0);
    expect(t.copy(finish: '09:20', lunch: 0).worked, 0.33);
    expect(t.copy(lunch: 8).problem, isNotNull);
  });

  test('MES never goes above the total, SUPL is the rest', () {
    const l = DlrLine(manId: 4, name: 'Ram', time: WorkTime(), mes: 9);
    expect((l.mesHours, l.supl), (7.0, 0.0));
    expect(l.copy(mes: 5).supl, 2);
    final j = l.copy(mes: 5).toJson();
    expect((j['manId'], j['workingHour'], j['totalWorkingHr'], j['mes'], j['supl']), (4, 7.0, 7.0, 5.0, 2.0));
  });

  test('a saved DLR line comes back as it was', () {
    final l = DlrLine.fromRecord({'id': 9, 'manId': 4, 'manCode': 'M-4', 'fullName': 'Ram', 'category': 'Mason', 'startTime': '08:00', 'finishTime': '17:00', 'lunchHour': 1.0, 'bonusHour': 2.0, 'mes': 6.0});
    expect(l.time.total, 10);
    expect(l.toJson()['id'], 9);
    expect(l.supl, 4);
  });

  test('indent quantities are never rounded', () {
    final l = IndentLine.fromRecord({'itemCode': 'I1', 'itemName': 'Steel', 'qty': 12.3456, 'location': 'Tower A', 'isAsset': false});
    expect(l.toJson(), {'itemCode': 'I1', 'isAsset': false, 'qty': 12.3456, 'location': 'Tower A', 'note': ''});
    expect((plainNumber(50.0), plainNumber(12.3456)), ('50', '12.3456'));
  });

  test('drafts and records sent back are open, whatever the module calls them', () {
    for (final s in ['Draft', 'Reback', 'Rebacked']) { expect(isOpenRecord({'workflowStatus': s}), isTrue, reason: s); }
    expect(isOpenRecord({'indentStatus': 'Draft'}), isTrue);
    expect(isOpenRecord({'workflowStatus': 'Draft', 'locked': true}), isFalse);
    for (final s in ['Pending_L1', 'Approved', 'Rejected', '']) { expect(isOpenRecord({'workflowStatus': s}), isFalse, reason: s); }
  });

  testWidgets('an empty indent is not sent: what is missing is marked', (t) async {
    t.view.physicalSize = const Size(1080, 5000);
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: IndentForm()));
    await t.pumpAndSettle();
    await t.tap(find.text('Save draft'));
    await t.pumpAndSettle();
    for (final m in ['Choose a category', 'Choose a priority', 'Choose by when it is needed', 'Write the sale order number', 'Attach the indent slip', 'Add at least one item']) {
      expect(find.text(m), findsOneWidget, reason: m);
    }
    await t.tap(find.text('Add item')); // category first: the items depend on it
    await t.pumpAndSettle();
    expect(find.text('Choose the category first'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('leaving a form asks only when something was entered', (t) async {
    await t.pumpWidget(MaterialApp(home: Builder(builder: (c) => TextButton(onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => const DlrForm())), child: const Text('open')))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);

    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'Somebody');
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();
    expect(find.text('Leave without saving?'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(find.text('New DLR'), findsOneWidget);
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();
    await t.tap(find.text('Leave'));
    await t.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('workers: choose all, one time for all', (t) async {
    List<DlrLine>? got;
    final w = [for (var i = 0; i < 3; i++) DlrLine(manId: i, code: 'M-$i', name: 'Worker $i', time: const WorkTime())];
    await t.pumpWidget(MaterialApp(home: Builder(builder: (c) => TextButton(onPressed: () async => got = await Navigator.push(c, MaterialPageRoute(builder: (_) => WorkersPage(supplierId: 1, workers: w, none: ''))), child: const Text('open')))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.text('Choose workers'), findsOneWidget);
    await t.tap(find.text('Choose all'));
    await t.enterText(find.byType(TextField).last, '2'); // bonus hours
    await t.pumpAndSettle();
    await t.tap(find.text('Add 3 workers'));
    await t.pumpAndSettle();
    expect([for (final l in got!) l.time.total], [9, 9, 9]);
  });

  testWidgets('the forms fit a small phone with large text', (t) async {
    t.view.physicalSize = const Size(640, 1136);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    for (final page in [const IndentForm(), const DlrForm(), const DprEditScreen(report: {'id': 1, 'summary': 'x', 'content': {'work_done': [{'area': 'A', 'description': 'B'}], 'issues': ['late']}})]) {
      await t.pumpWidget(MaterialApp(key: UniqueKey(), builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.5)), child: w!), home: page));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: '$page');
    }
  });

  test('the entry modules keep their web addresses', () {
    expect(moduleByKey('indent')!.detail, '/resource/indent');
    expect(moduleByKey('dlr')!.detail, '/resource/dlr/details');
  });
}
