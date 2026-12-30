import 'package:flutter_test/flutter_test.dart';
import 'package:erp_mobile/config/module_registry.dart';
import 'package:erp_mobile/screens/common/report_view.dart';

void main() {
  test('opening balance line shows the balance, not zero', () {
    final r = ReportRow.of({'date': '2026-07-01', 'docType': 'Opening Balance', 'docNo': '', 'particular': 'Balance brought forward',
      'debit': 0.0, 'credit': 0.0, 'balance': 100000.0, 'balanceType': 'Cr'});
    expect(r.title, 'Balance brought forward');
    expect(r.right, '₹1,00,000.00 Cr');
    expect(r.rightSub, isNull);
  });

  test('My Ledger: a voucher outside bank and cash shows its own amount', () {
    final r = ReportRow.of({'docNo': 'JV1', 'particular': 'Site expense', 'amount': 8000.0, 'debit': 0.0, 'credit': 0.0, 'balance': 500.0, 'balanceType': 'Dr'});
    expect(r.title, 'JV1');
    expect(r.right, '₹8,000.00');
    expect(r.rightSub, 'Bal ₹500.00 Dr');
    final paid = ReportRow.of({'docNo': 'BPR1', 'particular': 'x', 'amount': 700.0, 'debit': 0.0, 'credit': 700.0, 'balance': 200.0, 'balanceType': 'Cr'});
    expect(paid.right, '₹700.00 Cr');
    expect(paid.rightSub, 'Bal ₹200.00 Cr');
  });

  test('a ledger from the server before this change reads as it did', () {
    final r = ReportRow.of({'voucherNo': 'JV1', 'narration': 'n', 'debit': 50.0, 'credit': 0.0, 'balance': -20.0});
    expect(r.right, '₹50.00 Dr');
    expect(r.rightSub, startsWith('Bal '));
  });

  test('balance figures carry their side', () {
    final d = ReportData({'summary': {'openingBalance': 100.0, 'openingBalanceType': 'Cr', 'closingBalance': 70.0, 'balanceType': 'Dr', 'totalDebit': 30.0}, 'entries': []});
    expect(d.sides, {'openingBalance': 'Cr', 'closingBalance': 'Dr'});
  });

  test('outstanding lists say when a line is an advance', () {
    final r = ReportRow.of({'vendorId': 1, 'ledgerCode': 'D1', 'ledgerName': 'Client', 'partyType': 'Client', 'note': 'Advance received from client', 'outstanding': 40.0});
    expect(r.title, 'Client');
    expect(r.sub, contains('Advance received from client'));
    expect(ReportRow.of({'ledgerName': 'V', 'partyType': 'Vendor', 'note': '', 'outstanding': 40.0}).sub, isNull);
  });

  test('General Ledger asks for a bank account by the type the server knows', () {
    final types = [for (final p in moduleByKey('accounting_ledger')!.morePickers) p.extra['account_type']];
    expect(types, ['Vendor', 'BankCash']);
  });
}
