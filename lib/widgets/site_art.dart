import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointMode;
import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'bridge_art.dart';

/// The drawing on Home. Each theme preset has its own: a bridge, a viaduct, a
/// dam, power lines over hills, an arch, a tower under its crane, a skyline.
/// All of them are thin straight lines in three draw calls, like the bridge.
class SiteArt extends StatefulWidget {
  const SiteArt({super.key});
  @override
  State<SiteArt> createState() => _SiteArtState();
}

class _SiteArtState extends State<SiteArt> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  ArtStyle? _drawn;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _draw();
  }

  /// Draws itself when it first shows and again when another preset is chosen.
  void _draw() {
    final a = AppColors.palette.art;
    if (a == _drawn || a == ArtStyle.bridge) return;
    _drawn = a;
    MediaQuery.disableAnimationsOf(context) ? _c.value = 1 : _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = AppColors.palette.art;
    if (a == ArtStyle.bridge) return const Hero(tag: 'bridge', flightShuttleBuilder: bridgeFlight, child: BridgeArt());
    if (a != _drawn) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _draw(); });
    return RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _SitePainter(a, _c, AppColors.palette.accent)));
  }
}

class _SitePainter extends CustomPainter {
  final ArtStyle art;
  final Animation<double> t;
  final Color lamp;
  _SitePainter(this.art, this.t, this.lamp) : super(repaint: t);

  final _thin = <double>[], _mid = <double>[], _bold = <double>[], _lit = <double>[];

  static void _curve(List<double> to, Offset Function(double) f, int n, [double upTo = 1]) {
    var a = f(0);
    for (var i = 1; i <= n; i++) {
      final b = f(upTo * i / n);
      to.addAll([a.dx, a.dy, b.dx, b.dy]);
      a = b;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final l in [_thin, _mid, _bold, _lit]) { l.clear(); }
    final p = Curves.easeInOutCubic.transform(t.value);
    if (p == 0) return;
    switch (art) {
      case ArtStyle.viaduct: _viaduct(size.width, size.height, p);
      case ArtStyle.dam: _dam(size.width, size.height, p);
      case ArtStyle.hills: _hills(size.width, size.height, p);
      case ArtStyle.arch: _arch(size.width, size.height, p);
      case ArtStyle.tower: _tower(size.width, size.height, p);
      case ArtStyle.skyline: _skyline(size.width, size.height, p);
      case ArtStyle.bridge: break;
    }
    void lines(List<double> l, double width, Color c) {
      if (l.isNotEmpty) canvas.drawRawPoints(PointMode.lines, Float32List.fromList(l), Paint()..color = c..strokeWidth = width..strokeCap = StrokeCap.round);
    }
    lines(_thin, 0.7, const Color(0x5CFFFFFF));
    lines(_mid, 1, const Color(0x82FFFFFF));
    lines(_bold, 1.6, const Color(0xB9FFFFFF));
    lines(_lit, 2, lamp.withValues(alpha: 0.9 * ((p - 0.6) / 0.4).clamp(0, 1)));
  }

  /// Brick arches with a train crossing.
  void _viaduct(double w, double h, double p) {
    final top = h * 0.42, end = w * p, span = w / 7;
    _bold.addAll([0, top, end, top]);
    _mid.addAll([0, top + 5, end, top + 5]);
    for (var i = 0; i < 7; i++) {
      final x = i * span;
      if (x > end) break;
      _bold.addAll([x + 5, h, x + 5, top + 34, x - 5, h, x - 5, top + 34]);
      _curve(_bold, (v) => Offset(x + 5 + (span - 10) * v, top + 34 - math.sin(math.pi * v) * 22), 12);
      _curve(_thin, (v) => Offset(x + 1 + (span - 2) * v, top + 31 - math.sin(math.pi * v) * 23), 12);
      for (var y = top + 42; y < h; y += 8) { _thin.addAll([x - 5, y, x + 5, y]); }
    }
    final nose = -60 + w * 0.72 * p;
    for (var c = 0; c < 3; c++) {
      final x = nose - c * 50;
      _mid.addAll([x, top - 3, x + 46, top - 3, x, top - 17, x + (c == 0 ? 38 : 46), top - 17, x, top - 3, x, top - 17, x + 46, top - 3, x + (c == 0 ? 38 : 46), top - 17]);
      for (var k = 0; k < 4; k++) { _thin.addAll([x + 5 + k * 9, top - 12, x + 10 + k * 9, top - 12]); }
    }
  }

