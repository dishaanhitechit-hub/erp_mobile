import 'package:flutter/material.dart';
import '../../config/guide_content.dart';
import '../../services/mis_api.dart';
import '../../services/offline_store.dart';
import '../../theme/app_theme.dart';
import '../../widgets/guide_widgets.dart';
import '../../widgets/pp_widgets.dart';
import 'mis_common.dart';

/// My performance score (same numbers as the web My Profile → My Performance).
class MyPerformanceScreen extends StatefulWidget {
  const MyPerformanceScreen({super.key});
  @override
  State<MyPerformanceScreen> createState() => _MyPerformanceScreenState();
}

class _MyPerformanceScreenState extends State<MyPerformanceScreen> {
  String _period = 'month';
  Map<String, dynamic>? _row;
  String? _error;
  bool _loading = true;

  static const _tips = {
    'onTime': 'Finish tasks and hand-offs by their due date — or ask to move the date before it passes.',
    'quality': 'Check work before marking Done or handing off; reopened tasks and sent-back steps lower this.',
    'throughput': 'Close small items as you finish them so completed work is counted.',
    'timeEfficiency': 'Give realistic estimates, press Start when you begin and Pause when you stop — over 10 % above the estimate lowers this.',
    'sprintCommitment': 'Commit only to the story points you can finish in the sprint, and move your PBIs to Done before the sprint closes.',
    'backlog': 'Clear or re-plan anything already past its due date.',
    'pickup': 'Press Start on follow-ups soon after they reach you.',
    'appraisal': 'Talk to your manager about goals for the next review.',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = await MisApi.instance.myScore(period: _period);
      if (mounted) setState(() => _row = r);
    } catch (e) {
      if (mounted) setState(() => _error = NetworkStatus.instance.online ? '$e' : GuideContent.offline);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _row;
    final parts = <MapEntry<String, Map>>[
      for (final e in ((r?['components'] as Map?) ?? const {}).entries) MapEntry('${e.key}', e.value as Map),
    ]..sort((a, b) => ((b.value['weight'] ?? 0) as num).compareTo((a.value['weight'] ?? 0) as num));
    final weak = parts.where((p) => p.value['score'] != null && (p.value['score'] as num) < 80).toList()
      ..sort((a, b) => ((a.value['score'] as num) * (a.value['weight'] as num)).compareTo((b.value['score'] as num) * (b.value['weight'] as num)));
    final ded = (r?['deduction'] as Map?)?['points'] ?? 0;

    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: const PPAppBar(title: 'My Performance', subtitle: 'Worked out from your work', actions: [
        GuideHelpButton(screen: 'performance', topic: GuideContent.performance, title: 'My Performance'),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(12), children: [
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'month', label: Text('This month')), ButtonSegment(value: 'week', label: Text('This week'))],
            selected: {_period},
            onSelectionChanged: (s) { setState(() => _period = s.first); _load(); },
          ),
          const GuideTourCard(screen: 'performance', topic: GuideContent.performance),
          const SizedBox(height: 12),
          if (_error != null)
            LoadError(_error!, onRetry: _load)
          else if (r == null || (_loading && r.isEmpty))
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else ...[
            Opacity(
              opacity: _loading ? 0.6 : 1,
              child: SectionCard(
                title: 'Performance score · ${r['periodLabel'] ?? ''}',
                margin: EdgeInsets.zero,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(r['score'] == null ? '—' : (r['score'] as num).toStringAsFixed(0),
                        style: TextStyle(color: gradeColor(r['grade']), fontSize: 44, fontWeight: FontWeight.w800, height: 1)),
                    Text(' /100', style: TextStyle(color: AppColors.textMuted, fontSize: 16, fontWeight: FontWeight.w600)),
                    const Spacer(),
                    Pill('${r['grade']}', gradeColor(r['grade'])),
                  ]),
                  if (r['lowData'] == true)
                    Padding(padding: const EdgeInsets.only(top: 6),
                        child: Text('Little data this period', style: TextStyle(color: statusColor('On Hold'), fontSize: 12))),
                  const SizedBox(height: 12),
                  _Trend(points: [for (final t in (r['trend'] as List? ?? const [])) Map<String, dynamic>.from(t as Map)]),
                  const SizedBox(height: 14),
                  Text('HOW IT IS WORKED OUT', style: TextStyle(color: AppColors.textMuted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.6)),
                  const SizedBox(height: 6),
                  for (final p in parts)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text('${p.value['label']} · ${p.value['weight']}%',
                              style: TextStyle(color: AppColors.textPrimary, fontSize: 13.5))),
                          ScoreBar(p.value['score'] as num?),
                        ]),
                        Text('${p.value['detail']}', style: TextStyle(color: AppColors.textMuted, fontSize: 11.5)),
                      ]),
                    ),
                  if (ded is num && ded > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('−$ded points for open discipline case(s)', style: TextStyle(color: statusColor('Rejected'), fontWeight: FontWeight.w600)),
                    ),
                  const SizedBox(height: 6),
                ]),
              ),
            ),
            if (weak.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: statusColor('On Hold').withValues(alpha: 0.08),
                  border: Border.all(color: statusColor('On Hold').withValues(alpha: 0.35)),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Biggest gain: ${weak.first.value['label']}', style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(_tips[weak.first.key] ?? '', style: TextStyle(color: AppColors.textSecondary)),
                ]),
              ),
            ],
            const SizedBox(height: 12),
            Text('Counts your Self Tasks, the follow-up steps handed to you, your latest HR review and open discipline cases. '
                'Work not due yet is never counted as late. Only you, HR and super admin can see this.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
          ],
        ]),
      ),
    );
  }
}

