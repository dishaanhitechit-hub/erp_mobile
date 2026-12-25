import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// "Less motion": pages and drawings appear at once instead of moving. On by
/// itself on phones Android counts as low on memory, until the user decides.
class Motion {
  Motion._();
  static final less = ValueNotifier<bool>(false);
  static const _key = 'less_motion';

  static Future<void> load() async {
    try {
      final own = (await SharedPreferences.getInstance()).getBool(_key);
      less.value = own ?? await const MethodChannel('erp/device').invokeMethod<bool>('lowRam') ?? false;
    } catch (_) {} // not on Android, or a test
  }

  static Future<void> set(bool on) async {
    less.value = on;
    try {
      await (await SharedPreferences.getInstance()).setBool(_key, on);
    } catch (_) {}
  }
}