  /// A dam between two banks, water held behind it and falling through the gates.
  void _dam(double w, double h, double p) {
    final crest = h * 0.3, l = w * 0.16, r = w * 0.84, x1 = l + (r - l) * p;
    _bold.addAll([l, crest, x1, crest, 0, crest - 14, l, crest, l, crest, l + 26, h]);
    _mid.addAll([l, crest + 6, x1, crest + 6]);
    if (p > 0.95) _bold.addAll([r, crest, w, crest - 14, r, crest, r - 26, h]);
    for (var i = 0; i < 9; i++) {
      final x = l + 22 + (r - l - 44) * i / 8;
      if (x > x1) break;
      _bold.addAll([x, crest - 9, x, h * 0.62]);
      if (i < 8) {
        final s = (r - l - 44) / 8;
        for (var k = 1; k < 4; k++) { _thin.addAll([x + s * k / 4, crest + 14 + k % 2 * 5, x + s * k / 4, h * 0.62 + 12 * (k % 2)]); }
        _mid.addAll([x, crest + 13, x + s, crest + 13]);
      }
    }
    for (var i = 0; i < 4; i++) {
      final y = h * 0.74 + i * 7;
      _curve(_thin, (v) => Offset(l + 30 + (r - l - 60) * v, y + math.sin(v * 22 + i * 1.7) * 1.8), 34, p);
    }
  }

  /// Transmission towers over the hills.
  void _hills(double w, double h, double p) {
    double g(double v) => h * 0.8 - math.sin(v * 5.2 + 0.4) * h * 0.13 - math.sin(v * 11) * h * 0.04;
    _curve(_bold, (v) => Offset(w * v, g(v)), 48, p);
    _curve(_thin, (v) => Offset(w * v, h * 0.9 - math.sin(v * 4 + 2) * h * 0.08), 36, p);
    _curve(_thin, (v) => Offset(w * v, h * 0.62 - math.sin(v * 7 + 3) * h * 0.1), 36, p);
    const at = [0.1, 0.38, 0.66, 0.94];
    Offset head(int i, double side) => Offset(w * at[i] + side * 13, g(at[i]) - h * 0.56);
    for (var i = 0; i < 4; i++) {
      if (at[i] > p + 0.02) break;
      final x = w * at[i], y = g(at[i]), t = y - h * 0.68;
      _mid.addAll([x - 9, y, x - 1.5, t, x + 9, y, x + 1.5, t]);
      for (var k = 0; k < 5; k++) {
        final a = 9 - k * 1.5, b = 9 - (k + 1) * 1.5, ya = y - (y - t) * k / 5, yb = y - (y - t) * (k + 1) / 5;
        _thin.addAll([x - a, ya, x + b, yb, x + a, ya, x - b, yb]);
      }
      _mid.addAll([x - 13, y - h * 0.56, x + 13, y - h * 0.56, x - 9, y - h * 0.44, x + 9, y - h * 0.44]);
      if (i < 3 && at[i + 1] <= p + 0.02) {
        for (final s in const [-1.0, 1.0]) {
          final a = head(i, s), b = head(i + 1, s);
          _curve(_thin, (v) => Offset(a.dx + (b.dx - a.dx) * v, a.dy + (b.dy - a.dy) * v + math.sin(math.pi * v) * 11), 12);
        }
      }
    }
  }

