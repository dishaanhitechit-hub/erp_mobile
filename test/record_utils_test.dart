import 'package:flutter_test/flutter_test.dart';
import 'package:erp_mobile/services/record_utils.dart';
import 'package:erp_mobile/config/module_registry.dart';

void main() {
  test('detects fields on an indent row', () {
    final r = {'id': 1, 'indentNo': 'IND-001', 'projectCode': 'P1', 'indentCategoryName': 'Cement',
      'indentStatus': 'Approved', 'totalAmount': 12500.5, 'indentDate': '2026-10-01'};
    final t = RecordUtils.titleKey(r);
    expect(t, 'indentNo');
    expect(RecordUtils.subtitleKey(r, t), 'indentCategoryName');
    expect(RecordUtils.statusKey(r), 'indentStatus');
    expect(RecordUtils.amountKey(r), 'totalAmount');
    expect(RecordUtils.dateKey(r), 'indentDate');
    expect(RecordUtils.humanize('indentCategoryName'), 'Indent Category Name');
  });

  test('extracts nested lists', () {
    expect(RecordUtils.extractList({'items': [{'a': 1}]}).length, 1);
    expect(RecordUtils.extractList([{'a': 1}, {'b': 2}]).length, 2);
  });

  test('registry keys are unique and nothing is editable', () {
    final mods = [for (final s in allSections) ...s.modules];
    expect(mods.map((m) => m.key).toSet().length, mods.length);
    expect(mods.any((m) => m.canEdit), isFalse);
  });

  test('every list and tab says where its data is', () {
    // modules without any of it are the "Coming soon" ones
    final leaves = [for (final s in allSections) for (final m in s.modules) if (m.available) ...(m.views.isEmpty ? [m] : m.views)];
    expect(leaves.map((m) => m.key).toSet().length, leaves.length);
    for (final m in leaves) {
      if (m.kind == ModuleKind.native) continue;
      expect(m.endpoint, startsWith('/'), reason: m.key);
      expect(m.detail ?? '/', isNot(endsWith('//')), reason: m.key);
    }
  });

  test('sale bill lists ask for the modes the server knows', () {
    expect(moduleByKey('sale_claim_bill')!.params, {'mode': 'sale_claim_bill'});
    expect(moduleByKey('sale_certified_bill')!.params, {'mode': 'sale_certified_bill'});
    expect(moduleByKey('payment_request')!.endpoint, '/billing/payment-request/list');
  });

  test('reads both date styles the server sends, without a time-zone shift', () {
    expect(RecordUtils.parseDate('Wed, 01 Jul 2026 00:00:00 GMT'), DateTime(2026, 7, 1));
    expect(RecordUtils.format('indentDate', 'Wed, 01 Jul 2026 00:00:00 GMT'), '01 Jul 2026');
    expect(RecordUtils.format('nextServiceDue', '2026-07-01'), '01 Jul 2026');
  });

  test('money, counts and percentages', () {
    expect(RecordUtils.figure('totalAmount', 1250000.5), '₹12,50,000.50');
    expect(RecordUtils.figure('overdue', 3), '3');
    expect(RecordUtils.figure('totalTasks', 1), '1');
    expect(RecordUtils.figure('due', 46588.14), '₹46,588.14');
    expect(RecordUtils.figure('onTimePercent', 80), '80%');
    expect(RecordUtils.figure('receivedQty', 12.5), '12.5');
  });

  test('server codes read as words; document numbers stay as they are', () {
    expect(RecordUtils.plain('WRITE_OFF'), 'Write off');
    expect(RecordUtils.plain('Pending_L1'), 'Pending L1');
    expect(RecordUtils.plain('DHT-101'), 'DHT-101');
    expect(RecordUtils.plain('GST'), 'GST');
    expect(RecordUtils.format('clientName', 'KMDA'), 'KMDA');
    expect(RecordUtils.format('disposalType', 'WRITE_OFF'), 'Write off');
  });

  test('a list row shows the fields its module names', () {
    final r = RowInfo({
      'brrNo': 'BRR-1', 'id': 4, 'netPayable': 10.0, 'partyName': 'Konark', 'prDate': '2026-07-01', 'prNo': 'PR-9',
      'requestedAmount': 500.0, 'sourceNo': 'BRR-1', 'workflowStatus': 'Pending_L2',
    }, moduleByKey('payment_request')!);
    expect(r.title, 'PR-9'); // not brrNo, which comes first in the answer
    expect(r.subtitle, 'Konark');
    expect(r.amount, '₹500.00');
    expect(r.status, 'Pending L2');
    expect(r.meta, '01 Jul 2026, BRR-1');
    expect(r.haystack, contains('konark'));
  });

  test('log entries show their running times, as typed on the log sheet', () {
    final r = RowInfo({
      'id': 5, 'logUid': '860005', 'machineryName': 'Excavator', 'partyName': 'Konark', 'runningDate': '2026-12-26',
      'runningStartTime': '22:00', 'runningFinishTime': '01:30', 'workflowStatus': 'Draft',
    }, moduleByKey('log_entry')!);
    expect(r.title, '860005');
    expect(r.meta, '26 Dec 2026, 10:00 PM, 01:30 AM');
    // local times, never shifted like the server's own time stamps
    expect(RecordUtils.format('runningTill', '2026-12-27T01:30'), '27 Dec 2026, 01:30 AM');
    expect(RecordUtils.format('lastEntryTill', '2026-12-26T22:00'), '26 Dec 2026, 10:00 PM');
  });
}
