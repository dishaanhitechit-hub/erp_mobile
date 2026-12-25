import 'package:erp_mobile/config/module_registry.dart';
import 'package:erp_mobile/screens/common/report_view.dart';
import 'package:erp_mobile/screens/project/project_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final projects = [
    {'projectCode': 'DHT-101', 'projectName': 'Metro Corridor', 'clientName': 'KMRC'},
    {'projectCode': 'DHT-102', 'projectName': 'River Bridge', 'clientName': 'PWD'},
    {'projectCode': 'DHT-103', 'projectName': 'Housing Block', 'clientName': 'HIDCO'},
  ];
  ProjectPick? got;
  Future<void> open(WidgetTester t, {String? selected}) async {
    got = null;
    await t.pumpWidget(MaterialApp(home: Builder(builder: (c) => TextButton(
        onPressed: () async => got = await pickProjectFilter(c, selected: selected, load: () async => projects), child: const Text('open')))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
  }

  testWidgets('a project filter offers every permitted project and all of them together', (t) async {
    await open(t, selected: 'DHT-101');
    for (final p in projects) { expect(find.textContaining(p['projectName']!, findRichText: true), findsWidgets); }
    await t.tap(find.text('All projects'));
    await t.pumpAndSettle();
    expect(got, isNotNull);
    expect(got!.project, isNull);

    await open(t, selected: 'DHT-101');
    await t.tap(find.textContaining('River Bridge', findRichText: true).first);
    await t.pumpAndSettle();
    expect(got!.project!['projectCode'], 'DHT-102');
    expect(projectPickLabel(got!.project), 'DHT-102, River Bridge');
  });

  testWidgets('closing the sheet changes nothing', (t) async {
    await open(t);
    await t.tapAt(const Offset(10, 10));
    await t.pumpAndSettle();
    expect(got, isNull);
  });

  test('every finance report the web filters by project does so here', () {
    for (final k in ['profit_loss', 'balance_sheet', 'ledger_view', 'cash_flow', 'accounting_trial_balance', 'accounting_profit_loss', 'accounting_balance_sheet']) {
      expect(moduleByKey(k)?.projectParam, isNotNull, reason: k);
    }
  });

  test('an all-projects ledger lists each project with its lines inside', () {
    final d = ReportData({'mode': 'all', 'summary': {'totalDebit': 5}, 'projects': [
      {'projectCode': 'DHT-101', 'projectName': 'Metro', 'summary': {'totalDebit': 5, 'totalCredit': 2, 'closingBalance': 3}, 'entries': [{'voucherNo': 'JV-1', 'debit': 5, 'credit': 0}]},
    ]});
    final row = d.sections.single.$2.single;
    expect(row.title, 'Metro');
    expect(row.right, contains('3'));
    expect(row.children.single.title, 'JV-1');
  });
}
