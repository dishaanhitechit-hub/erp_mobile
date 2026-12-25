import 'dart:math' as math;
import 'dart:async';
import 'package:flutter/material.dart';

// The Edox brand: logo, animated loader and the sheet it stands on. Everything
// is drawn from curves traced from the web's edox-wordmark.png, so it is sharp
// at any size and there is no picture to load.

/// Colours of the splash and sign-in page. The same two backgrounds are in
/// android/app/src/main/res/values(-night)/colors.xml, so Android's own splash
/// runs into the app without a visible change.
class BrandSheet {
  final Color bg, ink, teal, line;
  const BrandSheet._(this.bg, this.ink, this.teal, this.line);
  static const light = BrandSheet._(Color(0xFFF4F7F8), Color(0xFF0B0D0E), Color(0xFF0A7C86), Color(0x120A7C86));
  static const dark = BrandSheet._(Color(0xFF0E151A), Color(0xFFFFFFFF), Color(0xFF3CCAD3), Color(0x103CCAD3));
  static BrandSheet of(Brightness b) => b == Brightness.dark ? dark : light;
}

// ── Curves ───────────────────────────────────────────────────────────────────
// In the pixels of the original (1136 x 344). Each contour: start, then cubics.

const _hex = <List<double>>[[90, 30.9, 100.6, 14, 115.9, 5.5, 135.9, 5.5, 135.9, 5.5, 284, 5.5, 284, 5.5, 304, 5.5, 319.3, 14, 329.9, 30.9, 329.9, 30.9, 391.8, 129.4, 391.8, 129.4, 402.4, 146.3, 402.7, 163.5, 392.8, 180.9, 392.8, 180.9, 318.9, 310.4, 318.9, 310.4, 309, 327.8, 294, 336.5, 274, 336.5, 274, 336.5, 124.6, 336.5, 124.6, 336.5, 104.6, 336.5, 89.3, 328, 78.7, 311.1, 78.7, 311.1, 12.4, 205.4, 12.4, 205.4, 1.8, 188.5, 1.8, 171.5, 12.4, 154.6, 12.4, 154.6, 90, 30.9, 90, 30.9]];
const _e = <List<double>>[[154, 238.4, 153.7, 231.3, 157, 212.8, 164, 208.4, 169.3, 205.1, 178, 206.8, 184, 206.8, 198.3, 206.8, 212.7, 206.8, 227, 206.8, 250.9, 206.8, 276.8, 207.5, 290.5, 184, 294.8, 176.7, 302, 162.8, 294, 156, 280.7, 144.7, 201.7, 158.2, 180, 150.9, 180.4, 141.4, 184.9, 121.8, 195, 117.5, 202, 114.6, 211.5, 116.2, 219, 116.2, 235.3, 116.2, 251.7, 116.2, 268, 116.2, 295.4, 116.1, 319.1, 120, 330.7, 90, 332.9, 84.4, 336.3, 78.1, 335.9, 72, 334.9, 55.8, 305.7, 60.4, 295, 60.5, 273, 60.5, 251, 60.4, 229, 60.4, 191.6, 60.5, 153.8, 56.2, 132.4, 94, 126.4, 104.6, 123.1, 116.5, 119.4, 128, 112.6, 148.7, 105.5, 169.3, 98.7, 190, 92.1, 210.2, 74.3, 249.1, 80.8, 269, 84.4, 280.1, 94.2, 288.9, 105, 292.8, 119.1, 297.9, 249.8, 298.2, 264, 293.3, 279.4, 288.1, 295.4, 271.9, 297.3, 255, 297.9, 248.9, 295.1, 243.1, 289, 240.9, 281, 238, 270.4, 239.7, 262, 239.7, 238, 239.7, 214, 239.7, 190, 239.7, 178.4, 239.7, 165, 241.3, 154, 238.4]];
const _d = <List<double>>[[570, 109, 562.8, 108.6, 556.4, 104.3, 549, 101.8, 529.7, 95.5, 508.9, 94, 489, 98.6, 385.9, 122.2, 360.9, 258.6, 455, 312.4, 481.1, 327.4, 514.5, 332.2, 544, 326.2, 550.7, 324.9, 564.5, 318.9, 570, 319, 575.2, 319, 580.1, 324.5, 585, 326.2, 600.2, 331.8, 624.1, 329.1, 634, 315, 636.4, 311.5, 637.9, 307.3, 638.3, 303, 640.1, 285, 638.4, 266.1, 638.4, 248, 638.4, 210.7, 638.4, 173.3, 638.6, 136, 638.8, 112, 638.9, 88, 639.1, 64, 639.2, 52.8, 641, 39.9, 638.1, 29, 636.1, 21.3, 630.2, 15.4, 623, 12.3, 615.6, 9, 607.9, 9.5, 600, 9.7, 569.1, 10.2, 570.5, 34.6, 570.6, 58, 570.7, 74.7, 572.1, 92.6, 570, 109], [571.5, 209, 571.5, 239.9, 547.5, 265, 518, 265, 488.5, 265, 464.5, 239.9, 464.5, 209, 464.5, 178.1, 488.5, 153, 518, 153, 547.5, 153, 571.5, 178.1, 571.5, 209]];
const _o = <List<double>>[[897, 211, 897, 275.3, 841.7, 327.5, 773.5, 327.5, 705.3, 327.5, 650, 275.3, 650, 211, 650, 146.7, 705.3, 94.5, 773.5, 94.5, 841.7, 94.5, 897, 146.7, 897, 211], [825.5, 208, 825.5, 238.4, 801.8, 263, 772.5, 263, 743.2, 263, 719.5, 238.4, 719.5, 208, 719.5, 177.6, 743.2, 153, 772.5, 153, 801.8, 153, 825.5, 177.6, 825.5, 208]];
const _x = <List<double>>[[959, 211, 954.5, 221.2, 944.5, 230.3, 937, 238.8, 922.8, 255, 908.8, 271.4, 895.2, 288, 890.8, 293.4, 883.4, 299.3, 881.2, 306, 878, 316, 886.8, 325.1, 896.2, 327, 904, 328.5, 913, 327.4, 921, 327.4, 926.6, 327.4, 932.5, 328, 938, 327.2, 963.3, 323.6, 983.4, 277.3, 1002, 260.9, 1008.1, 264.8, 1012.4, 272.2, 1017, 278.2, 1028.7, 293.7, 1046.5, 324.4, 1067, 327.1, 1074.5, 328.1, 1082.5, 327.3, 1090, 327.3, 1100.8, 327.3, 1112.8, 329.2, 1122, 322.2, 1127.2, 318.3, 1129.9, 311.3, 1127.7, 305, 1125.5, 298.9, 1118.4, 293, 1114.2, 288, 1099.5, 270.3, 1084.3, 253, 1069, 235.8, 1061.7, 227.6, 1052.7, 219.4, 1047, 209.9, 1050.5, 198.2, 1099.6, 145, 1111, 131.4, 1115.8, 125.7, 1123.9, 119.1, 1126.5, 112, 1127.6, 108.9, 1126.9, 105.8, 1125.2, 103, 1120.2, 94.5, 1107.2, 95.7, 1099, 95.7, 1089.6, 95.8, 1079.3, 94.6, 1070, 96.1, 1041.3, 100.6, 1024.6, 145.8, 1003, 163, 996.4, 158.8, 991.3, 150.4, 986.4, 144, 973.9, 127.7, 958.7, 99.5, 937, 96.1, 930.9, 95.1, 924.2, 95.9, 918, 95.9, 908.2, 95.8, 897.7, 94.6, 889, 100.2, 883.5, 103.7, 879.1, 110.3, 881.4, 117, 883.5, 123.5, 891.6, 130, 896, 135.2, 909.7, 151.2, 923.4, 167.2, 937, 183.4, 944.4, 192.2, 953.7, 200.9, 959, 211]];

