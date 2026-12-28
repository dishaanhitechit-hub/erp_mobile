import 'package:erp_mobile/services/motion.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const quick = Duration(milliseconds: 9), slow = Duration(milliseconds: 45);
  bool feed(SlowPhone p, int n, Duration Function(int i) frame) => [for (var i = 0; i < n; i++) p.add(frame(i))].any((x) => x);

  test('a phone that keeps up is never called slow, also with a hiccup now and then', () {
    expect(feed(SlowPhone(), 2000, (i) => i % 4 == 0 ? slow : quick), isFalse);
  });
  test('opening the app does not count', () {
    final p = SlowPhone();
    expect(feed(p, 90, (_) => slow), isFalse);
    expect(feed(p, 400, (_) => quick), isFalse);
  });
  test('a phone that is slow most of the time is found', () {
    expect(feed(SlowPhone(), 300, (i) => i % 4 == 0 ? quick : slow), isTrue);
  });

  Future<bool> start(Map<String, Object> saved, {bool lowRam = false}) async {
    SharedPreferences.setMockInitialValues(saved);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('erp/device'), (_) async => lowRam);
    Motion.less.value = false;
    await Motion.load();
    return Motion.less.value;
  }

  testWidgets('a phone whose user wants the movement is not measured', (_) async {
    SharedPreferences.setMockInitialValues({'less_motion': false});
    await Motion.load();
    Motion.watch();
    expect(Motion.watching, isFalse);
  });

  test('what the user chose comes first, then what was measured, then the memory', () async {
    final now = DateTime.now().millisecondsSinceEpoch;
    expect(await start({}), isFalse);
    expect(await start({}, lowRam: true), isTrue);
    expect(await start({'less_motion_slow_until': now + 60000}), isTrue);
    expect(await start({'less_motion_slow_until': now - 60000}), isFalse); // a week later: another chance
    expect(await start({'less_motion': false, 'less_motion_slow_until': now + 60000}, lowRam: true), isFalse);
    expect(await start({'less_motion': true}), isTrue);
  });
}
