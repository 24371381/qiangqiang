import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'photo_album.dart';

ImageProvider photoImage(BodyPhoto photo, int limit) => ResizeImage(
  FileImage(photo.file),
  width: limit,
  height: limit,
  policy: ResizeImagePolicy.fit,
);

/// One recognizer consumes horizontal movement inside a zoomed image first.
/// Only the remaining movement at its edge pulls in the adjacent page.
class PhotoPager extends StatefulWidget {
  const PhotoPager({
    super.key,
    required this.items,
    required this.index,
    required this.onChanged,
    required this.onTap,
  });
  final List<BodyPhoto> items;
  final int index;
  final ValueChanged<int> onChanged;
  final VoidCallback onTap;

  @override
  State<PhotoPager> createState() => _PhotoPagerState();
}

class _PhotoPagerState extends State<PhotoPager>
    with SingleTickerProviderStateMixin {
  late final animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  double zoom = 1, initial = 1, slide = 0;
  Offset pan = Offset.zero, doubleTap = Offset.zero;
  bool pinching = false;

  @override
  void dispose() {
    animation.dispose();
    super.dispose();
  }

  Offset bound(Offset offset, Size view, double scale) {
    final fitted = applyBoxFit(
      BoxFit.contain,
      widget.items[widget.index].size,
      view,
    ).destination;
    final x = math.max(0.0, (fitted.width * scale - view.width) / 2);
    final y = math.max(0.0, (fitted.height * scale - view.height) / 2);
    return Offset(offset.dx.clamp(-x, x), offset.dy.clamp(-y, y));
  }

  void update(ScaleUpdateDetails e, Size view) {
    if (animation.isAnimating) return;
    final delta = e.focalPointDelta;
    setState(() {
      if (e.pointerCount > 1) {
        pinching = true;
        slide = 0;
        final next = (initial * e.scale).clamp(1.0, 5.0);
        final focus = e.localFocalPoint - view.center(Offset.zero);
        pan = bound(focus + (pan + delta - focus) * (next / zoom), view, next);
        zoom = next;
      } else {
        final target = pan + delta + Offset(slide, 0);
        pan = bound(target, view, zoom);
        final overflow = target.dx - pan.dx;
        final hasNext = widget.index < widget.items.length - 1;
        slide = overflow.clamp(
          hasNext ? -view.width : 0.0,
          widget.index > 0 ? view.width : 0.0,
        );
      }
    });
  }

  Future<void> animate(
    double scale,
    Offset offset,
    double page, [
    int step = 0,
  ]) async {
    if (animation.isAnimating) return;
    final fromZoom = zoom, fromPan = pan, fromSlide = slide;
    void tick() {
      final t = Curves.easeOutCubic.transform(animation.value);
      setState(() {
        zoom = fromZoom + (scale - fromZoom) * t;
        pan = Offset.lerp(fromPan, offset, t)!;
        slide = fromSlide + (page - fromSlide) * t;
      });
    }

    animation.addListener(tick);
    try {
      await animation.forward(from: 0).orCancel;
      if (mounted && step != 0) widget.onChanged(widget.index + step);
    } on TickerCanceled {
      // The viewer was closed mid-transition.
    } finally {
      if (mounted) animation.removeListener(tick);
    }
  }

  void end(ScaleEndDetails e, Size view) {
    if (slide == 0 || animation.isAnimating) return;
    final speed = e.velocity.pixelsPerSecond.dx * slide.sign;
    final turn =
        !pinching &&
        (slide.abs() > view.width * .22 || (slide.abs() > 8 && speed > 450));
    final step = turn ? -slide.sign.toInt() : 0;
    animate(zoom, pan, -step * view.width, step);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final view = constraints.biggest;
      final current = widget.index;
      return GestureDetector(
        key: const ValueKey('photo-gestures'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onDoubleTapDown: (e) => doubleTap = e.localPosition,
        onDoubleTap: () {
          if (zoom > 1) {
            animate(1, Offset.zero, 0);
          } else {
            animate(
              2.5,
              bound((view.center(Offset.zero) - doubleTap) * 1.5, view, 2.5),
              0,
            );
          }
        },
        onScaleStart: (e) {
          initial = zoom;
          pinching = e.pointerCount > 1;
        },
        onScaleUpdate: (e) => update(e, view),
        onScaleEnd: (e) => end(e, view),
        child: Stack(
          fit: StackFit.expand,
          children: [
            for (int i = current - 1; i <= current + 1; i++)
              if (i >= 0 && i < widget.items.length)
                Transform.translate(
                  offset: Offset((i - current) * view.width + slide, 0),
                  child: ClipRect(
                    child: Transform.translate(
                      offset: i == current
                          ? bound(pan, view, zoom)
                          : Offset.zero,
                      child: Transform.scale(
                        scale: i == current ? zoom : 1,
                        child: RepaintBoundary(
                          child: Image(
                            image: photoImage(widget.items[i], 2560),
                            fit: BoxFit.contain,
                            excludeFromSemantics: i != current,
                            errorBuilder: (_, _, _) => const Center(
                              child: Text(
                                '无法显示这张照片',
                                style: TextStyle(color: Colors.white),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
          ],
        ),
      );
    },
  );
}
