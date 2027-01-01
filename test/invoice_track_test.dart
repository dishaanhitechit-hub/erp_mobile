import 'package:erp_mobile/config/module_registry.dart';
import 'package:erp_mobile/screens/native/invoice_track_screens.dart';
import 'package:erp_mobile/services/api_service.dart';
import 'package:erp_mobile/services/invoice_report_pdf.dart';
import 'package:erp_mobile/services/invoice_track.dart';
import 'package:erp_mobile/widgets/highlight.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> bill(int n, {String status = 'part', String period = '2026-06-01', List<Map<String, dynamic>> entries = const []}) => {
      'id': n, 'invoiceNo': 'V/$n', 'invoiceDate': '2026-06-17', 'orders': [{'orderNo': 'WO-$n', 'orderDate': '2026-05-01'}], 'partyId': 1, 'partyName': 'Party A',
      'erpNo': '$n', 'erpDate': '2026-06-19', 'sourceNo': 'BR$n', 'total': 1000.0, 'paid': 400.0, 'adjusted': 100.0, 'waiting': 50.0, 'remaining': 450.0,
      'status': status, 'days': 20, 'notInBank': 1, 'period': period, 'entries': entries,
    };
final entries = [
  {'kind': 'payment', 'docId': 7, 'docNo': 'BPR1', 'date': '2026-06-28', 'amount': 400.0, 'approved': true, 'status': 'Approved', 'mode': 'Bank', 'account': 'HDFC 1', 'utr': 'U77', 'inBank': false},
  {'kind': 'journal', 'docId': 8, 'docNo': 'JA1', 'date': '2026-06-29', 'amount': 100.0, 'approved': true, 'status': 'Approved', 'reason': 'TDS on Service'},
  {'kind': 'payment', 'docId': 9, 'docNo': 'BPR2', 'date': '2026-06-30', 'amount': 50.0, 'approved': false, 'status': 'Pending_L1', 'mode': 'Cash'},
];

Map<String, dynamic> answer(List<Map<String, dynamic>> rows) => {
      'summary': {'count': 60, 'total': 60000.0, 'paid': 24000.0, 'adjusted': 6000.0, 'waiting': 3000.0, 'remaining': 27000.0},
      'counts': {'all': 60, 'unpaid': 0, 'part': 59, 'waiting': 0, 'paid': 1, 'bank': 2}, 'by': 'month',
      'periods': [
        {'from': '2026-06-01', 'to': '2026-06-30', 'count': 58, 'total': 1.0, 'paid': 0.0, 'adjusted': 0.0, 'waiting': 0.0, 'remaining': 26000.0},
        {'from': '2026-05-01', 'to': '2026-05-31', 'count': 2, 'total': 1.0, 'paid': 0.0, 'adjusted': 0.0, 'waiting': 0.0, 'remaining': 1000.0},
      ],
      'parties': [], 'rows': rows,
    };

final asked = <(Map<String, String>, int)>[];
Future<PageData> server(TrackWords w, TrackQuery q, int page, int limit) async {
  asked.add((q.params(w), page));
  if (q.search == 'nothing') return PageData(answer([]), total: 0, hasNext: false);
  final all = [for (var i = 1; i <= 60; i++) bill(i, period: i > 58 ? '2026-05-01' : '2026-06-01', entries: i == 1 ? entries : const [])];
  final from = (page - 1) * limit;
  return PageData(answer(all.skip(from).take(limit).toList()), total: 60, hasNext: from + limit < 60);
}

