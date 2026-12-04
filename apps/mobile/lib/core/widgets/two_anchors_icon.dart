import 'package:flutter/material.dart';

/// Sheasy app icon «Two Anchors» (gradient version, D-27), drawn from the
/// brand SVG geometry (1024 × 1024, corner radius 225).
class TwoAnchorsIcon extends StatelessWidget {
  const TwoAnchorsIcon({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Sheasy',
        image: true,
        child: CustomPaint(
            size: Size.square(size), painter: const TwoAnchorsPainter()),
      );
}

class TwoAnchorsPainter extends CustomPainter {
  const TwoAnchorsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 1024;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(225 * s)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [Color(0xFF1A56DB), Color(0xFF3B82F6)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      Path()
        ..moveTo(720 * s, 320 * s)
        ..cubicTo(720 * s, 240 * s, 280 * s, 240 * s, 280 * s, 460 * s)
        ..cubicTo(280 * s, 540 * s, 720 * s, 540 * s, 720 * s, 660 * s)
        ..cubicTo(720 * s, 780 * s, 280 * s, 780 * s, 280 * s, 700 * s),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 88 * s
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final dp = Paint()..color = Colors.white;
    canvas.drawCircle(Offset(720 * s, 320 * s), 68 * s, dp);
    canvas.drawCircle(Offset(280 * s, 700 * s), 68 * s, dp);
  }

  @override
  bool shouldRepaint(covariant TwoAnchorsPainter _) => false;
}
