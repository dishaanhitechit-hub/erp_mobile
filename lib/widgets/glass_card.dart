import 'package:flutter/material.dart';
import '../services/record_utils.dart';
import '../theme/app_theme.dart';
import 'highlight.dart';

/// Plain surface block. (Name kept from the first version of the app; there is
/// no glass or blur any more.)
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;
  final VoidCallback? onTap;
  final Color? color;

  const GlassCard({super.key, required this.child, this.padding, this.radius = 0, this.onTap, this.color});

  @override
  Widget build(BuildContext context) => Material(
        color: color ?? AppColors.bgCard,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding ?? const EdgeInsets.all(16), child: child),
        ),
      );
}

/// What a status word means, whatever module it comes from.
enum StatusTone { good, waiting, bad, neutral }

StatusTone statusTone(String label) {
  final s = label.toLowerCase().trim();
  bool any(List<String> w) => w.any(s.contains);
  if (any(['reject', 'reback', 'cancel', 'overdue', 'inactive', 'fail', 'lost', 'disput', 'expired', 'late', 'absent', 'declin', 'error', 'deactiv'])) {
    return StatusTone.bad;
  }
  if (any(['unpaid', 'not ', 'pending', 'submit', 'progress', 'partial', 'open', 'transit', 'hold', 'review', 'waiting', 'notice', 'to do', 'on leave', 'due'])) {
    return StatusTone.waiting;
  }
  if (any(['approved', 'active', 'complete', 'done', 'paid', 'issued', 'achieved', 'present', 'success', 'posted', 'verified', 'joined', 'accept', 'settled', 'received', 'returned', 'ongoing', 'published', 'on time', 'closed', 'ok'])) {
    return StatusTone.good;
  }
  return StatusTone.neutral;
}

Color toneColor(StatusTone t) => switch (t) {
      StatusTone.good => AppColors.success,
      StatusTone.waiting => AppColors.warning,
      StatusTone.bad => AppColors.danger,
      StatusTone.neutral => AppColors.textSecondary,
    };

/// Status as a small icon and coloured word (never colour alone).
class StatusBadge extends StatelessWidget {
  final String status;
  final Color? color;
  final double size;
  const StatusBadge(this.status, {super.key, this.color, this.size = 12});

  String get label => RecordUtils.plain(status);

  @override
  Widget build(BuildContext context) {
    final t = statusTone(label);
    final c = color ?? toneColor(t);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (t != StatusTone.neutral || label.toLowerCase() == 'draft') ...[
        Icon(switch (t) {
          StatusTone.good => Icons.check_circle,
          StatusTone.waiting => Icons.schedule,
          StatusTone.bad => Icons.error,
          StatusTone.neutral => Icons.edit_note,
        }, size: size + 2, color: c),
        const SizedBox(width: 4),
      ],
      Flexible(
        child: HText(label, maxLines: 1,
            style: TextStyle(color: c, fontSize: size, height: 1.3, fontWeight: FontWeight.w600)),
      ),
    ]);
  }
}

/// Grey placeholder block. Still, not animated: a dozen running shimmer
/// animations is exactly what makes a cheap phone stutter while loading.
class ShimmerLoader extends StatelessWidget {
  final double height;
  final double? width;
  final double radius;
  const ShimmerLoader({super.key, this.height = 60, this.width, this.radius = 4});

  @override
  Widget build(BuildContext context) => Container(
        height: height,
        width: width ?? double.infinity,
        decoration: BoxDecoration(color: AppColors.skeleton, borderRadius: BorderRadius.circular(radius.clamp(0, 6))),
      );
}

/// Placeholder rows shaped like the real list. One painter and one animation
/// for the whole screen, repainting nothing else.
class SkeletonRows extends StatefulWidget {
  final int rows;
  final double rowHeight;
  const SkeletonRows({super.key, this.rows = 9, this.rowHeight = 76});
  @override
  State<SkeletonRows> createState() => _SkeletonRowsState();
}

class _SkeletonRowsState extends State<SkeletonRows> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Loading',
        child: ClipRect(
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size(double.infinity, widget.rows * widget.rowHeight),
              painter: _SkeletonPainter(_c, widget.rowHeight, AppColors.bgCard, AppColors.skeleton, AppColors.divider),
            ),
          ),
        ),
      );
}

class _SkeletonPainter extends CustomPainter {
  final Animation<double> t;
  final double rowH;
  final Color surface, block, line;
  _SkeletonPainter(this.t, this.rowH, this.surface, this.block, this.line) : super(repaint: t);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = surface);
    final p = Paint()..color = Color.lerp(block, surface, t.value * 0.45)!;
    final l = Paint()..color = line;
    void bar(double x, double y, double w, double h) =>
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), const Radius.circular(3)), p);
    const widths = [0.44, 0.36, 0.5, 0.4];
    for (var i = 0; i * rowH < size.height; i++) {
      final y = i * rowH;
      bar(16, y + 14, size.width * widths[i % 4], 12);
      bar(16, y + 34, size.width * widths[(i + 1) % 4] * 0.9, 10);
      bar(16, y + 52, size.width * 0.2, 9);
      bar(size.width - 16 - 78, y + 14, 78, 12);
      bar(size.width - 16 - 54, y + 36, 54, 10);
      canvas.drawRect(Rect.fromLTWH(16, y + rowH - 1, size.width, 1), l);
    }
  }

  @override
  bool shouldRepaint(_SkeletonPainter old) => old.surface != surface;
}

/// Shows [before] while loading, then fades the content in once.
class FadeIn extends StatefulWidget {
  final bool when;
  final Widget before;
  final Widget Function() child;
  const FadeIn({super.key, required this.when, required this.before, required this.child});
  @override
  State<FadeIn> createState() => _FadeInState();
}

class _FadeInState extends State<FadeIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 180), value: widget.when ? 1 : 0);
  }

  @override
  void didUpdateWidget(FadeIn old) {
    super.didUpdateWidget(old);
    if (widget.when == old.when) return;
    if (!widget.when) {
      _c.value = 0;
    } else {
      MediaQuery.disableAnimationsOf(context) ? _c.value = 1 : _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.when ? FadeTransition(opacity: _c, child: widget.child()) : widget.before;
}