  /// A steel arch carrying its deck on hangers.
  void _arch(double w, double h, double p) {
    final deck = h * 0.72, l = w * 0.12, r = w * 0.88;
    Offset rib(double v, double lift) => Offset(l + (r - l) * v, deck - math.sin(math.pi * v) * (h * 0.62 - lift));
    for (final flip in const [false, true]) {
      _curve(_bold, (v) => rib(flip ? 1 - v : v, 0), 26, p / 2);
      _curve(_mid, (v) => rib(flip ? 1 - v : v, 9), 26, p / 2);
    }
    for (var i = 1; i < 18; i++) {
      final v = i / 18;
      if (math.min(v, 1 - v) > p / 2) continue;
      final a = rib(v, 9);
      _thin.addAll([a.dx, a.dy, a.dx, deck]);
      final b = rib(v, 0), c = rib((i + 1) / 18, 9);
      if (i < 17 && math.min(v, 1 - v) < p / 2 - 0.05) _thin.addAll([b.dx, b.dy, c.dx, c.dy]);
    }
    _bold.addAll([w / 2 - w / 2 * p, deck, w / 2 + w / 2 * p, deck]);
    _mid.addAll([w / 2 - w / 2 * p, deck + 5, w / 2 + w / 2 * p, deck + 5]);
    for (final x in [l, r]) { _bold.addAll([x - 6, h, x - 4, deck + 5, x + 6, h, x + 4, deck + 5]); }
    for (var i = 0; i < 3; i++) { _thin.addAll([w * (0.2 + i * 0.09), h * 0.88 + i * 4, w * (0.62 + i * 0.07), h * 0.88 + i * 4]); }
  }

  /// A building going up floor by floor, with its tower crane.
  void _tower(double w, double h, double p) {
    final mast = w * 0.62, jib = h * 0.1, floors = (8 * p).floor(), fh = h * 0.078;
    for (final (x0, x1, n) in [(w * 0.2, w * 0.4, 8), (w * 0.42, w * 0.55, 5), (w * 0.72, w * 0.9, 6)]) {
      final up = math.min(n, floors);
      for (var i = 0; i <= up; i++) { (i == up ? _mid : _bold).addAll([x0, h - i * fh, x1, h - i * fh]); }
      for (var c = 0; c <= 5; c++) {
        final x = x0 + (x1 - x0) * c / 5;
        _thin.addAll([x, h, x, h - up * fh - (up == n ? 0 : 5)]);
      }
    }
    final top = h - (h - jib) * p;
    _bold.addAll([mast - 4, h, mast - 4, top, mast + 4, h, mast + 4, top]);
    for (var y = h; y - 8 > top; y -= 8) { _thin.addAll([mast - 4, y, mast + 4, y - 8]); }
    if (p > 0.6) {
      final v = (p - 0.6) / 0.4, reach = w * 0.42 * v, back = w * 0.14 * v;
      _bold.addAll([mast + back, jib, mast - reach, jib]);
      _mid.addAll([mast, jib - 12, mast - reach * 0.8, jib, mast, jib - 12, mast + back, jib, mast, jib, mast, jib - 12]);
      for (var x = 0.0; x + 8 < reach; x += 8) { _thin.addAll([mast - x, jib + 5, mast - x - 4, jib, mast - x - 4, jib, mast - x - 8, jib + 5]); }
      _mid.addAll([mast - reach, jib + 5, mast, jib + 5, mast + back - 9, jib + 3, mast + back - 1, jib + 3]);
      final hook = mast - reach * 0.72;
      _thin.addAll([hook, jib + 5, hook, h * 0.24]);
      _bold.addAll([hook - 7, h * 0.24, hook + 7, h * 0.24]);
    }
    _mid.addAll([0, h - 0.5, w, h - 0.5]);
  }

  /// A city at night, windows lit in the preset's own colour.
  void _skyline(double w, double h, double p) {
    const tall = [0.34, 0.55, 0.42, 0.78, 0.5, 0.66, 0.9, 0.58, 0.38, 0.72, 0.48, 0.3];
    final bw = w / tall.length;
    for (final (i, k) in tall.indexed) {
      final x = i * bw + 2, r = x + bw - 4, top = h - (h * 0.92 * k) * ((p * 1.6 - i * 0.05).clamp(0, 1));
      _bold.addAll([x, h, x, top, x, top, r, top, r, top, r, h]);
      if (k > 0.7) _mid.addAll([(x + r) / 2, top, (x + r) / 2, top - 9]);
      for (var y = top + 8, row = 0; y < h - 4; y += 9, row++) {
        for (var c = 0; c < 3; c++) {
          final wx = x + (r - x) * (0.22 + c * 0.28);
          ((i * 7 + row * 5 + c * 3) % 4 == 0 ? _lit : _thin).addAll([wx - 2, y, wx + 2, y]);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_SitePainter old) => old.art != art || old.lamp != lamp;
}
