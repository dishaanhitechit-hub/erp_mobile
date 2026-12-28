import 'dart:ui' show FrameTiming;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// "Less motion": pages and drawings appear at once instead of moving. On by
/// itself on phones Android counts as low on memory, and on phones that turn
/// out too slow for the movement, until the user decides.
class Motion {
  Motion._();
  static final less = ValueNotifier<bool>(false);
  static const _key = 'less_motion';
  static const _slowKey = 'less_motion_slow_until'; // found slow: a week, then the phone gets another chance

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final own = prefs.getBool(_key);
      if (own != null) {
        _decided = true;
        less.value = own;
        return;
      }
      less.value = (prefs.getInt(_slowKey) ?? 0) > DateTime.now().millisecondsSinceEpoch;
      if (!less.value) less.value = await const MethodChannel('erp/device').invokeMethod<bool>('lowRam') ?? false;
    } catch (_) {} // not on Android, or a test
  }

  static final _watch = SlowPhone();
  @visibleForTesting
  static bool get watching => _watching;
  static bool _watching = false, _decided = false;

  /// Looks at the frames the app draws anyway and turns the movement off on a
  /// phone that cannot keep up. Costs nothing while the screen stands still.
  static void watch() {
    if (_watching || _decided || less.value) return;
    _watching = true;
    WidgetsBinding.instance.addTimingsCallback(_onFrames);
  }

  static void _stop() {
    if (_watching) WidgetsBinding.instance.removeTimingsCallback(_onFrames);
    _watching = false;
  }

  static void _onFrames(List<FrameTiming> frames) {
    if (!frames.any((f) => _watch.add(f.buildDuration + f.rasterDuration))) return;
    _stop();
    less.value = true;
    SharedPreferences.getInstance()
        .then((p) => p.setInt(_slowKey, DateTime.now().add(const Duration(days: 7)).millisecondsSinceEpoch))
        .catchError((_) => false);
  }

  static Future<void> set(bool on) async {
    _stop();
    _decided = true;
    less.value = on;
    try {
      await (await SharedPreferences.getInstance()).setBool(_key, on);
    } catch (_) {}
  }
}

/// Slow = more than half of the last 150 frames took two screen refreshes
/// (33 ms) or longer. The first ones do not count: opening the app is work on
/// every phone.
class SlowPhone {
  static const _skip = 90, _look = 150, _limit = Duration(milliseconds: 33);
  int _seen = 0;
  final _slow = <bool>[];

  /// true once the phone has proved slow.
  bool add(Duration frame) {
    if (++_seen <= _skip) return false;
    _slow.add(frame > _limit);
    if (_slow.length > _look) _slow.removeAt(0);
    return _slow.length == _look && _slow.where((s) => s).length > _look ~/ 2;
  }
}
