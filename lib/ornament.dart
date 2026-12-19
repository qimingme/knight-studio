import 'dart:math';

import 'package:material_ui/material_ui.dart';

// The small brand mark and the engraved panel illustration share one outline.
class KnightMark extends CustomPainter {
  const KnightMark(this.gold, {this.ornament = false});
  final Color gold;
  final bool ornament;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.height / 100;
    canvas.scale(unit);
    final width = size.width / unit;
    if (ornament) {
      canvas.translate(width - 84, 50);
      _dial(canvas);
      canvas.translate(-44, -45);
      canvas.scale(.93);
    }
    final bronze = Color.lerp(gold, const Color(0xff824c23), .66)!;
    final pale = Color.lerp(gold, const Color(0xfffff3d6), .76)!;
    final fill = Paint()
      ..shader = LinearGradient(
        begin: const Alignment(-.8, -.65),
        end: const Alignment(.84, .8),
        colors: [pale, gold, bronze, gold],
        stops: const [0, .39, .74, 1],
      ).createShader(const Rect.fromLTWH(8, 4, 80, 89));
    final head = Path()
      ..moveTo(18, 48)
      ..lineTo(8, 42)
      ..lineTo(10, 36)
      ..quadraticBezierTo(22, 28, 26, 18)
      ..lineTo(34, 14)
      ..lineTo(33, 3)
      ..quadraticBezierTo(40, 5, 44, 14)
      ..cubicTo(69, 15, 77, 46, 61, 65)
      ..quadraticBezierTo(51, 77, 63, 82)
      ..lineTo(20, 82)
      ..cubicTo(20, 61, 49, 57, 46, 36)
      ..quadraticBezierTo(42, 45, 30, 46)
      ..lineTo(23, 45)
      ..close();
    final eye = Path()
      ..moveTo(28, 25)
      ..lineTo(37, 21)
      ..quadraticBezierTo(34, 28, 28, 25)
      ..close();
    head.addPath(eye, Offset.zero);
    head.addOval(Rect.fromCircle(center: const Offset(14, 38), radius: 1.6));
    head.fillType = PathFillType.evenOdd;
    canvas.drawPath(head, fill);
    final mane = Path()
      ..moveTo(47, 10)
      ..cubicTo(79, 7, 91, 33, 89, 60)
      ..quadraticBezierTo(84, 55, 78, 54)
      ..quadraticBezierTo(80, 66, 90, 77)
      ..cubicTo(76, 77, 68, 70, 67, 65)
      ..cubicTo(84, 36, 62, 13, 47, 10);
    canvas.drawPath(mane, fill);
    canvas.drawPath(
      Path()
        ..moveTo(20, 86)
        ..lineTo(71, 86)
        ..lineTo(78, 94)
        ..lineTo(13, 94)
        ..close(),
      fill,
    );
    if (!ornament) return;
    final glint = Paint()
      ..color = pale.withValues(alpha: .8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .75;
    canvas.drawPath(
      Path()
        ..moveTo(23, 40)
        ..lineTo(35, 31)
        ..lineTo(41, 31)
        ..moveTo(23, 76)
        ..cubicTo(28, 63, 54, 54, 49, 33),
      glint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(64, 17)
        ..quadraticBezierTo(83, 29, 84, 51)
        ..moveTo(71, 61)
        ..quadraticBezierTo(75, 70, 84, 74),
      glint,
    );
  }

  void _dial(Canvas canvas) {
    final rule = Paint()
      ..color = gold.withValues(alpha: .33)
      ..style = PaintingStyle.stroke
      ..strokeWidth = .7;
    for (final radius in [52.0, 64.0, 66.5, 92.0]) {
      canvas.drawCircle(Offset.zero, radius, rule);
    }
    canvas.save();
    for (int i = 0; i < 96; i++) {
      canvas.drawLine(
        Offset(i % 4 == 0 ? 56 : 60, 0),
        const Offset(63, 0),
        rule,
      );
      canvas.rotate(pi / 48);
    }
    canvas.restore();
    rule.color = gold.withValues(alpha: .21);
    canvas.drawLine(const Offset(-140, 0), const Offset(120, 0), rule);
    canvas.drawLine(const Offset(-122, 54), const Offset(80, -54), rule);
    canvas.drawLine(const Offset(-122, -54), const Offset(80, 54), rule);
    final star = Path()
      ..moveTo(0, -6)
      ..lineTo(1.4, -1.4)
      ..lineTo(5, 0)
      ..lineTo(1.4, 1.4)
      ..lineTo(0, 6)
      ..lineTo(-1.4, 1.4)
      ..lineTo(-5, 0)
      ..lineTo(-1.4, -1.4)
      ..close();
    for (final point in const [
      Offset(-92, 0),
      Offset(-68, -25),
      Offset(64, 33),
    ]) {
      canvas.drawPath(
        star.shift(point),
        Paint()..color = gold.withValues(alpha: .9),
      );
    }
  }

  @override
  bool shouldRepaint(KnightMark old) =>
      old.gold != gold || old.ornament != ornament;
}
