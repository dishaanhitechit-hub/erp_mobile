import 'package:flutter/material.dart';
import '../services/record_utils.dart';
import '../theme/app_theme.dart';
import 'flow_icons.dart';

/// One event of a record's life.
class TimelineEntry {
  final String title;
  final String? by, note;
  final DateTime? at;
  final FlowKind kind;
  final bool done;

  /// Approval level, shown in the mark of a step that is still to come.
  final int? level;
  const TimelineEntry(this.title, {required this.kind, this.by, this.at, this.note, this.done = true, this.level});
}

/// "4 h 20 min", "3 days".
String spanText(Duration d) {
  final m = d.abs().inMinutes;
  if (m < 1) return 'under a minute';
  if (m < 60) return '$m min';
  if (m < 24 * 60) return m % 60 == 0 ? '${m ~/ 60} h' : '${m ~/ 60} h ${m % 60} min';
  final days = m ~/ (24 * 60), h = (m % (24 * 60)) ~/ 60;
  return '$days day${days == 1 ? '' : 's'}${days < 4 && h > 0 ? ' $h h' : ''}';
}

/// History drawn to scale: the longer a step took, the longer the line to it,
/// so a document that sat on a desk shows at a glance. What is still to come
/// is dashed, and the step it waits at counts the time so far.
///
/// Icons and colours are the web's. The line draws itself once, and a final
/// approval ends with its tick being drawn; only the gutter repaints for it.
class Timeline extends StatefulWidget {
  final List<TimelineEntry> entries;
  const Timeline(this.entries, {super.key});
  @override
  State<Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<Timeline> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: Duration(milliseconds: 320 + 70 * widget.entries.length.clamp(0, 8)));
  }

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

  static const _slow = Duration(days: 2);

  @override
  Widget build(BuildContext context) {
    final list = widget.entries;
    final waiting = list.indexWhere((e) => !e.done);
    DateTime? before;
    final rows = <Widget>[];
    for (final (i, e) in list.indexed) {
      final since = i == 0 ? null : before;
      final now = i == waiting; // the desk it lies on
      final gap = since == null ? null : e.at != null ? e.at!.difference(since).abs() : now ? DateTime.now().difference(since).abs() : null;
      rows.add(_Row(
        entry: e, gap: gap, slow: gap != null && gap > _slow, waitingHere: now, first: i == 0, last: i == list.length - 1,
        nextDone: i + 1 < list.length && list[i + 1].done, nextWaiting: i + 1 == waiting,
        t: _c, from: i / list.length, to: (i + 1) / list.length,
      ));
      before = e.at ?? before;
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

class _Row extends StatelessWidget {
  final TimelineEntry entry;
  final Duration? gap;
  final bool slow, waitingHere, first, last, nextDone, nextWaiting;
  final Animation<double> t;
  final double from, to;
  const _Row({required this.entry, required this.gap, required this.slow, required this.waitingHere, required this.first, required this.last, required this.nextDone, required this.nextWaiting, required this.t, required this.from, required this.to});

  /// Line above this step, to scale but never absurd: minutes 14, a day 34, a month 54.
  double get _lead {
    if (first) return 0;
    if (gap == null) return 16;
    var v = gap!.inMinutes / 30, n = 0.0;
    while (v > 1 && n < 11) { v /= 2; n++; }
    return 16 + n * 3.6;
  }

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final lead = _lead;
    return CustomPaint(
      painter: _Gutter(
        t: t, from: from, to: to, lead: lead, last: last,
        kind: waitingHere ? FlowKind.waiting : e.kind, done: e.done, waiting: waitingHere, level: e.level,
        line: e.done ? AppColors.success : waitingHere ? AppColors.warning : AppColors.textMuted,
        below: nextDone ? AppColors.success : nextWaiting ? AppColors.warning : AppColors.textMuted, belowDone: nextDone,
        amber: AppColors.warning, muted: AppColors.textMuted,
      ),
      child: Padding(
        padding: EdgeInsets.only(left: 44, top: lead, bottom: 4),
        child: Stack(clipBehavior: Clip.none, children: [
          if (gap != null)
            Positioned(
              left: 0, top: -lead + (lead - 15) / 2,
              child: Text(waitingHere ? 'waiting ${spanText(gap!)}' : spanText(gap!),
                  style: AppText.meta.copyWith(fontSize: 11.5, height: 1.2, color: slow ? AppColors.warning : AppColors.textMuted, fontWeight: slow ? FontWeight.w600 : null)),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 3, bottom: 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Expanded(child: Text(e.title, style: AppText.title.copyWith(fontSize: 14.5, color: e.done || waitingHere ? null : AppColors.textSecondary))),
                if (e.at != null) Text(_time(e.at!), style: AppText.meta),
              ]),
              if (e.by != null || e.at != null)
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Row(children: [
                    Expanded(child: Text(e.by ?? '', style: AppText.sub)),
                    if (e.at != null) Text(RecordUtils.dayOf(e.at!), style: AppText.meta),
                  ]),
                ),
              if (e.note != null) Padding(padding: const EdgeInsets.only(top: 5), child: Text('“${e.note}”', style: AppText.body.copyWith(color: AppColors.textSecondary, fontStyle: FontStyle.italic))),
            ]),
          ),
        ]),
      ),
    );
  }

  static String _time(DateTime d) => d.hour + d.minute == 0 ? '' : RecordUtils.clock(d);
}

