import 'package:flutter/material.dart';

/// While a sheet or a dialog is still coming in, touches do nothing
/// (TECH-114): the second tap of a double tap lands on the dimmed area of the
/// window the first one opened, and would close it. One place for every
/// window: all of them open in the navigator of the app.
class OpeningWindow extends NavigatorObserver {
  final _opening = ValueNotifier(false);
  Route<dynamic>? _top;

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    _top = topRoute;
    final animation = topRoute is PopupRoute ? topRoute.animation : null;
    _opening.value = animation?.status == AnimationStatus.forward;
    if (animation == null || !_opening.value) return;
    // Once: a sheet pulled down and let go runs forward again.
    void done(AnimationStatus _) {
      animation.removeStatusListener(done);
      if (_top == topRoute) _opening.value = false;
    }

    animation.addStatusListener(done);
  }

  Widget guard(Widget child) => ValueListenableBuilder(
        valueListenable: _opening,
        builder: (_, opening, child) =>
            AbsorbPointer(absorbing: opening, child: child),
        child: child,
      );
}
