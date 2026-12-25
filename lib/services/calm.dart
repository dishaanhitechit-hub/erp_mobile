import 'package:flutter/gestures.dart';

/// Knows when the user last touched the screen, so background work (the
/// offline copy) can keep out of the way of scrolling.
class Calm {
  Calm._();
  static final _since = Stopwatch()..start();
  static bool _on = false;

  static void watch() {
    if (_on) return;
    _on = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute((_) => _since.reset());
  }

  static const _rest = Duration(milliseconds: 1500);

  /// Returns once the screen has been left alone for a moment.
  static Future<void> wait() async {
    while (_on && _since.elapsed < _rest) {
      await Future<void>.delayed(_rest - _since.elapsed + const Duration(milliseconds: 20));
    }
  }
}
