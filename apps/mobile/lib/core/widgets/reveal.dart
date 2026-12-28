import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Slides [child] in when it appears and out when it becomes null: height and
/// opacity (BOOK-04). At once with reduced motion and while the screen is
/// covered. What is going takes no taps and is not read.
class Reveal extends StatefulWidget {
  const Reveal({super.key, required this.child, this.onGone});

  final Widget? child;

  /// After the frame without the child, when its motion is over.
  final VoidCallback? onGone;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  late final _shown = AnimationController(
      vsync: this,
      value: widget.child == null ? 0 : 1,
      duration: const Duration(milliseconds: 200))
    ..addStatusListener((status) {
      if (status != AnimationStatus.dismissed) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.child == null) widget.onGone?.call();
      });
    });
  late final _size = CurvedAnimation(
      parent: _shown,
      curve: Curves.easeOut,
      reverseCurve: Curves.easeOut.flipped);

  /// Stays on the screen while it goes.
  late Widget? _last = widget.child;

  @override
  void didUpdateWidget(Reveal old) {
    super.didUpdateWidget(old);
    final show = widget.child != null;
    if (show) _last = widget.child;
    if (show == (old.child != null)) return;
    if (MediaQuery.disableAnimationsOf(context) || !TickerMode.of(context)) {
      _shown.value = show ? 1 : 0;
    } else {
      show ? _shown.forward() : _shown.reverse();
    }
  }

  @override
  void dispose() {
    _size.dispose();
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final going = widget.child == null;
    return AnimatedBuilder(
      animation: _shown,
      builder: (_, child) => _shown.isDismissed ? const SizedBox() : child!,
      child: IgnorePointer(
        ignoring: going,
        child: ExcludeSemantics(
          excluding: going,
          child: SizeTransition(
            sizeFactor: _size,
            axisAlignment: -1,
            child: FadeTransition(
                opacity: _size, alwaysIncludeSemantics: true, child: _last),
          ),
        ),
      ),
    );
  }
}

/// A box in a scroll view that is scrolled past: when its height changes, the
/// scroll position is corrected in the same frame, so what the master sees
/// does not move (BOOK-04, M-AC29).
class SliverKeepsPlace extends SingleChildRenderObjectWidget {
  const SliverKeepsPlace({super.key, super.child});

  @override
  RenderSliverToBoxAdapter createRenderObject(BuildContext context) =>
      _RenderSliverKeepsPlace();
}

class _RenderSliverKeepsPlace extends RenderSliverToBoxAdapter {
  double? _height;

  @override
  void performLayout() {
    super.performLayout();
    final before = _height;
    final height = _height = geometry!.scrollExtent;
    final offset = constraints.scrollOffset;
    if (before != null && before != height && offset > 0 && offset >= before) {
      geometry = SliverGeometry(scrollOffsetCorrection: height - before);
    }
  }
}
