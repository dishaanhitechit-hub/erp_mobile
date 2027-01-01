import 'record_utils.dart';

/// A record as a reader wants it, before the detail page sorts it into sections: no internal codes,
/// nothing said twice, a client called a client. Works on a copy; an answer without the newer fields
/// (an older server, a saved offline copy) stays as it is.
Map<String, dynamic> tidyRecord(String moduleKey, Map<String, dynamic> data) {
  final r = {...data};
  // only the GST in use: IGST, or CGST with SGST
  if (r['gstLines'] is List) r['gstLines'] = [for (final l in r['gstLines'] as List) if (l is! Map || l['isSelected'] != false) l];
  _journalAdjust(r);
  switch (moduleKey) {
    case 'debit_note' || 'credit_note':
      _note(r, client: moduleKey == 'credit_note');
    case 'journal_entry':
      _journal(r);
  }
  return r;
}

/// Debit / credit note: made on one invoice, each line with its reason.
void _note(Map<String, dynamic> r, {required bool client}) {
  if (client && r.containsKey('vendorGstn')) r['clientGstin'] = r.remove('vendorGstn');
  r.remove('orderKey');
  if (r['orderErpNo'] == r['orderNumber']) r.remove('orderErpNo');
  if (_has(r['invoiceNo'])) {
    // the same number again under its older names; billNumber is the party's own number
    r..remove('purchaseBillNo')..remove('saleBillNo');
    if (_has(r['partyInvoiceNo'])) r.remove('billNumber');
  }
  // the invoice's amount is not a part of the note's own sum
  if (r['invoiceAmount'] is num) r['invoiceAmount'] = RecordUtils.money(r['invoiceAmount']);
  r['items'] = _lines(r['items'], (l) => l..remove('reasonCode'));
}

/// Journal: the invoice it is made on as a few plain facts, not the server's working figures.
void _journal(Map<String, dynamic> r) {
  final type = r.remove('refBillType'), inv = r.remove('refInvoice'), no = r.remove('refBillDocNo');
  final sale = type == 'sale_bill';
  if (_has(no)) r[sale ? 'saleInvoice' : type == 'purchase_bill' ? 'purchaseInvoice' : 'receiptBilling'] = no;
  if (inv is Map) {
    r[sale ? 'clientName' : 'vendorName'] = inv['partyName'];
    r['invoiceDate'] = inv['invoiceDate'];
    final orders = {for (final o in inv['orders'] is List ? inv['orders'] as List : const []) if (o is Map && _has(o['orderNo'])) '${o['orderNo']}'};
    if (orders.isNotEmpty) r['orderNo'] = orders.join(', ');
    if (inv['totalAmount'] is num) r['invoiceAmount'] = RecordUtils.money(inv['totalAmount']);
  }
  r['lines'] = _lines(r['lines'], (l) {
    if (l.remove('isDebtor') == true && sale && l['accountType'] == 'Vendor') l['accountType'] = 'Client';
    return l;
  });
}

/// CC code, group, sub group: the journals it can be used in, in words.
void _journalAdjust(Map<String, dynamic> r) {
  if (!r.containsKey('journalAdjust') && !r.containsKey('adjustWith')) return;
  final own = r.remove('adjustWith'), above = r.remove('adjustWithInherited');
  final use = r.containsKey('journalAdjust') ? r['journalAdjust'] : own ?? above;
  final words = const {'sales': 'Sale invoice', 'purchase': 'Purchase invoice', 'both': 'Sale and purchase invoice'}[use];
  words == null ? r.remove('journalAdjust') : r['journalAdjust'] = words;
}

bool _has(dynamic v) => v != null && '$v'.trim().isNotEmpty;

dynamic _lines(dynamic v, Map<String, dynamic> Function(Map<String, dynamic>) f) =>
    v is List ? [for (final l in v) l is Map ? f(Map<String, dynamic>.from(l)) : l] : v;
