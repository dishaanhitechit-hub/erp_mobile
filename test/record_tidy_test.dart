import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:erp_mobile/config/module_registry.dart';
import 'package:erp_mobile/screens/common/detail_screen.dart';
import 'package:erp_mobile/services/record_tidy.dart';
import 'package:erp_mobile/services/record_utils.dart';

Map<String, String> facts(Map<String, dynamic> r) => {for (final f in RecordParts(r).facts) f.key: f.value};

const note = <String, dynamic>{
  'id': 2, 'entryDate': '2026-06-20', 'vendorName': 'Party', 'vendorGstn': 'GST1', 'invoiceId': 5, 'invoiceNo': '105', 'invoiceAmount': 1180.0,
  'orderKey': 'M5', 'orderNumber': 'WO-105', 'orderErpNo': null, 'orderType': 'Material', 'purchaseBillNo': '105', 'billNumber': 'V/105',
  'partyInvoiceNo': 'V/105', 'basicAmount': 100.0, 'gstAmount': 18.0, 'totalAmount': 118.0,
  'items': [{'id': 1, 'slNo': 1, 'ccCode': 'DRLC', 'ccName': 'Work Charges', 'reason': 'Material Shortage', 'reasonCode': 'DN-01', 'basicAmount': 100.0, 'gstPercent': 18.0, 'totalAmount': 118.0}],
  'gstLines': [
    {'gstType': 'IGST', 'ccName': 'Input-IGST', 'gstAmount': 18.0, 'percent': 18.0, 'isSelected': true},
    {'gstType': 'CGST', 'ccName': 'Input-CGST', 'gstAmount': 0.0, 'percent': 0.0, 'isSelected': false},
  ],
};

void main() {
  test('a debit note says its invoice once and hides internal codes', () {
    final r = tidyRecord('debit_note', note), f = facts(r);
    expect(f['Invoice No'], '105');
    expect(f['Party Invoice No'], 'V/105');
    expect(f['Order Number'], 'WO-105');
    expect(f['Invoice Amount'], '₹1,180.00');
    for (final gone in ['Order Key', 'Purchase Bill No', 'Bill Number']) { expect(f.containsKey(gone), isFalse, reason: gone); }
    expect(r['gstLines'], hasLength(1));
    expect((r['items'] as List).first, isNot(contains('reasonCode')));
    // the note's own sum only
    expect([for (final a in RecordParts(r).amounts) a.key], ['basicAmount', 'gstAmount', 'totalAmount']);
    expect(note['orderKey'], 'M5', reason: 'the record itself is not changed');
  });

  test('a credit note names the client', () {
    final f = facts(tidyRecord('credit_note', {...note, 'saleBillNo': '105', 'orderErpNo': 'SO1'}));
    expect(f['Client GSTIN'], 'GST1');
    expect(f.containsKey('Vendor GSTN'), isFalse);
    expect(f.containsKey('Sale Bill No'), isFalse);
    expect(f['Order ERP No'], 'SO1');
  });

  test('a journal shows the invoice it is made on, without the working figures', () {
    final r = tidyRecord('journal_entry', {
      'voucherNo': 'JA1', 'refBillType': 'sale_bill', 'refBillId': 2, 'refBillDocNo': 'INV2',
      'refInvoice': {'invoiceNo': 'INV2', 'partyName': 'Client A', 'invoiceDate': '2026-06-01', 'totalAmount': 500.0, 'remainingAmount': 400.0,
        'heldByCc': {'7': 20.0}, 'ccs': [{'ccCode': 'X'}], 'orders': [{'orderNo': 'PO-9'}]},
      'lines': [
        {'accountType': 'CC', 'accountName': 'TDS on Sale', 'isDebtor': false, 'drCr': 'Dr', 'debitAmount': 20.0, 'creditAmount': 0.0},
        {'accountType': 'Vendor', 'accountName': 'Client A', 'isDebtor': true, 'drCr': 'Cr', 'debitAmount': 0.0, 'creditAmount': 20.0},
      ],
    });
    final p = RecordParts(r), f = facts(r);
    expect(f, containsPair('Sale Invoice', 'INV2'));
    expect(f, containsPair('Client Name', 'Client A'));
    expect(f, containsPair('Order No', 'PO-9'));
    expect(f, containsPair('Invoice Amount', '₹500.00'));
    expect(f, containsPair('Invoice Date', '01 Jun 2026'));
    expect(p.maps, isEmpty);
    expect(p.amounts, isEmpty);
    expect([for (final l in r['lines'] as List) l['accountType']], ['CC', 'Client']);
  });

  test('a journal without an invoice, and answers of an older server, stay as they are', () {
    expect(facts(tidyRecord('journal_entry', {'refBillType': null, 'refBillDocNo': null, 'refInvoice': null, 'entryMode': 'new_voucher'})), {'Entry Mode': 'New voucher'});
    expect(facts(tidyRecord('journal_entry', {'refBillType': 'purchase_bill', 'refBillDocNo': '12'})), {'Purchase Invoice': '12'});
    expect(facts(tidyRecord('debit_note', {'billNumber': 'V/1', 'orderNumber': 'O1'})), {'Bill Number': 'V/1', 'Order Number': 'O1'});
    expect(tidyRecord('indent', {'a': 1, 'items': [{'reasonCode': 'x'}]}), {'a': 1, 'items': [{'reasonCode': 'x'}]});
  });

  test('a CC says in words where a journal can use it', () {
    expect(facts(tidyRecord('cc_code', {'adjustWith': null, 'journalAdjust': 'sales'})), {'Journal Adjust': 'Sale invoice'});
    expect(facts(tidyRecord('sub_group_list', {'adjustWith': null, 'adjustWithInherited': 'purchase'})), {'Journal Adjust': 'Purchase invoice'});
    expect(facts(tidyRecord('group_list', {'adjustWith': 'none'})), isEmpty);
  });

  test('the debit note list shows our bill number and the party\'s', () {
    final row = RowInfo({...note, 'debitNoteNo': 'DB/SIRO/01'}, moduleByKey('debit_note')!);
    expect(row.title, 'DB/SIRO/01');
    expect(row.meta, '20 Jun 2026, 105, V/105');
  });

  testWidgets('a note line shows its reason', (t) async {
    await t.pumpWidget(MaterialApp(home: Scaffold(body: ItemRow((tidyRecord('debit_note', note)['items'] as List).first as Map<String, dynamic>))));
    expect(find.textContaining('Material Shortage', findRichText: true), findsOneWidget);
    expect(find.textContaining('DN-01', findRichText: true), findsNothing);
  });
}
