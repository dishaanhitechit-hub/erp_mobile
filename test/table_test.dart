import 'package:erp_mobile/screens/common/detail_screen.dart';
import 'package:erp_mobile/screens/common/table_model.dart';
import 'package:erp_mobile/screens/common/table_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

final rows = [
  {'itemName': 'OPC Cement 53 Grade', 'itemCode': 'I-01', 'hsnSac': '2523', 'qty': 400, 'unit': 'Bag', 'rate': 380.5, 'gstPercent': 28, 'amount': 152200.0, 'remarks': 'Pier P4'},
  {'itemName': 'TMT Bar 12 mm Fe500D', 'itemCode': 'I-02', 'hsnSac': '7214', 'qty': 12.5, 'unit': 'MT', 'rate': 58200, 'gstPercent': 18, 'amount': 727500.0, 'remarks': null},
  {'itemName': 'Binding wire', 'itemCode': 'I-03', 'hsnSac': '7217', 'qty': 150, 'unit': 'Kg', 'rate': 72, 'gstPercent': 18, 'amount': 10800.0, 'remarks': null},
];

void main() {
  test('the table says shared values once, joins units and lines up digits', () {
    final m = TableModel([for (final r in rows) {...r, 'nothing': null, 'usedQty': 0, 'isAsset': false, 'godown': 'Main', 'note': 'Material required at site for pier cap casting work'}], 'itemName');
    expect(m.cols.take(3).map((c) => c.key), ['qty', 'rate', 'amount']);
    expect(m.cols.map((c) => c.key), isNot(contains('unit')));
    expect(m.same, [('Godown', 'Main')]);
    expect([for (final r in rows) (m.cols.first.text(r), m.cols.first.unit(r))], [('400.0', 'Bag'), ('12.5', 'MT'), ('150.0', 'Kg')]);
    expect(m.cols[1].text(rows[1]), '58,200.00'); // one line has paise, so all show them
    expect(m.cols[2].text(rows[1]), '7,27,500');
    expect(m.sums, {'amount': 890500.0}); // never rates, nor bags with tonnes
    expect(m.main!.key, 'amount');
  });

  test('quantities are added up when every line has the same unit', () {
    final m = TableModel([for (final r in rows) {...r, 'unit': 'Kg'}], 'itemName');
    expect(m.sums['qty'], 562.5);
  });

  testWidgets('the table sorts, turns fold by fold and keeps the names still', (t) async {
    t.view.devicePixelRatio = 2;
    t.view.physicalSize = const Size(720, 1400);
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: TableScreen(title: 'Items', rows: rows, nameKey: 'itemName')));
    double y(String s) => t.getTopLeft(find.text(s)).dy;
    final side = t.widget<SingleChildScrollView>(find.byType(SingleChildScrollView)).controller!;
    expect(find.bySemanticsLabel(RegExp('OPC Cement 53 Grade.*Qty 400.0 Bag.*Amount 1,52,200')), findsOneWidget);
    final x = t.getTopLeft(find.text('Binding wire')).dx;
    await t.fling(find.text('Binding wire'), const Offset(-120, 0), 900);
    await t.pumpAndSettle();
    expect(side.offset, side.position.viewportDimension); // exactly one fold further
    expect(t.getTopLeft(find.text('Binding wire')).dx, x);
    await t.fling(find.text('Binding wire'), const Offset(120, 0), 900);
    await t.pumpAndSettle();
    await t.tap(find.text('Qty'));
    await t.pumpAndSettle();
    expect(y('Binding wire') < y('TMT Bar 12 mm Fe500D'), isTrue); // 150 before 12.5
    await t.tap(find.text('Binding wire'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('no heading or figure is cut, however long, on a small phone or turned', (t) async {
    addTearDown(t.view.reset);
    t.view.devicePixelRatio = 2;
    final long = [
      for (var i = 0; i < 40; i++)
        {'itemName': 'Laying M30 mix in pier cap P$i with pump and hose', 'boqQuantityApproved': 123456.789, 'unit': 'Cum', 'negotiatedRate': 98765432.1, 'amount': 9876543210.55, 'locationDescription': 'Km 12+400 left hand side service road $i'},
    ];
    for (final size in const [Size(640, 1200), Size(1600, 720)]) {
      t.view.physicalSize = size;
      await t.pumpWidget(MaterialApp(key: UniqueKey(), home: TableScreen(title: 'BOQ', rows: long, nameKey: 'itemName')));
      expect(t.takeException(), isNull);
      for (final p in t.renderObjectList<RenderParagraph>(find.descendant(of: find.byType(SingleChildScrollView), matching: find.byType(RichText)))) {
        expect(p.didExceedMaxLines, isFalse, reason: p.text.toPlainText());
      }
      final name = t.renderObjectList<RenderParagraph>(find.descendant(of: find.byType(ListView), matching: find.byType(RichText))).first;
      expect(name.didExceedMaxLines, isFalse);
      expect(name.size.height, greaterThan(30)); // the whole name, on several lines
    }
  });

  testWidgets('a part of a ledger is never added up', (t) async {
    await t.pumpWidget(MaterialApp(home: TableScreen(title: 'Ledger', rows: rows, nameKey: 'itemName', complete: false)));
    expect(find.text('Total'), findsNothing);
  });

  testWidgets('lines show their share only when it means something', (t) async {
    Future<void> show(List<Map<String, dynamic>> r) => t.pumpWidget(MaterialApp(home: Scaffold(body: CustomScrollView(slivers: [ItemListSliver(title: 'Items', rows: r)]))));
    await show(rows);
    expect(find.text('82%'), findsOneWidget);
    expect(find.text('₹8,90,500.00'), findsOneWidget);
    // a journal has two sides: adding them up would be wrong
    await show([{'accountName': 'Bank', 'debitAmount': 500.0, 'creditAmount': 0}, {'accountName': 'Sale', 'debitAmount': 0, 'creditAmount': 500.0}]);
    expect(find.textContaining('%'), findsNothing);
  });
}