/// Small one-series trend (0–100). Tap a point to read it.
class _Trend extends StatefulWidget {
  final List<Map<String, dynamic>> points;
  const _Trend({required this.points});
  @override
  State<_Trend> createState() => _TrendState();
}

class _TrendState extends State<_Trend> {
  int? _sel;
  @override
  Widget build(BuildContext context) {
    final pts = widget.points;
    if (pts.isEmpty) return const SizedBox.shrink();
    final sel = _sel != null ? pts[_sel!] : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(sel == null ? 'Last ${pts.length} periods — tap a point'
          : '${sel['periodLabel']}: ${sel['score'] == null ? 'no data' : (sel['score'] as num).toStringAsFixed(0)}',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
      const SizedBox(height: 4),
      LayoutBuilder(builder: (context, c) {
        return GestureDetector(
          onTapDown: (d) {
            final i = pts.length == 1 ? 0 : (d.localPosition.dx / c.maxWidth * (pts.length - 1)).round().clamp(0, pts.length - 1);
            setState(() => _sel = i);
          },
          child: CustomPaint(
            size: Size(c.maxWidth, 70),
            painter: _TrendPainter(pts, AppColors.accent, AppColors.divider, AppColors.textMuted, _sel),
          ),
        );
      }),
    ]);
  }
}

class _TrendPainter extends CustomPainter {
  final List<Map<String, dynamic>> pts;
  final Color line, grid, label;
  final int? sel;
  _TrendPainter(this.pts, this.line, this.grid, this.label, this.sel);

  @override
  void paint(Canvas canvas, Size size) {
    const top = 6.0, bottom = 16.0, side = 8.0;
    final h = size.height - top - bottom;
    double x(int i) => pts.length == 1 ? size.width / 2 : side + i * (size.width - 2 * side) / (pts.length - 1);
    double y(num v) => top + h * (1 - v.clamp(0, 100) / 100);
    canvas.drawLine(Offset(side, y(50)), Offset(size.width - side, y(50)), Paint()..color = grid);
    final p = Paint()..color = line..strokeWidth = 2..style = PaintingStyle.stroke..strokeCap = StrokeCap.round;
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1]['score'], b = pts[i]['score'];
      if (a is num && b is num) canvas.drawLine(Offset(x(i - 1), y(a)), Offset(x(i), y(b)), p);
    }
    for (var i = 0; i < pts.length; i++) {
      final v = pts[i]['score'];
      if (v is num) {
        canvas.drawCircle(Offset(x(i), y(v)), i == sel ? 6 : 4, Paint()..color = Colors.white);
        canvas.drawCircle(Offset(x(i), y(v)), i == sel ? 4.5 : 3, Paint()..color = line);
      }
      final tp = TextPainter(
        text: TextSpan(text: '${pts[i]['periodLabel']}'.split(' ').first, style: TextStyle(color: label, fontSize: 9)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(x(i) - tp.width / 2, size.height - tp.height));
    }
  }

  @override
  bool shouldRepaint(covariant _TrendPainter old) => old.pts != pts || old.sel != sel || old.line != line;
}
