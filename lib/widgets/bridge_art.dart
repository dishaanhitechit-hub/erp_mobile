import 'dart:ui' show PointMode;
import 'dart:typed_data';
import 'package:flutter/material.dart';

/// A cable-stayed bridge drawn in thin lines, like a site drawing. Plain line
/// segments in three draw calls, no images: it costs next to nothing to paint,
/// and nothing at all once it stands still.
class BridgePainter extends CustomPainter {
  /// How far the deck is built out from each tower, 0..1.
  final double left, right;

  /// 0 = a gap with a crane on either side, 1 = the span is closed.
  final double join;

  /// Where the light on the deck is, 0..1 across the page; null = none.
  final double? light;
  final Color color;
  const BridgePainter({this.left = 1, this.right = 1, this.join = 1, this.light, this.color = Colors.white});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, deck = h * 0.74;
    final thin = <double>[], mid = <double>[], bold = <double>[];
    for (final (x, side, built) in [(w * 0.24, 1.0, left), (w * 0.76, -1.0, right)]) {
      final top = h * 0.06, reach = w * 0.235 * built;
      // tower: two legs that meet at the top, and its cross beams
      bold.addAll([x - 5, h, x - 1.5, top, x + 5, h, x + 1.5, top]);
      mid.addAll([x - 4, deck + 7, x + 4, deck + 7, x - 2.6, h * 0.4, x + 2.6, h * 0.4]);
      // deck: road and lower chord with its bracing
      final inner = reach + w * 0.025 * join; // towards the middle
      bold.addAll([x - side * reach, deck, x + side * inner, deck]);
      mid.addAll([x - side * reach, deck + 5, x + side * inner, deck + 5]);
      for (var d = 0.0; d + 7 <= reach; d += 7) {
        for (final s in const [1, -1]) {
          thin.addAll([x + s * d, deck, x + s * (d + 3.5), deck + 5, x + s * (d + 3.5), deck + 5, x + s * (d + 7), deck]);
        }
      }
      // stay cables
      for (var i = 1; i <= 9; i++) {
        final d = w * 0.235 * i / 9;
        if (d > reach + 0.5) break;
        final y = top + 3 + (9 - i) * h * 0.032;
        thin.addAll([x, y, x + d, deck, x, y, x - d, deck]);
      }
      // the lifting crane on the free end, until the span is closed
      if (join < 1) {
        final e = x + side * inner, up = 11 * (1 - join);
        mid.addAll([e, deck, e, deck - up, e, deck - up, e + side * 9 * (1 - join), deck - up, e, deck - up * 0.55, e - side * 6, deck]);
        thin.addAll([e + side * 8 * (1 - join), deck - up, e + side * 8 * (1 - join), deck - up * 0.3]);
      }
    }
    // water
    for (var i = 0; i < 3; i++) {
      final y = h * 0.9 + i * 4.0, a = w * (0.06 + 0.13 * i);
      thin.addAll([a, y, a + w * 0.22, y, w - a - w * 0.3, y, w - a - w * 0.08, y]);
    }
    void lines(List<double> p, double width, int alpha) => canvas.drawRawPoints(
        PointMode.lines, Float32List.fromList(p), Paint()..color = color.withAlpha(alpha)..strokeWidth = width..strokeCap = StrokeCap.round);
    lines(thin, 0.7, 92);
    lines(mid, 1, 130);
    lines(bold, 1.6, 185);
    if (light case final l?) {
      final x = w * l;
      canvas.drawLine(Offset(x - 26, deck), Offset(x + 26, deck), Paint()..color = color.withAlpha(90)..strokeWidth = 3..strokeCap = StrokeCap.round);
      canvas.drawLine(Offset(x - 10, deck), Offset(x + 10, deck), Paint()..color = color..strokeWidth = 3.4..strokeCap = StrokeCap.round);
    }
  }

  @override
  bool shouldRepaint(BridgePainter old) =>
      old.left != left || old.right != right || old.join != join || old.light != light || old.color != color;
}

/// The bridge on Home. Builds itself and closes once per start.
class BridgeArt extends StatefulWidget {
  const BridgeArt({super.key});

  /// It was already finished on the sign-in page: Home shows it complete.
  static void finished() => _BridgeArtState._shown = true;

  @override
  State<BridgeArt> createState() => _BridgeArtState();
}

class _BridgeArtState extends State<BridgeArt> with SingleTickerProviderStateMixin {
  static bool _shown = false; // once per start, not at every rebuild of Home
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300), value: _shown ? 1 : 0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_shown) return;
    _shown = true;
    MediaQuery.disableAnimationsOf(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) {
            final built = Curves.easeInOutCubic.transform((_c.value / 0.8).clamp(0, 1));
            return CustomPaint(size: Size.infinite, painter: BridgePainter(left: built, right: built, join: ((_c.value - 0.8) / 0.2).clamp(0, 1)));
          },
        ),
      );
}

/// The sign-in page's bridge travelling to its place on Home.
Widget bridgeFlight(BuildContext _, Animation<double> a, HeroFlightDirection __, BuildContext from, BuildContext to) => AnimatedBuilder(
      animation: a,
      builder: (_, __) => CustomPaint(size: Size.infinite, painter: BridgePainter(color: Color.lerp(signInInk, Colors.white, a.value)!)),
    );

/// Line colour the flight starts from; set by the sign-in page.
Color signInInk = Colors.white;

/// A number that counts up to its value the first time, then to each new one.
class CountUp extends StatelessWidget {
  final num value;
  final TextStyle? style;
  const CountUp(this.value, {super.key, this.style});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.toDouble()),
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 550),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => Text('${v.round()}', maxLines: 1, style: style),
      );
}
