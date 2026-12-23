import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/material.dart';

/// Fades [child] in when [of] changes and takes no touches until it is all
/// there (TECH-114): after a quick answer the second tap of a double tap would
/// land on the button that has replaced the pressed one. With reduced motion
/// too: it only changes the opacity.
class FadeSwap extends StatefulWidget {
  const FadeSwap({super.key, required this.of, required this.child});

  final Object of;
  final Widget child;

  @override
  State<FadeSwap> createState() => _FadeSwapState();
}

class _FadeSwapState extends State<FadeSwap>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade;

  @override
  void initState() {
    super.initState();
    _fade = AnimationController(
        vsync: this,
        value: 1,
        duration: kDoubleTapTimeout,
        animationBehavior: AnimationBehavior.preserve);
  }

  @override
  void didUpdateWidget(FadeSwap old) {
    super.didUpdateWidget(old);
    if (old.of != widget.of) _fade.forward(from: 0);
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _fade,
        builder: (_, child) =>
            AbsorbPointer(absorbing: _fade.isAnimating, child: child),
        child: FadeTransition(
            opacity: _fade, alwaysIncludeSemantics: true, child: widget.child),
      );
}
