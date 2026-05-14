import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final availableWidth = math.max(0.0, constraints.maxWidth - 64);
            final wordmarkWidth = math.min(320.0, availableWidth);

            return SizedBox(
              width: wordmarkWidth,
              child: const AspectRatio(
                aspectRatio: _SheasyWordmarkPainter.width /
                    _SheasyWordmarkPainter.height,
                child: _SheasyWordmark(),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SheasyWordmark extends StatelessWidget {
  const _SheasyWordmark();

  @override
  Widget build(BuildContext context) {
    final textStyle = GoogleFonts.bricolageGrotesque(
      fontSize: 158,
      fontWeight: FontWeight.w800,
      color: const Color(0xFF1E3A8A),
      letterSpacing: -7,
      height: 1,
    );

    return Semantics(
      image: true,
      label: 'Sheasy',
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: _SheasyWordmarkPainter.width,
          height: _SheasyWordmarkPainter.height,
          child: CustomPaint(
            painter: _SheasyWordmarkPainter(textStyle: textStyle),
          ),
        ),
      ),
    );
  }
}

class _SheasyWordmarkPainter extends CustomPainter {
  static const double width = 610;
  static const double height = 200;

  const _SheasyWordmarkPainter({required this.textStyle});

  final TextStyle textStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 22, 156, 156),
      const Radius.circular(35),
    );
    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF1A56DB), Color(0xFF3B82F6)],
      ).createShader(const Rect.fromLTWH(0, 22, 156, 156));
    canvas.drawRRect(rect, bgPaint);

    final strokePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 13
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(110, 67)
      ..cubicTo(110, 53, 46, 53, 46, 84)
      ..cubicTo(46, 97, 110, 97, 110, 117)
      ..cubicTo(110, 137, 46, 137, 46, 127);

    canvas.drawPath(path, strokePaint);

    final dotPaint = Paint()..color = Colors.white;
    canvas.drawCircle(const Offset(110, 67), 10.5, dotPaint);
    canvas.drawCircle(const Offset(46, 127), 10.5, dotPaint);

    final textPainter = TextPainter(
      text: TextSpan(text: 'heasy', style: textStyle),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final baseline =
        textPainter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    textPainter.paint(canvas, Offset(162, 160 - baseline));
  }

  @override
  bool shouldRepaint(covariant _SheasyWordmarkPainter oldDelegate) =>
      oldDelegate.textStyle != textStyle;
}
