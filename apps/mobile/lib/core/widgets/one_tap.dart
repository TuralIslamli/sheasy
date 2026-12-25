import 'dart:async';

import 'package:flutter/widgets.dart';

/// Every button that sends a request goes through this (TECH-114). A press is
/// ignored until the future of the one before is done, and while the route of
/// the button is still coming in or is no longer on top: a quick second tap
/// must not confirm a step the master has not seen yet.
class OneTap extends StatefulWidget {
  const OneTap({super.key, required this.onTap, required this.builder});

  final FutureOr<void> Function()? onTap;
  final Widget Function(VoidCallback? onTap) builder;

  @override
  State<OneTap> createState() => _OneTapState();
}

class _OneTapState extends State<OneTap> {
  bool _running = false;

  Future<void> _tap() async {
    final route = ModalRoute.of(context);
    final seen =
        route == null || route.isCurrent && route.animation!.isCompleted;
    if (_running || !seen) return;
    _running = true;
    try {
      await widget.onTap!();
    } finally {
      _running = false;
    }
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(widget.onTap == null ? null : _tap);
}
