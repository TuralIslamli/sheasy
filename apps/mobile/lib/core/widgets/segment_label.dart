import 'dart:math';

import 'package:flutter/material.dart';

/// Label of one segment of a switch: one line of the current text scale high,
/// all [labels] of the switch painted at one size — the largest at which every
/// one of them fits its segment, never above the text scale (D-302).
class SegmentLabel extends StatelessWidget {
  const SegmentLabel(this.label,
      {super.key, required this.labels, required this.style});

  final String label;

  /// Every label of the switch, in segments of equal width.
  final List<String> labels;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return ConstrainedBox(
      constraints: BoxConstraints(
          minHeight: scaler.scale(style.fontSize!) * style.height!),
      // Children of one width are shrunk by one factor.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: _widest(context, scaler),
          child: Center(
              heightFactor: 1,
              child: Text(label, softWrap: false, style: style)),
        ),
      ),
    );
  }

  double _widest(BuildContext context, TextScaler scaler) {
    // The style [Text] draws with.
    var drawn = DefaultTextStyle.of(context).style.merge(style);
    if (MediaQuery.boldTextOf(context)) {
      drawn = drawn.copyWith(fontWeight: FontWeight.bold);
    }
    final painter = TextPainter(
        textDirection: Directionality.of(context), textScaler: scaler);
    var widest = 0.0;
    for (final l in labels) {
      painter
        ..text = TextSpan(text: l, style: drawn)
        ..layout();
      widest = max(widest, painter.width);
    }
    painter.dispose();
    return widest;
  }
}