class _Gutter extends CustomPainter {
  final Animation<double> t;
  final double from, to, lead;
  final bool last, done, waiting, belowDone;
  final FlowKind kind;
  final int? level;
  final Color line, below, amber, muted;
  _Gutter({required this.t, required this.from, required this.to, required this.lead, required this.last, required this.kind, required this.done, required this.waiting, required this.level,
      required this.line, required this.below, required this.belowDone, required this.amber, required this.muted}) : super(repaint: t);

  static const _x = 15.0, _r = 14.0;

  static void _rule(Canvas canvas, double from, double to, Color c, bool solid) {
    if (to <= from) return;
    final pen = Paint()..color = c.withValues(alpha: 0.55)..strokeWidth = 2;
    if (solid) return canvas.drawLine(Offset(_x, from), Offset(_x, to), pen);
    for (var y = from; y < to; y += 6) { canvas.drawLine(Offset(_x, y), Offset(_x, (y + 3).clamp(from, to)), pen); }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final v = ((t.value - from) / (to - from)).clamp(0.0, 1.0);
    if (v == 0) return;
    final cy = lead + _r + 1;
    if (lead > 0) _rule(canvas, 0, (cy - _r - 4) * v, line, done);
    if (v == 1 && !last) _rule(canvas, cy + _r + 4, size.height, below, belowDone);
    final grow = Curves.easeOutCubic.transform(((v - 0.4) / 0.6).clamp(0.0, 1.0));
    if (grow <= 0) return;
    canvas.save();
    canvas.translate(_x, cy);
    final fin = kind == FlowKind.finalApproved && done;
    if (fin && v < 1) {
      // one ring runs outwards as the tick is drawn
      canvas.drawCircle(Offset.zero, _r + 8 * grow, Paint()..color = kind.color.withValues(alpha: 0.35 * (1 - grow))..style = PaintingStyle.stroke..strokeWidth = 2);
    }
    canvas.scale(0.6 + 0.4 * grow);
    if (done) {
      canvas.drawCircle(Offset.zero, _r, Paint()..color = kind.color);
      _icon(canvas, Colors.white, fin ? 18 : 16, fin ? grow : 1);
    } else {
      final c = waiting ? amber : muted;
      canvas.drawCircle(Offset.zero, _r - 1, Paint()..color = c.withValues(alpha: waiting ? 1 : 0.6)..style = PaintingStyle.stroke..strokeWidth = 1.8);
      if (waiting || level == null) {
        _icon(canvas, c, 15, 1, hands: true);
      } else {
        final p = TextPainter(textDirection: TextDirection.ltr, text: TextSpan(text: '$level', style: TextStyle(color: muted, fontSize: 13, height: 1, fontWeight: FontWeight.w600)))..layout();
        p.paint(canvas, Offset(-p.width / 2, -p.height / 2));
        p.dispose();
      }
    }
    canvas.restore();
  }

  void _icon(Canvas canvas, Color c, double size, double drawn, {bool hands = false}) {
    var path = hands ? _hands : kind.path;
    if (drawn < 1) {
      final whole = Path();
      for (final m in path.computeMetrics()) { whole.addPath(m.extractPath(0, m.length * drawn), Offset.zero); }
      path = whole;
    }
    canvas.save();
    canvas.scale(size / 24);
    canvas.translate(-12, -12);
    canvas.drawPath(path, Paint()..color = c..style = PaintingStyle.stroke..strokeWidth = kind == FlowKind.finalApproved ? 3.4 : 2.3..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
    canvas.restore();
  }

  /// A clock: the ring round the mark is its face.
  static final _hands = svgPath('M12 4.5V12l4.5 3');

  @override
  bool shouldRepaint(_Gutter o) =>
      o.kind != kind || o.done != done || o.waiting != waiting || o.lead != lead || o.line != line || o.below != below || o.muted != muted || o.amber != amber || o.level != level;
}
