import 'dart:math';
import 'package:flutter/material.dart';

class _Particle {
  final double x;
  final double y;
  final double rotation;
  final double size;
  final Color color;
  final double delayFraction;

  const _Particle({
    required this.x,
    required this.y,
    required this.rotation,
    required this.size,
    required this.color,
    required this.delayFraction,
  });
}

const _particles = [
  _Particle(x: -140, y: -200, rotation: 45,   size: 10, color: Color(0xFF60A5FA), delayFraction: 0.000),
  _Particle(x:  110, y: -180, rotation: -30,  size: 8,  color: Color(0xFF34D399), delayFraction: 0.040),
  _Particle(x:  -90, y: -160, rotation: 120,  size: 12, color: Color(0xFFF472B6), delayFraction: 0.025),
  _Particle(x:  165, y: -140, rotation: 200,  size: 7,  color: Color(0xFFFBBF24), delayFraction: 0.060),
  _Particle(x: -175, y: -100, rotation: -60,  size: 9,  color: Color(0xFFA78BFA), delayFraction: 0.015),
  _Particle(x:  145, y: -90,  rotation: 80,   size: 11, color: Color(0xFF38BDF8), delayFraction: 0.075),
  _Particle(x:  -55, y: -225, rotation: -150, size: 8,  color: Color(0xFFFB7185), delayFraction: 0.035),
  _Particle(x:   65, y: -205, rotation: 30,   size: 10, color: Color(0xFF4ADE80), delayFraction: 0.050),
  _Particle(x: -125, y: -60,  rotation: 90,   size: 7,  color: Color(0xFFF97316), delayFraction: 0.010),
  _Particle(x:  185, y: -55,  rotation: -90,  size: 9,  color: Color(0xFFE879F9), delayFraction: 0.065),
  _Particle(x:   25, y: -245, rotation: 15,   size: 8,  color: Color(0xFFFACC15), delayFraction: 0.030),
  _Particle(x:  -35, y: -85,  rotation: -45,  size: 12, color: Color(0xFF22D3EE), delayFraction: 0.045),
  _Particle(x:  115, y: -135, rotation: 60,   size: 7,  color: Color(0xFFF43F5E), delayFraction: 0.020),
  _Particle(x: -165, y: -155, rotation: -120, size: 10, color: Color(0xFF818CF8), delayFraction: 0.055),
  _Particle(x:   85, y: -265, rotation: 200,  size: 9,  color: Color(0xFFA3E635), delayFraction: 0.070),
  _Particle(x:  -75, y: -270, rotation: -30,  size: 8,  color: Color(0xFFFB923C), delayFraction: 0.005),
  _Particle(x:   50, y: -170, rotation: 110,  size: 11, color: Color(0xFFC084FC), delayFraction: 0.080),
  _Particle(x: -200, y: -130, rotation: -75,  size: 7,  color: Color(0xFF2DD4BF), delayFraction: 0.090),
];

class ConfettiAnimation extends StatefulWidget {
  const ConfettiAnimation({super.key});

  @override
  State<ConfettiAnimation> createState() => _ConfettiAnimationState();
}

class _ConfettiAnimationState extends State<ConfettiAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 2000),
      vsync: this,
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final cx = size.width / 2;
    final cy = size.height / 2;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        return Stack(
          children: _particles.map((p) {
            final adjusted = ((_controller.value - p.delayFraction) /
                    (1.0 - p.delayFraction))
                .clamp(0.0, 1.0);
            final progress = Curves.easeOut.transform(adjusted);

            return Positioned(
              left: cx + p.x * progress - p.size / 2,
              top: cy + p.y * progress - p.size / 2,
              child: Transform.rotate(
                angle: p.rotation * progress * (pi / 180),
                child: Opacity(
                  opacity: 1.0 - progress,
                  child: Transform.scale(
                    scale: 1.0 - progress * 0.8,
                    child: Container(
                      width: p.size,
                      height: p.size,
                      decoration: BoxDecoration(
                        color: p.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}
