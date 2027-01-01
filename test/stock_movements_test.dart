import 'package:erp_mobile/screens/common/report_view.dart';
import 'package:erp_mobile/screens/native/ops_screens.dart';
import 'package:erp_mobile/services/api_service.dart';
import 'package:erp_mobile/widgets/highlight.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Finder text(String s) => find.textContaining(s, findRichText: true);

  test('a search finds its words in any order', () {
    expect(SearchScope.hits('53 Grade Cement OPC', 'cement 53'), isTrue);
    expect(SearchScope.hits('53 Grade Cement OPC', '  OPC   grade '), isTrue);
    expect(SearchScope.hits('53 Grade Cement OPC', 'cement 43'), isFalse);
    expect(SearchScope.hits('anything', ''), isTrue);
  });

  testWidgets('a report finds words in any order, also split between a group and its row', (t) async {
    final d = ReportData({'rows': [
      {'label': 'Direct Expenses', 'total': 30.0, 'items': [{'ccName': 'Diesel and other fuels', 'amount': 10.0}, {'ccName': 'Hardware materials', 'amount': 20.0}]},
      {'label': 'Revenue', 'total': 5.0, 'items': [{'ccName': 'Scrap sales', 'amount': 5.0}]},
    ]});
    Future<void> show(String q) => t.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (c) => CustomScrollView(slivers: reportSlivers(c, d, open: {}, toggle: (_) {}, query: q))))));
    for (final (q, yes, no) in [('fuels diesel', 'Diesel', 'Hardware'), ('materials direct', 'Hardware', 'Diesel'), ('sales scrap', 'Scrap', 'Diesel')]) {
      await show(q);
      await t.pump();
      expect(text(yes), findsOneWidget, reason: q);
      expect(text(no), findsNothing, reason: q);
    }
    await show('diesel revenue');
    await t.pump();
    expect(text('Diesel'), findsNothing);
  });

  testWidgets('movements of an item go on for as long as there are any', (t) async {
    final asked = <int>[];
    const all = 2300;
    Future<PageData> server(int page, int limit) async {
      asked.add(page);
      final from = (page - 1) * limit;
      return PageData({
        'summary': {'totalReceivedQty': 5000.0, 'totalIssuedQty': 2700.0, 'stockQty': 2300.0, 'unit': 'Bag'},
        'rows': [for (var i = from; i < from + limit && i < all; i++) {'type': i.isEven ? 'GRN' : 'GIN', 'no': 'DOC-${all - i}', 'date': '2026-06-01', 'qtyIn': 5.0, 'qtyOut': 2.0, 'balQty': 100.0, 'storeLocation': 'L1'}],
      }, total: all, hasNext: from + limit < all);
    }
    await t.pumpWidget(MaterialApp(home: StockMovementsScreen(project: 'P', item: const {'itemName': 'Cement', 'itemCode': 'C1'}, fetch: server)));
    await t.pumpAndSettle();
    expect(text('Movements (2,300)'), findsOneWidget);
    expect(text('2,300 Bag'), findsOneWidget);
    expect(text('DOC-2300'), findsOneWidget, reason: 'the newest first');
    expect(text('+5'), findsWidgets);
    expect(asked.length, lessThan(3), reason: 'not everything at once');
    for (var i = 0; i < 400 && find.text('DOC-1').evaluate().isEmpty; i++) {
      await t.drag(find.byType(ListView), const Offset(0, -1500));
      await t.pumpAndSettle();
    }
    expect(find.text('DOC-1'), findsOneWidget, reason: 'the very first movement is reached');
    expect(asked, [for (var p = 1; p <= 46; p++) p], reason: 'each page once');
  });
}
