import 'package:erp_mobile/config/access_control.dart';
import 'package:erp_mobile/config/module_registry.dart';
import 'package:erp_mobile/screens/common/list_screen.dart';
import 'package:erp_mobile/screens/common/module_router.dart';
import 'package:erp_mobile/screens/common/period_filter.dart';
import 'package:erp_mobile/services/record_utils.dart';
import 'package:erp_mobile/services/report_params.dart';
import 'package:erp_mobile/widgets/highlight.dart';
import 'package:erp_mobile/widgets/pp_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const m = ErpModule(key: 'x', title: 'Orders', endpoint: '/x', titleKey: 'orderNo', subtitleKey: 'vendorName', amountKey: 'grandTotal', dateKey: 'orderDate', statusKey: 'status');

void main() {
  test('every searched word is marked, wherever and however often it stands', () {
    expect(markMatches('TMT Steel tmt', ['tmt']), [('TMT', true), (' Steel ', false), ('tmt', true)]);
    expect(markMatches('Steel', ['ste', 'eel']), [('Steel', true)]); // overlapping words
    expect(markMatches('Cement', ['tmt']), [('Cement', false)]);
    expect(markMatches('', ['a']), [('', false)]);
    expect(SearchScope.split('  TMT   Steel '), ['tmt', 'steel']);
  });

  test('a match the row does not show is explained; ids are not searched', () {
    final r = RowInfo({'id': 918273, 'orderNo': 'PO-7', 'vendorName': 'Asha Traders', 'gstin': '19AAGCD1234', 'grandTotal': 500}, m);
    expect(r.hiddenMatch(['asha']), isNull);
    expect(r.hiddenMatch(['19aagc']), contains('19AAGCD1234'));
    expect(r.haystack.contains('918273'), isFalse);
  });

  test('searching 5,000 records stays quick', () {
    final one = {for (var i = 0; i < 40; i++) 'field$i': 'value $i of the record', 'orderNo': 'PO', 'project': {'projectName': 'Bridge'}};
    final rows = [for (var i = 0; i < 5000; i++) RowInfo({...one, 'orderNo': 'PO-$i'}, m)];
    final w = Stopwatch()..start();
    rows.where((r) => r.haystack.contains('po-49')).length;
    // ignore: avoid_print
    print('first search over 5000 records: ${w.elapsedMilliseconds} ms');
    w.reset();
    rows.where((r) => r.haystack.contains('po-49')).length;
    expect(w.elapsedMilliseconds, lessThan(60)); // typing on is only a text scan
  });

  test('date choices cover the days they say, with the Indian financial year', () {
    final p = {for (final x in Period.presets(DateTime(2027, 2, 10, 15))) x.label: x};
    expect(p['this month']!.has(DateTime(2027, 2, 28, 23)), isTrue);
    expect(p['last month']!.has(DateTime(2027, 1, 31)), isTrue);
    expect(p['last month']!.has(DateTime(2027, 2, 1)), isFalse);
    expect(p['this financial year']!.has(DateTime(2026, 4, 1)), isTrue);
    expect(p['last financial year']!.has(DateTime(2026, 3, 31)), isTrue);
    expect(p['last 7 days']!.has(DateTime(2027, 2, 4)), isTrue);
    expect(p['last 7 days']!.has(DateTime(2027, 2, 3)), isFalse);
    expect(p['today']!.has(null), isFalse);
  });

  testWidgets('a row marks the match and says where it was found', (t) async {
    final r = RowInfo({'id': 1, 'orderNo': 'PO-7', 'vendorName': 'Asha Traders', 'gstin': '19AAGCD1234'}, m);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(body: SearchScope(words: const ['19aag'], child: RecordRow(info: r, foundIn: r.hiddenMatch(const ['19aag'])))),
    ));
    final marked = <String>[];
    for (final w in t.widgetList<RichText>(find.byType(RichText))) {
      w.text.visitChildren((s) {
        if (s is TextSpan && s.text != null && s.style?.backgroundColor != null) marked.add(s.text!);
        return true;
      });
    }
    expect(marked, ['19AAG']);
  });

  test('a report is saved under the same question the screen asks', () {
    const book = ErpModule(key: 'b', title: 'Book', kind: ModuleKind.filtered, filter: ReportFilter.range, projectParam: 'project_code', params: {'dr_cr': 'Dr'});
    final p = ReportPeriod.opening(book, DateTime(2027, 2, 3, 18));
    expect(p.params(book, projectCode: 'P1'), {'dr_cr': 'Dr', 'from_date': '2026-04-01', 'to_date': '2027-02-03', 'project_code': 'P1'});
    expect(ReportPeriod.opening(book, DateTime(2027, 4, 1)).params(book)['from_date'], '2027-04-01');
  });

  testWidgets('modules that are not built yet show as Coming soon and open a note', (t) async {
    AccessControl.role = 'user';
    AccessControl.serverPermissions = {'extra_work.VIEW': true};
    final soon = [for (final s in allSections) ...s.modules.where((m) => !m.available)];
    expect(soon.map((m) => m.key), ['extra_work', 'am_rental_utilization', 'vendor_liability', 'it_office_asset', 'travel_expense']);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: ModuleGrid(modules: [soon.first]))));
    expect(find.text('Coming soon'), findsOneWidget);
    expect(moduleScreen(soon.first), isNull);
    if (!soon.first.canView) return;
    await t.tap(find.text('Extra Work'));
    await t.pumpAndSettle();
    expect(find.textContaining('still being built'), findsOneWidget);
  });
}
