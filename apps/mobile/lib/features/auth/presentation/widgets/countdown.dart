import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Rebuilds every second until [deadline]; computed from the clock, so it is
/// right after the app comes back from the background (A2 §7).
class Countdown extends StatefulWidget {
  const Countdown({
    super.key,
    required this.deadline,
    required this.builder,
    this.onDone,
  });

  final DateTime deadline;
  final Widget Function(BuildContext context, Duration left) builder;
  final VoidCallback? onDone;

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  Timer? _timer;

  Duration get _left {
    final d = widget.deadline.difference(clock.now());
    return d.isNegative ? Duration.zero : d;
  }

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(Countdown old) {
    super.didUpdateWidget(old);
    if (old.deadline != widget.deadline) _start();
  }

  void _start() {
    _timer?.cancel();
    if (_left == Duration.zero) {
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.onDone?.call());
      return;
    }
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() {});
      if (_left == Duration.zero) {
        t.cancel();
        widget.onDone?.call();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _left);
}

/// `{time}` of `retry_in`: < 60 min → m:ss; else «{h} saat {m} dəq» (A2 §7).
String formatRetryTime(AppLocalizations l, Duration d) {
  final secs = (d.inMilliseconds / 1000).ceil();
  if (secs < 3600) {
    return '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}';
  }
  return l.duration_hm(secs ~/ 3600, (secs % 3600) ~/ 60);
}

/// Deadline from `Retry-After`, or [fallback] when the header is missing.
DateTime retryDeadline(Duration? retryAfter, Duration fallback) =>
    clock.now().add(retryAfter ?? fallback);
