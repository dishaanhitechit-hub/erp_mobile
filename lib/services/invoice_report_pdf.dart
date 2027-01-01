import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../screens/common/print_view_screen.dart';
import 'invoice_track.dart';
import 'record_utils.dart';

const _ink = PdfColor.fromInt(0xFF1F2937), _muted = PdfColor.fromInt(0xFF6B7280), _line = PdfColor.fromInt(0xFFD1D5DB);
const _head = PdfColor.fromInt(0xFFE5E7EB), _band = PdfColor.fromInt(0xFFF1F5F9);
const _keys = ['total', 'paid', 'adjusted', 'waiting', 'remaining'];

String _amount(dynamic v) => pdfSafe(RecordUtils.money(trackNum(v))).replaceFirst('Rs. ', '');

/// The report as the web prints it: by month or week, each invoice with the documents that settled it.
Future<Uint8List> buildInvoiceReportPdf(TrackWords w, TrackQuery q, Map<String, dynamic> data, {String? project, bool logo = true}) async {
  final image = logo ? await loadPdfLogo() : null;
  final rows = trackMaps(data['rows']), sum = Map<String, dynamic>.from(data['summary'] as Map? ?? {});
  const widths = {
    0: pw.FlexColumnWidth(1.5), 1: pw.FlexColumnWidth(1.4), 2: pw.FlexColumnWidth(1.3), 3: pw.FlexColumnWidth(2.4),
    4: pw.FlexColumnWidth(1.35), 5: pw.FlexColumnWidth(1.35), 6: pw.FlexColumnWidth(1.2), 7: pw.FlexColumnWidth(1.25), 8: pw.FlexColumnWidth(1.35), 9: pw.FlexColumnWidth(1.25),
  };
  pw.Widget cell(String s, {bool right = false, bool bold = false}) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 2.5),
        child: pw.Text(pdfSafe(s), textAlign: right ? pw.TextAlign.right : pw.TextAlign.left,
            style: pw.TextStyle(fontSize: 7.5, color: _ink, fontWeight: bold ? pw.FontWeight.bold : null)),
      );
  pw.Widget table(List<pw.TableRow> r) => pw.Table(columnWidths: widths, border: pw.TableBorder.all(color: _line, width: 0.4), children: r);
  pw.TableRow figures(String label, Map s, PdfColor color) => pw.TableRow(decoration: pw.BoxDecoration(color: color), children: [
        cell(label, bold: true), cell(''), cell(''), cell(''), for (final k in _keys) cell(_amount(s[k]), right: true, bold: true), cell(''),
      ]);
  String two(dynamic a, dynamic b) => [a, b].where((x) => x != null && '$x'.isNotEmpty).join('\n');

  List<pw.Widget> invoice(Map<String, dynamic> r) {
    final entries = [for (final e in trackMaps(r['entries'])) TrackEntry(e, w)], days = trackNum(r['days']);
    return [
      table([
        pw.TableRow(children: [
          cell(two(r['invoiceNo'], trackDay(r['invoiceDate']))),
          cell(two(trackOrders(r), trackDay(trackMaps(r['orders']).firstOrNull?['orderDate']))),
          cell(two(w.isSale ? r['erpOrderNo'] : r['erpNo'], r['sourceNo'])), cell('${r['partyName'] ?? ''}'),
          for (final k in _keys) cell(_amount(r[k]), right: true),
          cell(two(w.status[r['status']], days > 0 ? '$days days' : '')),
        ]),
      ]),
      if (entries.isNotEmpty)
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.fromLTRB(10, 1.5, 3, 2.5),
          decoration: const pw.BoxDecoration(border: pw.Border(left: pw.BorderSide(color: _line, width: 0.4), right: pw.BorderSide(color: _line, width: 0.4))),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            for (final e in entries)
              pw.Text(pdfSafe('${[trackDay(e.e['date']), e.title, e.money, e.why, e.bank, e.state].where((x) => x.isNotEmpty).join(', ')}:  ${_amount(e.amount)}'),
                  style: const pw.TextStyle(fontSize: 6.5, color: _muted)),
          ]),
        ),
    ];
  }

  final doc = pw.Document(title: w.title, author: 'Edox');
  final chosen = [
    if (project != null) 'Project $project',
    if (q.from != null) '${RecordUtils.dayOf(q.from!)} to ${RecordUtils.dayOf(q.to ?? q.from!)}',
    if (q.status != null) w.status[q.status]!,
    if (q.search.isNotEmpty) 'Search: ${q.search}',
  ].join(', ');
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4.landscape,
    margin: const pw.EdgeInsets.fromLTRB(24, 20, 24, 22),
    maxPages: 500,
    header: (c) => pw.Column(children: [
      pw.Row(children: [
        if (image != null) pw.Image(pw.MemoryImage(image), height: 34) else pw.Text('DISHAAN HI-TECH', style: const pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: _ink)),
        pw.Spacer(),
        pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Text(w.title, style: const pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: _ink)),
          if (chosen.isNotEmpty) pw.Text(pdfSafe(chosen), style: const pw.TextStyle(fontSize: 8, color: _muted)),
        ]),
      ]),
      pw.SizedBox(height: 6),
      table([
        pw.TableRow(decoration: const pw.BoxDecoration(color: _head), children: [
          for (final (i, h) in ['${w.invoice} No', 'Order No', 'ERP No', w.party, 'Amount', w.paid, 'Adjusted', 'Waiting', 'Remaining', 'Status'].indexed)
            cell(h, bold: true, right: i > 3 && i < 9),
        ]),
      ]),
    ]),
    footer: (c) => pw.Row(children: [
      pw.Text('Generated from Edox mobile on ${RecordUtils.dayOf(DateTime.now())}', style: const pw.TextStyle(fontSize: 7, color: _muted)),
      pw.Spacer(),
      pw.Text('Page ${c.pageNumber} of ${c.pagesCount}', style: const pw.TextStyle(fontSize: 7, color: _muted)),
    ]),
    build: (c) => [
      for (final p in trackMaps(data['periods'])) ...[
        table([figures('${periodName(p, q.by)}\n${w.count(trackNum(p['count']))}', p, _band)]),
        for (final r in rows) if (r['period'] == p['from']) ...invoice(r),
      ],
      table([figures('Grand total', sum, _head)]),
    ],
  ));
  return doc.save();
}
