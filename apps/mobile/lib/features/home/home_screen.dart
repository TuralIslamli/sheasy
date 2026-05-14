import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.white,
      body: Center(child: _SheasyWordmark()),
    );
  }
}

class _SheasyWordmark extends StatelessWidget {
  const _SheasyWordmark();

  @override
  Widget build(BuildContext context) {
    const double iconSize = 72;

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        CustomPaint(
          size: const Size(iconSize, iconSize),
          painter: _LogoPainter(),
        ),
        const SizedBox(width: 10),
        Text(
          'heasy',
          style: GoogleFonts.bricolageGrotesque(
            fontSize: 72,
            fontWeight: FontWeight.w800,
            color: const Color(0xFF1E3A8A),
            letterSpacing: -3.2,
            height: 1,
          ),
        ),
      ],
    );
  }
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final double s = size.width / 1024;

    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Radius.circular(225 * s),
    );
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF1A56DB), Color(0xFF3B82F6)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawRRect(rect, bgPaint);

    final strokePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 88 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(720 * s, 320 * s)
      ..cubicTo(720 * s, 240 * s, 280 * s, 240 * s, 280 * s, 460 * s)
      ..cubicTo(280 * s, 540 * s, 720 * s, 540 * s, 720 * s, 660 * s)
      ..cubicTo(720 * s, 780 * s, 280 * s, 780 * s, 280 * s, 700 * s);

    canvas.drawPath(path, strokePaint);

    final dotPaint = Paint()..color = Colors.white;
    canvas.drawCircle(Offset(720 * s, 320 * s), 68 * s, dotPaint);
    canvas.drawCircle(Offset(280 * s, 700 * s), 68 * s, dotPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
