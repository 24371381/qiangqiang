import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'ui.dart';

// The little lifter is drawn in a 180 × 180 coordinate system.
class Lifter extends CustomPainter {
  const Lifter({this.rest = false, this.done = false});
  final bool rest, done;
  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width, size.height) / 180;
    canvas.translate(
      (size.width - 180 * scale) / 2,
      (size.height - 180 * scale) / 2,
    );
    canvas.scale(scale);
    const dark = Color(0xff112e26),
        shell = Color(0xffdbfa76),
        shade = Color(0xffa3d844);
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void fill(Color c) {
      paint
        ..style = PaintingStyle.fill
        ..color = c;
    }

    void stroke(Color c, double w) {
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..color = c;
    }

    void path(Path p, Color c, [double w = 3]) {
      fill(c);
      canvas.drawPath(p, paint);
      if (w > 0) {
        stroke(dark, w);
        canvas.drawPath(p, paint);
      }
    }

    void oval(
      double x,
      double y,
      double w,
      double h,
      Color c, [
      double border = 0,
    ]) {
      path(
        Path()
          ..addOval(Rect.fromCenter(center: Offset(x, y), width: w, height: h)),
        c,
        border,
      );
    }

    void bar(
      double x,
      double y,
      double w,
      double h,
      double r,
      Color c, [
      double border = 2.6,
    ]) {
      path(
        Path()..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(r),
          ),
        ),
        c,
        border,
      );
    }

    void line(double x, double y, double x2, double y2, Color c, double width) {
      stroke(c, width);
      canvas.drawLine(Offset(x, y), Offset(x2, y2), paint);
    }

    void star(double x, double y, double r) {
      path(
        Path()
          ..moveTo(x, y - r)
          ..quadraticBezierTo(x + r * .12, y - r * .12, x + r * .76, y)
          ..quadraticBezierTo(x + r * .12, y + r * .12, x, y + r)
          ..quadraticBezierTo(x - r * .12, y + r * .12, x - r * .76, y)
          ..quadraticBezierTo(x - r * .12, y - r * .12, x, y - r),
        lime,
        0,
      );
    }

    oval(97, 161, 128, 13, const Color(0xff0c4034));
    star(18, 93, 10);
    star(162, 114, 7);
    star(118, 12, 5);
    canvas.save();
    canvas.translate(93, 111);
    canvas.rotate(-.10);
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.scale(side, 1);
      // Bent legs and sneakers.
      line(17, 17, 24, 40, dark, 15);
      line(17, 17, 24, 40, shell, 9);
      path(
        Path()
          ..moveTo(16, 37)
          ..lineTo(30, 34)
          ..quadraticBezierTo(44, 34, 42, 47)
          ..lineTo(15, 47)
          ..close(),
        white,
      );
      line(17, 43, 40, 43, dark, 1.6);
      if (!rest) {
        final arm = Path()
          ..moveTo(31, -6)
          ..quadraticBezierTo(48, -14, 39, -54);
        stroke(dark, 16);
        canvas.drawPath(arm, paint);
        stroke(shell, 10);
        canvas.drawPath(arm, paint);
      }
      canvas.restore();
    }
    if (!rest) {
      bar(-85, -68, 170, 10, 4, const Color(0xffbed3cb));
      line(-80, -65, 80, -65, white, 1.7);
      for (final side in [-1.0, 1.0]) {
        canvas.save();
        canvas.scale(side, 1);
        bar(51, -90, 15, 54, 5, const Color(0xff314b44));
        bar(66, -84, 11, 42, 4, const Color(0xff59766a));
        line(55, -84, 55, -71, const Color(0xff749488), 2.4);
        bar(30, -71, 17, 19, 7, shell);
        line(36, -69, 36, -64, dark, 1.8);
        canvas.restore();
      }
    }
    // Headband tails behind the body.
    path(
      Path()
        ..moveTo(28, -30)
        ..quadraticBezierTo(48, -46, 58, -31)
        ..lineTo(39, -25)
        ..lineTo(55, -17)
        ..quadraticBezierTo(39, -8, 28, -30),
      white,
    );
    final body = Path()
      ..moveTo(-39, -2)
      ..cubicTo(-39, -30, -19, -53, 3, -53)
      ..cubicTo(24, -53, 39, -27, 39, -3)
      ..cubicTo(39, 24, 20, 29, 0, 29)
      ..cubicTo(-30, 29, -39, 18, -39, -2);
    path(body, shell);
    path(
      Path()
        ..moveTo(-28, 19)
        ..quadraticBezierTo(28, 33, 33, -18)
        ..cubicTo(47, 23, 17, 37, -28, 19),
      shade,
      0,
    );
    stroke(dark, 3);
    canvas.drawPath(body, paint);
    path(
      Path()
        ..moveTo(-37, -24)
        ..quadraticBezierTo(-4, -35, 35, -23)
        ..lineTo(31, -36)
        ..quadraticBezierTo(-4, -48, -31, -37)
        ..close(),
      white,
    );
    line(-17, -38, -22, -30, pine, 4);
    line(-9, -38, -14, -30, pine, 4);
    for (final x in [-17.0, 10.0]) {
      if (rest || done) {
        stroke(dark, 3);
        canvas.drawPath(
          Path()
            ..moveTo(x - 4, -8)
            ..quadraticBezierTo(x, rest ? -3 : -15, x + 4, -8),
          paint,
        );
      } else {
        oval(x, -9, 5.8, 10, dark);
      }
      oval(x * 1.5, 0, 10, 5, const Color(0xffffac74));
    }
    if (done) {
      path(
        Path()
          ..moveTo(-10, -1)
          ..lineTo(3, -1)
          ..quadraticBezierTo(-3, 16, -10, -1),
        dark,
        2,
      );
    } else {
      stroke(dark, 2.8);
      canvas.drawPath(
        Path()
          ..moveTo(-9, -1)
          ..quadraticBezierTo(-4, 5, 1, -1),
        paint,
      );
    }
    if (rest) {
      for (final side in [-1.0, 1.0]) {
        canvas.save();
        canvas.scale(side, 1);
        oval(33, 9, 16, 19, shell, 3);
        canvas.restore();
      }
      for (final (x, y, r) in [(24.0, -63.0, 7.0), (51.0, -83.0, 10.0)]) {
        stroke(white, 3);
        canvas.drawPath(
          Path()
            ..moveTo(x - r, y - r)
            ..relativeLineTo(2 * r, 0)
            ..relativeLineTo(-2 * r, 2 * r)
            ..relativeLineTo(2 * r, 0),
          paint,
        );
      }
    }
    canvas.restore();
    if (!rest) {
      line(7, 41, 15, 45, lime, 3);
      line(17, 31, 21, 38, lime, 3);
      line(145, 76, 149, 70, lime, 3);
      line(155, 81, 162, 78, lime, 3);
    }
  }

  @override
  bool shouldRepaint(Lifter old) => old.rest != rest || old.done != done;
}
