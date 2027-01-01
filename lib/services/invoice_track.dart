import 'package:intl/intl.dart';
import 'api_service.dart';
import 'record_utils.dart';

/// Words and links of the invoice report (server: finance/invoices/track.py).
/// Purchase bills are paid, sale invoices are received.
class TrackWords {
  final String type, invoice, party, paid, remaining, from, title;
  final Map<String, String> status;
  const TrackWords._(this.type, this.invoice, this.party, this.paid, this.remaining, this.from, this.title, this.status);

  static const purchase = TrackWords._('purchase', 'Bill', 'Vendor', 'Paid', 'Remaining to pay', 'Paid from', 'Purchase Invoice Report',
      {'unpaid': 'Unpaid', 'part': 'Part paid', 'waiting': 'Waiting approval', 'paid': 'Paid', 'bank': 'Not in bank'});
  static const sale = TrackWords._('sale', 'Invoice', 'Client', 'Received', 'Remaining to receive', 'Received in', 'Sale Invoice Report',
      {'unpaid': 'Not received', 'part': 'Part received', 'waiting': 'Waiting approval', 'paid': 'Received', 'bank': 'Not in bank'});

  bool get isSale => type == 'sale';
  String count(num n) => '$n ${invoice.toLowerCase()}${n == 1 ? '' : 's'}';
}

/// Module key of a list with a Report tab → its words.
TrackWords? trackWordsOf(String moduleKey) => switch (moduleKey) { 'sale' => TrackWords.sale, 'purchases' => TrackWords.purchase, _ => null };

const trackPath = '/finance/invoices/track', reconcilePath = '/finance/invoices/reconcile';

/// What the reader chose; [params] is the same for the screen and its PDF.
class TrackQuery {
  final String search, by;
  final String? status;
  final DateTime? from, to;
  const TrackQuery({this.search = '', this.by = 'month', this.status, this.from, this.to});

  bool get narrows => search.isNotEmpty || status != null || from != null;

  static final _iso = DateFormat('yyyy-MM-dd');
  Map<String, String> params(TrackWords w) => {
        'type': w.type, 'by': by,
        if (search.isNotEmpty) 'search': search,
        if (status != null) 'status': status!,
        if (from != null) 'from': _iso.format(from!),
        if (to != null) 'to': _iso.format(to!),
      };
}

num trackNum(dynamic v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;
String trackDay(dynamic v) { final d = RecordUtils.parseDate(v); return d == null ? '' : RecordUtils.dayOf(d); }
List<Map<String, dynamic>> trackMaps(dynamic v) => [if (v is List) for (final e in v) if (e is Map) Map<String, dynamic>.from(e)];
String trackOrders(Map r) => [for (final o in trackMaps(r['orders'])) if ('${o['orderNo'] ?? ''}'.isNotEmpty) '${o['orderNo']}'].join(', ');
String _join(Iterable<dynamic> parts) => [for (final p in parts) if (p != null && '$p'.trim().isNotEmpty) '$p'].join(', ');

final _month = DateFormat('MMMM yyyy');
/// "June 2026" or "29 Jun 2026 to 05 Jul 2026"
String periodName(Map p, String by) {
  final a = RecordUtils.parseDate(p['from']);
  return by == 'week' || a == null ? '${trackDay(p['from'])} to ${trackDay(p['to'])}' : _month.format(a);
}

/// The line under an invoice: its date and the order first, our own number after them.
String trackMeta(Map r, TrackWords w) {
  final order = trackOrders(r), ours = w.isSale ? r['erpOrderNo'] : r['erpNo'];
  return _join([trackDay(r['invoiceDate']), if (order.isNotEmpty) 'Order $order', if (ours != null) 'ERP $ours']);
}

/// One document that settled an invoice: what it is, the words under it, and the module that opens it.
class TrackEntry {
  final Map<String, dynamic> e;
  final TrackWords w;
  const TrackEntry(this.e, this.w);

  String get name => switch (e['kind']) {
        'payment' => 'Payment', 'receipt' => 'Receipt billing', 'advance' => 'Advance adjusted', 'journal' => 'Journal',
        _ => w.isSale ? 'Credit Note' : 'Debit Note',
      };
  String get title => '$name ${e['docNo'] ?? ''}'.trim();
  num get amount => trackNum(e['amount']);
  bool get approved => e['approved'] == true;
  bool get notInBank => approved && e['inBank'] == false;

  /// "HDFC Current 4471, UTR HDFC…"
  String get money => _join([
        if (e['mode'] == 'Cash') 'Cash', e['account'], if (e['utr'] != null) 'UTR ${e['utr']}',
      ]);
  String get why => _join([
        e['reason'], if (e['onProforma'] != null) 'on proforma ${e['onProforma']}', if (e['receiptNo'] != null) 'receipt ${e['receiptNo']}',
        if (e['requestNo'] != null) 'request ${e['requestNo']}',
        if (trackMaps(e['advance']) case final a when a.isNotEmpty) 'paid by ${a.map((x) => x['docNo']).join(', ')}',
      ]);
  String get bank => e['inBank'] == true ? 'in bank statement ${trackDay(e['bankDate'])}' : notInBank ? 'not in bank statement' : '';
  String get state => approved ? '' : RecordUtils.plain('${e['status'] ?? 'Draft'}');
  String get meta => _join([trackDay(e['date']), bank, state]);

  /// (module key, record id) to open, or null.
  (String, Object)? get link {
    final key = switch (e['kind']) {
      'payment' => 'payment_list', 'receipt' => 'receipt_billing', 'journal' => 'journal_entry',
      'note' => w.isSale ? 'credit_note' : 'debit_note',
      'advance' => 'payment_list', // the payment the advance was made with
      _ => null,
    };
    final made = trackMaps(e['advance']);
    final Object? id = e['kind'] != 'advance' ? e['docId'] : made.isEmpty ? null : made.first['docId'];
    if (key == null || id == null) return null;
    return (key, id);
  }
}

/// A document that makes the accounts differ from the invoices.
class TrackGap {
  final Map<String, dynamic> x;
  const TrackGap(this.x);
  static const _modules = {
    'purchase_bill': 'purchases', 'sale_bill': 'sale', 'bill_payment': 'payment_list', 'sale_receipt_billing': 'receipt_billing',
    'debit_note': 'debit_note', 'credit_note': 'credit_note', 'journal_entry': 'journal_entry', 'contra_entry': 'contra',
  };
  String get title => '${RecordUtils.humanize('${x['source']}')} ${x['docNo'] ?? ''}'.trim();
  String get why => x['onInvoice'] != true ? 'In accounts, not on an invoice' : x['booked'] != true ? 'On an invoice, not in accounts' : 'Amount is different';
  String get meta => _join([trackDay(x['date']), why]);
  num get amount => trackNum(x['amount']);
  (String, Object)? get link {
    final Object? id = x['docId'];
    final key = _modules['${x['source']}'];
    if (key == null || id == null) return null;
    return (key, id);
  }
}

Future<PageData> fetchTrack(TrackWords w, TrackQuery q, int page, int limit) =>
    ApiService.instance.getPage(trackPath, params: q.params(w), page: page, limit: limit);

/// Every row at once, for the PDF.
Future<Map<String, dynamic>> fetchWholeTrack(TrackWords w, TrackQuery q) async {
  final d = await ApiService.instance.get(trackPath, params: q.params(w));
  return d is Map ? Map<String, dynamic>.from(d) : {};
}
