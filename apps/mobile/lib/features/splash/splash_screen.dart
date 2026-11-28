import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

class SplashScreen extends StatefulWidget {
  final VoidCallback onComplete;
  const SplashScreen({super.key, required this.onComplete});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _elapsed = Duration.zero;

  late final AnimationController _logoCtrl;
  late final AnimationController _progressCtrl;
  late final AnimationController _textCtrl;
  late final AnimationController _versionCtrl;

  late final Animation<double> _logoScale;
  late final Animation<double> _logoRotation;
  late final Animation<double> _logoOpacity;
  late final Animation<double> _progress;
  late final Animation<double> _textFade;
  late final Animation<double> _versionFade;

  static const _bg = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF1D4ED8), Color(0xFF2563EB), Color(0xFF0891B2), Color(0xFF06B6D4)],
    stops: [0.0, 0.35, 0.70, 1.0],
  );

  // (leftFraction, delayMs, durationMs, sizePx)
  static const _ptc = [
    (0.08, 100,  4200, 5.0),
    (0.20, 700,  3500, 8.0),
    (0.35, 300,  4800, 4.0),
    (0.48, 1200, 3200, 7.0),
    (0.60, 500,  5000, 5.0),
    (0.74, 900,  3800, 6.0),
    (0.85, 200,  4100, 4.0),
    (0.93, 1500, 3600, 9.0),
    (0.14, 1800, 2900, 6.0),
    (0.55, 600,  4400, 4.0),
    (0.42, 2000, 3300, 7.0),
    (0.68, 1100, 4700, 5.0),
  ];

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((e) { if (mounted) setState(() => _elapsed = e); })..start();

    _logoCtrl     = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));
    _progressCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
    _textCtrl     = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
    _versionCtrl  = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));

    _logoScale = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0,  end: 1.14), weight: 55),
      TweenSequenceItem(tween: Tween(begin: 1.14, end: 0.96), weight: 20),
      TweenSequenceItem(tween: Tween(begin: 0.96, end: 1.04), weight: 15),
      TweenSequenceItem(tween: Tween(begin: 1.04, end: 1.0),  weight: 10),
    ]).animate(_logoCtrl);

    _logoRotation = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: -12.0, end:  3.0), weight: 55),
      TweenSequenceItem(tween: Tween(begin:   3.0, end: -1.0), weight: 20),
      TweenSequenceItem(tween: Tween(begin:  -1.0, end:  0.5), weight: 15),
      TweenSequenceItem(tween: Tween(begin:   0.5, end:  0.0), weight: 10),
    ]).animate(_logoCtrl);

    _logoOpacity = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _logoCtrl, curve: const Interval(0, 0.4, curve: Curves.easeOut)),
    );
    _progress    = CurvedAnimation(parent: _progressCtrl, curve: Curves.easeInOut);
    _textFade    = CurvedAnimation(parent: _textCtrl,     curve: Curves.easeOut);
    _versionFade = CurvedAnimation(parent: _versionCtrl,  curve: Curves.easeOut);

    _delay(100,  () => _logoCtrl.forward());
    _delay(200,  () => _progressCtrl.forward());
    _delay(1100, () => _textCtrl.forward());
    _delay(1200, () => _versionCtrl.forward());
    _delay(2700, () => widget.onComplete());
  }

  void _delay(int ms, VoidCallback fn) =>
      Future.delayed(Duration(milliseconds: ms), () { if (mounted) fn(); });

  @override
  void dispose() {
    _ticker.dispose();
    _logoCtrl.dispose();
    _progressCtrl.dispose();
    _textCtrl.dispose();
    _versionCtrl.dispose();
    super.dispose();
  }

  double _ms() => _elapsed.inMilliseconds.toDouble();
  double _sin(double ms, double period, double phase) => sin(ms / period * 2 * pi + phase);

  @override
  Widget build(BuildContext context) {
    final sz  = MediaQuery.of(context).size;
    final ms  = _ms();

    return Scaffold(
      body: GestureDetector(
        onTap: widget.onComplete,
        child: Container(
          decoration: const BoxDecoration(gradient: _bg),
          child: Stack(
            children: [
              // ── Orbs ──────────────────────────────────────────────
              Positioned(
                top:   -60 + _sin(ms, 10000, 0) * 20,
                right: -60 + _sin(ms, 10000, pi / 2) * 16,
                child: Transform.scale(
                  scale: 1 + _sin(ms, 8333, 0) * 0.04,
                  child: _circle(320, Colors.white.withOpacity(0.08)),
                ),
              ),
              Positioned(
                left: -60 + _sin(ms, 12000, 1.0) * 12,
                top:  sz.height * 0.3 + _sin(ms, 12000, 2.5) * 16,
                child: Transform.scale(
                  scale: 1 + _sin(ms, 12000, 1.0) * 0.03,
                  child: _circle(224, const Color(0xFF67E8F9).withOpacity(0.15)),
                ),
              ),
              Positioned(
                bottom: -40 + _sin(ms, 9000, 0.5) * 18,
                right:  -40 + _sin(ms, 9000, 2.0) * 14,
                child: Transform.scale(
                  scale: 1 + _sin(ms, 9000, 0.5) * 0.02,
                  child: _circle(256, const Color(0xFF1E3A8A).withOpacity(0.25)),
                ),
              ),
              Positioned(
                bottom: sz.height * 0.2 + _sin(ms, 7000, 2.0) * 14,
                right:  sz.width  * 0.3 + _sin(ms, 7000, 0.5) * 8,
                child: _circle(160, Colors.white.withOpacity(0.05)),
              ),

              // ── Particles ─────────────────────────────────────────
              ..._buildParticles(sz, ms),

              // ── Main content ──────────────────────────────────────
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 240, height: 240,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          _splashRing(224, 0,    0.12, ms),
                          _splashRing(176, 600,  0.18, ms),
                          _splashRing(144, 1200, 0.25, ms),
                          _buildLogo(),
                        ],
                      ),
                    ),
                    const SizedBox(height: 36),
                    FadeTransition(
                      opacity: _textFade,
                      child: const Text(
                        'Sheasy',
                        style: TextStyle(
                          fontSize: 42, fontWeight: FontWeight.w900,
                          color: Colors.white, letterSpacing: -1,
                          shadows: [Shadow(color: Color(0x33000000), blurRadius: 20, offset: Offset(0, 2))],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FadeTransition(
                      opacity: _textFade,
                      child: Text(
                        _tagline(context),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w500,
                          color: Colors.white.withOpacity(0.6), letterSpacing: 2,
                        ),
                      ),
                    ),
                    const SizedBox(height: 32),
                    _buildDots(ms),
                  ],
                ),
              ),

              // ── Progress bar ──────────────────────────────────────
              Positioned(
                bottom: 56, left: 0, right: 0,
                child: Center(
                  child: AnimatedBuilder(
                    animation: _progress,
                    builder: (_, __) => Container(
                      width: 112, height: 1,
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: _progress.value,
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.75),
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // ── Version ───────────────────────────────────────────
              Positioned(
                bottom: 28, left: 0, right: 0,
                child: Center(
                  child: FadeTransition(
                    opacity: _versionFade,
                    child: Text(
                      'v 1.0.0',
                      style: TextStyle(
                        fontSize: 10, fontWeight: FontWeight.w500,
                        color: Colors.white.withOpacity(0.3), letterSpacing: 2,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _tagline(BuildContext ctx) {
    switch (Localizations.localeOf(ctx).languageCode) {
      case 'az': return 'SİZ — PEŞƏKAR. QALANI BİZDƏ.';
      case 'ru': return 'РАЗВИВАЙТЕ ДЕЛО. ОСТАЛЬНОЕ — НА НАС.';
      default:   return 'MASTER YOUR BUSINESS. WE HANDLE THE REST.';
    }
  }

  Widget _circle(double size, Color color) => Container(
    width: size, height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );

  List<Widget> _buildParticles(Size sz, double ms) {
    return _ptc.map((p) {
      final (left, delayMs, durMs, size) = p;
      final dur = durMs.toDouble();
      var adj = (ms - delayMs) % dur;
      if (adj < 0) adj += dur;
      final raw      = adj / dur;
      final progress = Curves.easeIn.transform(raw);
      final x = left * sz.width;
      final y = sz.height - progress * sz.height * 1.05;

      double opacity;
      if (ms < delayMs) {
        opacity = 0;
      } else if (raw < 0.08) {
        opacity = raw / 0.08 * 0.9;
      } else if (raw > 0.85) {
        opacity = (1 - raw) / 0.15 * 0.5;
      } else {
        opacity = 0.5;
      }

      return Positioned(
        left: x - size / 2, top: y - size / 2,
        child: Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Transform.rotate(
            angle: raw * pi,
            child: Transform.scale(
              scale: (1.0 - raw * 0.8).clamp(0.2, 1.0),
              child: Container(
                width: size, height: size,
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
              ),
            ),
          ),
        ),
      );
    }).toList();
  }

  Widget _splashRing(double diameter, int delayMs, double maxOpacity, double ms) {
    const dur = 3000.0;
    var adj = (ms - delayMs) % dur;
    if (adj < 0) adj += dur;
    final progress = (adj / dur).clamp(0.0, 1.0);
    return Transform.scale(
      scale: 0.7 + progress,
      child: Opacity(
        opacity: (maxOpacity * (1 - progress)).clamp(0.0, 1.0),
        child: Container(
          width: diameter, height: diameter,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 1),
          ),
        ),
      ),
    );
  }

  Widget _buildLogo() {
    return AnimatedBuilder(
      animation: _logoCtrl,
      builder: (_, __) => Opacity(
        opacity: _logoOpacity.value,
        child: Transform.scale(
          scale: _logoScale.value,
          child: Transform.rotate(
            angle: _logoRotation.value * pi / 180,
            child: Container(
              width: 112, height: 112,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.3),
                    blurRadius: 56, offset: const Offset(0, 16),
                  ),
                  BoxShadow(color: Colors.white.withOpacity(0.15), spreadRadius: 2),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: CustomPaint(size: const Size(112, 112), painter: const _LogoPainter()),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDots(double ms) {
    const startMs = 1400.0;
    const durMs   = 1000.0;
    final appear  = ((ms - startMs) / 300).clamp(0.0, 1.0);

    return Opacity(
      opacity: appear,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(3, (i) {
          final delayMs = startMs + i * 200.0;
          var adj = (ms - delayMs) % durMs;
          if (adj < 0) adj += durMs;
          final sine = sin(adj / durMs * 2 * pi);
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Transform.translate(
              offset: Offset(0, -sine * 7),
              child: Opacity(
                opacity: (0.5 + sine * 0.5).clamp(0.4, 1.0),
                child: Transform.scale(
                  scale: (0.85 + sine * 0.25).clamp(0.7, 1.3),
                  child: Container(
                    width: 8, height: 8,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.7),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter();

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
  bool shouldRepaint(covariant _LogoPainter _) => false;
}