void main() {
  setUp(asked.clear);
  Widget app(Widget body) => MaterialApp(home: Scaffold(body: body));
  Finder text(String s) => find.textContaining(s, findRichText: true);

  test('what settled an invoice, in words, and the page each document opens', () {
    final [pay, journal, draft] = [for (final e in entries) TrackEntry(e, TrackWords.purchase)];
    expect((pay.title, pay.money, pay.meta), ('Payment BPR1', 'HDFC 1, UTR U77', '28 Jun 2026, not in bank statement'));
    expect((journal.why, journal.link), ('TDS on Service', ('journal_entry', 8)));
    expect((draft.money, draft.meta, draft.notInBank), ('Cash', '30 Jun 2026, Pending L1', false));
    const adv = TrackEntry({'kind': 'advance', 'docId': 3, 'docNo': 'ADJ1', 'requestNo': 'PR9', 'advance': [{'docId': 5, 'docNo': 'BPR5'}]}, TrackWords.purchase);
    expect((adv.why, adv.link), ('request PR9, paid by BPR5', ('payment_list', 5)));
    expect(const TrackEntry({'kind': 'note', 'docId': 2, 'docNo': '001'}, TrackWords.sale).link, ('credit_note', 2));
    // every page a document opens exists in the app
    for (final k in ['payment_list', 'receipt_billing', 'journal_entry', 'debit_note', 'credit_note', 'purchases', 'sale', 'contra']) {
      expect(moduleByKey(k)?.detail, isNotNull, reason: k);
    }
  });

  test('the person\'s own numbers come first, then ours', () {
    expect(trackMeta(bill(3), TrackWords.purchase), '17 Jun 2026, Order WO-3, ERP 3');
    expect(periodName(const {'from': '2026-06-01', 'to': '2026-06-30'}, 'month'), 'June 2026');
    expect(periodName(const {'from': '2026-06-29', 'to': '2026-07-05'}, 'week'), '29 Jun 2026 to 05 Jul 2026');
  });

  testWidgets('shows what remains, loads on while scrolling, searches and filters on the server', (t) async {
    await t.pumpWidget(app(const InvoiceTrackBody(words: TrackWords.purchase, fetch: server)));
    await t.pumpAndSettle();
    expect(text('₹27,000.00'), findsOneWidget);
    expect(text('Remaining to pay, 60 bills'), findsOneWidget);
    expect(text('June 2026, 58 bills'), findsOneWidget);
    expect(find.text('Part paid 59'), findsOneWidget);
    expect(find.text('Unpaid 0'), findsNothing, reason: 'a filter that finds nothing is not offered');
    await t.drag(find.byType(ListView).last, const Offset(0, -6000));
    await t.pumpAndSettle();
    await t.drag(find.byType(ListView).last, const Offset(0, -6000));
    await t.pumpAndSettle();
    expect(asked.map((a) => a.$2), [1, 2]);
    expect(text('May 2026, 2 bills'), findsOneWidget);

    await t.enterText(find.byType(TextField), 'u77');
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    expect(asked.last.$1, {'type': 'purchase', 'by': 'month', 'search': 'u77'});
    await t.tap(find.text('Not in bank 2'));
    await t.pumpAndSettle();
    expect(asked.last.$1['status'], 'bank');
    await t.tap(find.text('Weekly'));
    await t.pumpAndSettle();
    expect(asked.last.$1['by'], 'week');
    await t.enterText(find.byType(TextField), 'nothing');
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    expect(find.text('No matching bills'), findsOneWidget);
    await t.tap(find.text('Show all'));
    await t.pumpAndSettle();
    expect(asked.last.$1, {'type': 'purchase', 'by': 'week'});
  });

  testWidgets('one invoice: documents, bank, amounts; fits a small phone in large text', (t) async {
    t.view.physicalSize = const Size(320 * 2, 640 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.5)), child: child!),
      home: SearchScope(words: const ['u77'], child: InvoiceTrackScreen(row: bill(1, entries: entries), words: TrackWords.purchase)),
    ));
    await t.pumpAndSettle();
    expect(text('Remaining to pay of ₹1,000.00'), findsOneWidget);
    expect(text('Payment BPR1'), findsOneWidget);
    expect(text('not in bank statement'), findsOneWidget);
    await t.drag(find.byType(ListView), const Offset(0, -900));
    await t.pumpAndSettle();
    expect(text('V/1, 17 Jun 2026'), findsOneWidget);
    expect(text('1, 19 Jun 2026'), findsWidgets);
    expect(find.text('Open bill'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('reconcile opens the documents that make a difference', (t) async {
    await t.pumpWidget(MaterialApp(
      home: ReconcileScreen(words: TrackWords.purchase, fetch: (_) async => {
        'rows': [
          {'partyId': 1, 'partyName': 'Party A', 'expected': 100.0, 'ledger': 130.0, 'difference': 30.0,
            'differences': [{'source': 'journal_entry', 'docId': 4, 'docNo': 'JV4', 'date': '2026-06-25', 'amount': 30.0, 'booked': true, 'onInvoice': false}]},
          {'partyId': 2, 'partyName': 'Party B', 'expected': 50.0, 'ledger': 50.0, 'difference': 0.0, 'differences': []},
        ],
      }),
    ));
    await t.pumpAndSettle();
    expect(text('Matches'), findsOneWidget);
    expect(text('JV4'), findsNothing);
    await t.tap(find.text('Party A'));
    await t.pumpAndSettle();
    expect(text('Journal Entry JV4'), findsOneWidget);
    expect(text('25 Jun 2026, In accounts, not on an invoice'), findsOneWidget);
  });

  test('the PDF holds a long report over many pages', () async {
    final rows = [for (var i = 1; i <= 200; i++) bill(i, entries: entries)];
    final d = answer(rows)..['periods'] = [{'from': '2026-06-01', 'to': '2026-06-30', 'count': 200, 'total': 1.0, 'paid': 0.0, 'adjusted': 0.0, 'waiting': 0.0, 'remaining': 1.0}];
    final bytes = await buildInvoiceReportPdf(TrackWords.purchase, const TrackQuery(status: 'part'), d, project: 'P1', logo: false);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(RegExp('/Type/Page[^s]').allMatches(String.fromCharCodes(bytes)).length, greaterThan(5));
  });
}