Path _path(List<List<double>> contours) {
  final p = Path()..fillType = PathFillType.evenOdd;
  for (final c in contours) {
    p.moveTo(c[0], c[1]);
    for (var i = 2; i < c.length; i += 6) { p.cubicTo(c[i], c[i + 1], c[i + 2], c[i + 3], c[i + 4], c[i + 5]); }
    p.close();
  }
  return p;
}

/// Built once for the whole app.
class _Shapes {
  static final hex = _path(_hex), e = _path(_e), letters = [_path(_d), _path(_o), _path(_x)];
  static const hexBounds = Rect.fromLTRB(5.5, 5.5, 401, 336.5);
  static final teal = Paint()
    ..shader = const LinearGradient(begin: Alignment(-0.85, -1), end: Alignment(0.85, 1), colors: [Color(0xFF1FD3DC), Color(0xFF0B9BA5), Color(0xFF055B64)])
        .createShader(hexBounds);
  static final white = Paint()..color = Colors.white;
  static final shine = Paint()
    ..shader = const LinearGradient(colors: [Color(0x00FFFFFF), Color(0x80FFFFFF), Color(0x00FFFFFF)]).createShader(const Rect.fromLTWH(0, 0, 130, 344));
}

/// The hexagon. [build] 0..1 for the spine and the three bars of the E
/// (record, manage, reconcile); [shine] 0..1 moves the light across.
void _paintMark(Canvas canvas, {List<double>? build, double shine = 0}) {
  canvas.drawPath(_Shapes.hex, _Shapes.teal);
  if (build == null || build.every((v) => v >= 1)) {
    canvas.drawPath(_Shapes.e, _Shapes.white);
  } else {
    final show = Path()
      ..addRect(Rect.fromLTRB(70, 300 - 245 * build[0], 192, 300))
      ..addRect(Rect.fromLTWH(150, 54, 190 * build[1], 74))
      ..addRect(Rect.fromLTWH(150, 140, 155 * build[2], 78))
      ..addRect(Rect.fromLTWH(130, 226, 175 * build[3], 74));
    canvas.save();
    canvas.clipPath(show, doAntiAlias: false);
    canvas.drawPath(_Shapes.e, _Shapes.white);
    canvas.restore();
  }
  if (shine > 0 && shine < 1) {
    canvas.save();
    canvas.clipPath(_Shapes.hex);
    canvas.translate(-190 + 640 * shine, 0);
    canvas.skew(-0.36, 0);
    canvas.drawRect(const Rect.fromLTWH(0, 0, 130, 344), _Shapes.shine);
    canvas.restore();
  }
}

