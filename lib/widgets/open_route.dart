import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show PaintingContextCallback;
import '../theme/app_theme.dart';

/// Opens a page out of the thing that was tapped and folds it back into it,
/// the way windows open from the Dock. The page is photographed once and only
/// the picture moves: one textured rectangle per frame, which is less work for
/// a slow phone than sliding the live page.
class OpenFromRoute<T> extends PageRoute<T> {
  final WidgetBuilder builder;
  final Rect? from;
  OpenFromRoute({required this.builder, required this.from, super.settings});

  /// Where [context]'s widget is on the screen; null when it is not known.
  static Rect? rectOf(BuildContext context) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return null;
    final r = box.localToGlobal(Offset.zero) & box.size;
    final screen = Offset.zero & MediaQuery.sizeOf(context);
    return r.overlaps(screen) && r.width < screen.width * 0.98 ? r : null;
  }

  @override
  Color? get barrierColor => null;
  @override
  String? get barrierLabel => null;
  @override
  bool get maintainState => true;
  @override
  Duration get transitionDuration => const Duration(milliseconds: 340);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 260);
  @override
  bool canTransitionTo(TransitionRoute<dynamic> nextRoute) => nextRoute is MaterialPageRoute && !nextRoute.fullscreenDialog;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) => builder(context);

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
      MediaQuery.disableAnimationsOf(context) || from == null
          ? const SlideInTransition().buildTransitions<T>(this, context, animation, secondaryAnimation, child)
          : _Open(animation: animation, from: from!, child: SlideInTransition.parallax(secondaryAnimation, child));
}

class _Open extends StatefulWidget {
  final Animation<double> animation;
  final Rect from;
  final Widget child;
  const _Open({required this.animation, required this.from, required this.child});
  @override
  State<_Open> createState() => _OpenState();
}

class _OpenState extends State<_Open> {
  final _photo = SnapshotController();
  late final _painter = _OpenPainter(widget.animation, widget.from);

  @override
  void initState() {
    super.initState();
    widget.animation.addStatusListener(_status);
    _status(widget.animation.status);
  }

  /// Live page when it stands still, its picture while it moves.
  void _status(AnimationStatus s) => _photo.allowSnapshotting = s == AnimationStatus.forward || s == AnimationStatus.reverse;

  @override
  void dispose() {
    widget.animation.removeStatusListener(_status);
    _painter.dispose();
    _photo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SnapshotWidget(controller: _photo, painter: _painter, mode: SnapshotMode.permissive, autoresize: true, child: widget.child);
}

class _OpenPainter extends SnapshotPainter {
  final Animation<double> animation;
  final Rect from;
  _OpenPainter(this.animation, this.from) { animation.addListener(notifyListeners); }

  static const _spring = Cubic(0.2, 0.9, 0.25, 1);

  @override
  void dispose() {
    animation.removeListener(notifyListeners);
    super.dispose();
  }

  @override
  void paint(PaintingContext context, Offset offset, Size size, PaintingContextCallback painter) => painter(context, offset);

  @override
  void paintSnapshot(PaintingContext context, Offset offset, Size size, ui.Image image, Size sourceSize, double pixelRatio) {
    final t = animation.value, v = animation.status == AnimationStatus.reverse ? Curves.easeInCubic.transform(t) : _spring.transform(t);
    final to = Rect.lerp(from.shift(offset), offset & size, v)!;
    // the picture keeps its proportions; the window grows around it
    final shown = Rect.fromLTWH(0, 0, image.width.toDouble(), (image.width * to.height / to.width).clamp(1, image.height.toDouble()));
    context.canvas.drawImageRect(
      image, shown, Rect.fromLTWH(to.left, to.top, to.width, to.width * shown.height / shown.width),
      Paint()..filterQuality = FilterQuality.low..color = Color.fromRGBO(0, 0, 0, (t * 4).clamp(0, 1)),
    );
  }

  @override
  bool shouldRepaint(_OpenPainter old) => old.animation != animation || old.from != from;
}
