import 'package:erp_mobile/services/offline_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The outbox must never lose what the user did offline.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Outbox box;
  final results = <String, Object>{}; // item label → what the fake server does
  final sentOrder = <String>[];

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    box = Outbox.instance;
    await box.load();
    await box.clear();
    results.clear();
    sentOrder.clear();
    box.sender = (item) async {
      sentOrder.add(item.label);
      final r = results[item.label];
      if (r != null) throw r;
    };
  });

  Future<void> addAll(List<String> labels) async {
    for (final l in labels) {
      await box.add('POST', '/x', {'content': l}, label: l);
    }
  }

  test('accepted items are removed', () async {
    await addAll(['a', 'b']);
    await box.flush(force: true);
    expect(box.items, isEmpty);
    expect(sentOrder, ['a', 'b']);
  });

  test('refused item is kept with its reason; the rest are still sent', () async {
    await addAll(['a', 'bad', 'c']);
    results['bad'] = const RejectedException('Chat was deleted');
    await box.flush(force: true);
    expect(box.items.map((i) => i.label), ['bad']);
    expect(box.failedItems.single.failedReason, 'Chat was deleted');
    expect(box.waiting, isEmpty);
  });

  test('server error keeps the item and everything after it, in order', () async {
    await addAll(['a', 'busy', 'c']);
    results['busy'] = const RetryLaterException('Server error');
    await box.flush(force: true);
    expect(box.items.map((i) => i.label), ['busy', 'c']);
    expect(box.failedItems, isEmpty);
    expect(box.items.first.attempts, 1);
  });

  test('after a server error, automatic sending waits; a forced retry does not', () async {
    await addAll(['busy']);
    results['busy'] = const RetryLaterException('Server error');
    await box.flush(force: true);
    sentOrder.clear();
    await box.flush(); // within the pause → nothing sent
    expect(sentOrder, isEmpty);
    results.remove('busy');
    await box.flush(force: true);
    expect(box.items, isEmpty);
  });

  test('offline stops sending and keeps everything', () async {
    await addAll(['a', 'b']);
    results['a'] = const OfflineException();
    await box.flush(force: true);
    expect(box.items.map((i) => i.label), ['a', 'b']);
    expect(sentOrder, ['a']);
  });

  test('retry sends a failed item again; discard deletes it', () async {
    await addAll(['x', 'y']);
    results['x'] = const RejectedException('No permission');
    results['y'] = const RejectedException('No permission');
    await box.flush(force: true);
    expect(box.failedItems.length, 2);
    results.clear();
    await box.retry(box.items.firstWhere((i) => i.label == 'x'));
    expect(box.items.map((i) => i.label), ['y']);
    await box.discard(box.items.single);
    expect(box.items, isEmpty);
  });

  test('failed state survives an app restart (saved to disk)', () async {
    await addAll(['bad']);
    results['bad'] = const RejectedException('Record locked');
    await box.flush(force: true);
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('outbox_v1')!;
    expect(raw, contains('Record locked'));
  });

  test('unexpected error is kept visible, not dropped', () async {
    await addAll(['weird']);
    results['weird'] = StateError('bug');
    await box.flush(force: true);
    expect(box.failedItems.single.label, 'weird');
  });
}