// ── Mark and loader ──────────────────────────────────────────────────────────

class _MarkPainter extends CustomPainter {
  final Animation<double>? t;
  _MarkPainter(this.t) : super(repaint: t);

  /// Grows, holds, folds back. Same rhythm as the web's loader.
  double _cycle(double late) {
    final v = (t!.value - late) % 1.0;
    if (v < 0.3) return Curves.easeInOut.transform(v / 0.3);
    if (v < 0.75) return 1;
    return 1 - Curves.easeInOut.transform((v - 0.75) / 0.25);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 404);
    canvas.translate(2, -4);
    t == null
        ? _paintMark(canvas)
        : _paintMark(canvas, build: [_cycle(0), _cycle(0.067), _cycle(0.133), _cycle(0.2)], shine: (t!.value / 0.55).clamp(0, 1));
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.t != t;
}

/// The Edox hexagon, standing still.
class EdoxMark extends StatelessWidget {
  final double size;
  const EdoxMark({super.key, this.size = 40});

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(size, size * 335 / 404), painter: _MarkPainter(null));
}

/// Shown while something loads: the E builds itself, bar by bar. It waits a
/// moment before it appears, so quick answers do not flash a loader. One
/// animation on its own layer; it stops by itself when it is off screen.
class EdoxLoader extends StatefulWidget {
  final double size;
  final String label;
  const EdoxLoader({super.key, this.size = 46, this.label = 'Loading'});
  @override
  State<EdoxLoader> createState() => _EdoxLoaderState();
}

class _EdoxLoaderState extends State<EdoxLoader> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  Timer? _wait;
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));
    _wait = Timer(const Duration(milliseconds: 160), () {
      if (!mounted) return;
      setState(() => _shown = true);
      if (!MediaQuery.disableAnimationsOf(context)) _c.repeat();
    });
  }

  @override
  void dispose() {
    _wait?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: widget.label,
        child: Center(
          child: AnimatedOpacity(
            opacity: _shown ? 1 : 0,
            duration: const Duration(milliseconds: 160),
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size(widget.size, widget.size * 335 / 404),
                painter: _MarkPainter(_shown && !MediaQuery.disableAnimationsOf(context) ? _c : null),
              ),
            ),
          ),
        ),
      );
}

// ── Logo ─────────────────────────────────────────────────────────────────────

class _LogoPainter extends CustomPainter {
  final Animation<double> t;
  final Color ink;

  /// Width of the hexagon Android's splash ends with, as a share of this logo's
  /// height; 0 when the logo is not taking over from a splash.
  final double from;
  _LogoPainter(this.t, this.ink, this.from) : super(repaint: t);

