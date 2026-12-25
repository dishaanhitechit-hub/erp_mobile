import 'dart:convert';
import 'dart:io';
import 'package:erp_mobile/services/json_worker.dart';
import 'package:erp_mobile/services/offline_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final tmp = Directory.systemTemp.createTempSync('store');
  setUpAll(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => tmp.path));

  final rows = [for (var i = 0; i < 3000; i++) {'id': i, 'name': 'Sand “₹” $i', 'qty': i / 4}];
  Uint8List bytes(Object o) => utf8.encode(jsonEncode(o));

  test('big answers are read by the worker, several at a time, in the right order', () async {
    final a = JsonWorker.decode(bytes({'data': rows})), b = JsonWorker.decode(bytes(rows.take(500).toList())), c = JsonWorker.decode(bytes({'x': 1}));
    expect(((await a) as Map)['data'][2999]['name'], 'Sand “₹” 2999');
    expect((await b as List).length, 500);
    expect(await c, {'x': 1});
    await expectLater(JsonWorker.decode(bytes('x' * 9000).sublist(1)), throwsA(isA<FormatException>()));
  });

  test('an answer kept as it came reads back the same, whole or as a page', () async {
    final store = OfflineStore.instance;
    final body = {'message': 'ok', 'data': rows, 'pagination': {'hasNext': true, 'total': 9}};
    await store.putRaw('list', bytes(body), rows);
    await store.putRaw('page "1"', bytes(body), {'data': rows, 'pagination': body['pagination']}, page: true);
    await store.put('old style', [1, 2]);
    // both are bigger than what is kept in memory, so this reads the files
    final list = await store.get('list'), page = await store.get('page "1"');
    expect((list!.data as List).length, 3000);
    expect(page!.data['pagination']['total'], 9);
    expect((page.data['data'] as List).last['name'], 'Sand “₹” 2999');
    expect((await store.get('old style'))!.data, [1, 2]);
  });
}
