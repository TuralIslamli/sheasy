import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:sheasy/features/auth/registration/widgets/auth_gradients.dart';
import 'package:sheasy/features/auth/registration/widgets/confetti_animation.dart';
import 'package:sheasy/l10n/app_localizations.dart';

class Step5WelcomeScreen extends StatefulWidget {
  final VoidCallback onDone;
  const Step5WelcomeScreen({super.key, required this.onDone});

  @override
  State<Step5WelcomeScreen> createState() => _Step5WelcomeScreenState();
}

class _Step5WelcomeScreenState extends State<Step5WelcomeScreen>
    with TickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _elapsed = Duration.zero;

  late final AnimationController _iconCtrl;
  late final AnimationController _checkCtrl;
  late final AnimationController _textCtrl;

  late final Animation<double> _iconScale;
  late final Animation<double> _iconRotation;
  late final Animation<double> _textOpacity;
  late final Animation<Offset> _textSlide;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((e) { if (mounted) setState(() => _elapsed = e); })..start();

    _iconCtrl  = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
    _checkCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
    _textCtrl  = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));

    _iconScale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.1), weight: 60),
      TweenSequenceItem(tween: Tween(begin: 1.1, end: 1.0), weight: 40),
    ]).animate(CurvedAnimation(parent: _iconCtrl, curve: Curves.easeOut));

    _iconRotation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: -15.0, end: 5.0), weight: 60),
      TweenSequenceItem(tween: Tween(begin:   5.0, end: 0.0), weight: 40),
    ]).animate(_iconCtrl);

    _textOpacity = CurvedAnimation(parent: _textCtrl, curve: Curves.easeOut);
    _textSlide   = Tween<Offset>(
      begin: const Offset(0, 0.3), end: Offset.zero,
    ).animate(CurvedAnimation(parent: _textCtrl, curve: Curves.easeOut));

    _iconCtrl.forward();
    _delay(300, () => _checkCtrl.forward());
    _delay(400, () => _textCtrl.forward());
    _delay(3000, widget.onDone);
  }

  void _delay(int ms, VoidCallback fn) =>
      Future.delayed(Duration(milliseconds: ms), () { if (mounted) fn(); });

  @override
  void dispose() {
    _ticker.dispose();
    _iconCtrl.dispose();
    _checkCtrl.dispose();
    _textCtrl.dispose();
    super.dispose();
  }

  double _ms() => _elapsed.inMilliseconds.toDouble();

  Widget _breatheRing(double diameter, int delayMs, double baseOpacity, double ms) {
    const dur = 3000.0;
    var adj = (ms - delayMs) % dur;
    if (adj < 0) adj += dur;
    final t    = adj / dur;
    final cos01 = (cos(t * 2 * pi) + 1) / 2; // 1 at rest, 0 at peak
    final scale  = 1.0 + (1 - cos01) * 0.08;  // 1.0 → 1.08 → 1.0
    final opacity = baseOpacity * (0.2 + cos01 * 0.3); // 0.5x → 0.2x → 0.5x
    return Transform.scale(
      scale: scale,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: Container(
          width: diameter, height: diameter,
          decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
        ),
      ),
    );
  }

  Widget _buildDots(double ms) {
    const startMs = 900.0;
    const durMs   = 900.0;
    final appear  = ((ms - startMs) / 300).clamp(0.0, 1.0);

    return Opacity(
      opacity: appear,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(3, (i) {
          final delayMs = startMs + i * 200.0;
          var adj = (ms - delayMs) % durMs;
          if (adj < 0) adj += durMs;
          final cos01 = (cos(adj / durMs * 2 * pi) + 1) / 2;
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Opacity(
              opacity: (0.4 + (1 - cos01) * 0.6).clamp(0.4, 1.0),
              child: Transform.scale(
                scale: (0.8 + (1 - cos01) * 0.5).clamp(0.8, 1.3),
                child: Container(
                  width: 8, height: 8,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.6),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ms   = _ms();

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AuthGradients.blue),
        child: Stack(
          children: [
            const ConfettiAnimation(),
            SafeArea(
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Rings + icon
                    SizedBox(
                      width: 280, height: 280,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          _breatheRing(256, 0,   0.05, ms),
                          _breatheRing(192, 300, 0.08, ms),
                          _buildIcon(),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Title
                    FadeTransition(
                      opacity: _textOpacity,
                      child: SlideTransition(
                        position: _textSlide,
                        child: Text(
                          l10n.reg_title_step5,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 40, fontWeight: FontWeight.w700,
                            color: Colors.white, letterSpacing: 0.22,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Subtitle
                    FadeTransition(
                      opacity: _textOpacity,
                      child: SlideTransition(
                        position: _textSlide,
                        child: Text(
                          l10n.reg_subtitle_step5,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 16, color: Color(0xBFFFFFFF),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),

                    _buildDots(ms),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIcon() {
    return AnimatedBuilder(
      animation: _iconCtrl,
      builder: (_, __) => Transform.scale(
        scale: _iconScale.value,
        child: Transform.rotate(
          angle: _iconRotation.value * pi / 180,
          child: Container(
            width: 128, height: 128,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withOpacity(0.2),
            ),
            child: Center(
              child: Container(
                width: 96, height: 96,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(color: Color(0x40000000), blurRadius: 24, offset: Offset(0, 8)),
                  ],
                ),
                child: Center(
                  child: AnimatedBuilder(
                    animation: _checkCtrl,
                    builder: (_, __) => CustomPaint(
                      size: const Size(48, 48),
                      painter: _CheckPainter(progress: _checkCtrl.value),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  final double progress;
  const _CheckPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    if (progress == 0) return;
    final s = size.width / 24;
    final paint = Paint()
      ..color = const Color(0xFF2563EB)
      ..strokeWidth = 2.5 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    // "M5 13 l4 4 L19 7" in 24×24 coordinate space
    final path = Path()
      ..moveTo(5 * s, 13 * s)
      ..lineTo(9 * s, 17 * s)
      ..lineTo(19 * s, 7 * s);

    final eased = Curves.easeOut.transform(progress);
    for (final metric in path.computeMetrics()) {
      canvas.drawPath(metric.extractPath(0, metric.length * eased), paint);
    }
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.progress != progress;
}