  double _at(double a, double b, [Curve c = Curves.easeOutCubic]) => c.transform(((t.value - a) / (b - a)).clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 1136, go = _at(0.08, 0.55, Curves.easeInOutCubic);
    canvas.save();
    // the hexagon starts alone in the middle and moves to its place
    final scale = from == 0 ? k : (size.height * from / 396) * (1 - go) + k * go;
    final x = from == 0 ? 203 * k : (size.width / 2) * (1 - go) + 203 * k * go;
    canvas.translate(x, size.height / 2);
    canvas.scale(scale);
    canvas.translate(-203, -171);
    _paintMark(canvas, shine: _at(0.5, 1, Curves.easeInOut));
    canvas.restore();
    canvas.save();
    canvas.scale(k);
    for (final (i, p) in _Shapes.letters.indexed) {
      final v = _at(0.32 + i * 0.09, 0.66 + i * 0.09);
      if (v == 0) continue;
      canvas.save();
      canvas.translate(0, 70 * (1 - v));
      canvas.drawPath(p, Paint()..color = ink.withValues(alpha: v));
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.ink != ink || old.t != t;
}

/// "Edox" as on the web. With [intro] it grows out of the splash screen's mark.
class EdoxLogo extends StatefulWidget {
  final double width;
  final Color ink;
  final bool intro;
  const EdoxLogo({super.key, this.width = 220, required this.ink, this.intro = false});

  /// Width of the mark in res/drawable/splash_mark.xml.
  static const splashMark = 110.0;
  static const introTime = Duration(milliseconds: 1000);

  @override
  State<EdoxLogo> createState() => _EdoxLogoState();
}

class _EdoxLogoState extends State<EdoxLogo> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: EdoxLogo.introTime, value: widget.intro ? 0 : 1);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.value == 0) MediaQuery.disableAnimationsOf(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.width * 344 / 1136;
    return Semantics(
      label: 'Edox',
      image: true,
      child: RepaintBoundary(
        child: CustomPaint(size: Size(widget.width, h), painter: _LogoPainter(_c, widget.ink, widget.intro ? EdoxLogo.splashMark * 396 / 404 / h : 0)),
      ),
    );
  }
}

/// RECORD | MANAGE | RECONCILE
class EdoxTagline extends StatelessWidget {
  final Color color;
  final double size;
  const EdoxTagline({super.key, required this.color, this.size = 11});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: MediaQuery.withNoTextScaling(
          child: Text('RECORD  |  MANAGE  |  RECONCILE', maxLines: 1,
              style: TextStyle(color: color, fontSize: size, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: size * 0.2)),
        ),
      );
}

// ── Projects ─────────────────────────────────────────────────────────────────

/// A project's mark: its whole code over a piece of steelwork, on a rounded
/// square. [index] is the place in the list; it picks the colour and the
/// structure, so projects next to each other share neither.
class ProjectTile extends StatelessWidget {
  final String code;
  final int index;
  const ProjectTile({super.key, required this.code, required this.index});

  static const side = 56.0;

  /// The web list's four, a shade deeper so that small white letters stay readable.
  static const colors = [Color(0xFFB03A2E), Color(0xFF1E7E45), Color(0xFF1F618D), Color(0xFF6C3483)];

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _TilePainter(colors[index % 4], (index + index ~/ 4) % 4),
        child: SizedBox(
          width: side,
          height: side,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(5, 11, 5, 25),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(code.isEmpty ? '–' : code, maxLines: 1,
                  style: const TextStyle(color: Colors.white, fontSize: 15.5, height: 1.2, fontWeight: FontWeight.w700, letterSpacing: 0.2)),
            ),
          ),
        ),
      );
}

class _TilePainter extends CustomPainter {
  final Color color;
  final int structure;
  const _TilePainter(this.color, this.structure);

  static final _shape = RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(14))
      .getOuterPath(const Rect.fromLTWH(0, 0, ProjectTile.side, ProjectTile.side));
  static final _steel = [for (var i = 0; i < 4; i++) _draw(i)]; // drawn once, used by every tile

  static Path _draw(int kind) {
    const l = 8.0, r = ProjectTile.side - 8, t = 35.0, b = 45.0, n = 5, w = (r - l) / n;
    final p = Path()..moveTo(l, b)..lineTo(r, b); // the lower chord
    if (kind == 3) {
      // an arch and its hangers
      double y(double x) => b - 13 * (1 - math.pow((x - ProjectTile.side / 2) / ((r - l) / 2), 2));
      p.moveTo(l, b);
      for (var x = l + 1; x <= r; x += 1) { p.lineTo(x, y(x)); }
      for (var i = 1; i < n + 1; i++) { final x = l + (r - l) / (n + 1) * i; p..moveTo(x, y(x))..lineTo(x, b); }
      return p;
    }
    p..moveTo(l, t)..lineTo(r, t);
    for (var i = 0; i < n; i++) {
      final x = l + w * i;
      switch (kind) {
        case 0: p..moveTo(x, b)..lineTo(x + w / 2, t)..lineTo(x + w, b); // a girder
        case 1: p..moveTo(x, b)..lineTo(x, t)..lineTo(x + w, b); // a braced frame
        default: p..moveTo(x, b)..lineTo(x + w, t)..moveTo(x, t)..lineTo(x + w, b); // cross-bracing
      }
    }
    if (kind != 0) p..moveTo(r, t)..lineTo(r, b);
    if (kind == 2) p..moveTo(l, t)..lineTo(l, b);
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(_shape, Paint()..color = color);
    canvas.drawPath(
        _steel[structure],
        Paint()
          ..color = const Color(0x99FFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_TilePainter o) => o.color != color || o.structure != structure;
}
