import 'dart:math';

import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';

/// Hours of the axis: 08–20, wider when the day does not fit. The span divides
/// by 4 so that the five labels are whole hours.
(int, int) timelineHours(DayState day) {
  var from = min(8, day.start.value ~/ 60);
  var to = max(20, (day.end.value / 60).ceil());
  while ((to - from) % 4 != 0) {
    to < 24 ? to++ : from--;
  }
  return (from, to);
}

/// Working period of a day with hatched breaks (FB-10 rule 23). Decoration:
/// the same hours are in the fields.
class DayTimeline extends StatelessWidget {
  const DayTimeline({super.key, required this.day});

  final DayState day;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final (from, to) = timelineHours(day);
    return ExcludeSemantics(
      child: Column(children: [
        CustomPaint(
          size: const Size(double.infinity, 28),
          painter: _TimelinePainter(
            start: day.start.value,
            end: day.end.value,
            breaks: [for (final b in day.breaks) (b.start.value, b.end.value)],
            from: from * 60,
            to: to * 60,
            t: t,
          ),
        ),
        const SizedBox(height: 2),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          for (var i = 0; i <= 4; i++)
            Text('${from + (to - from) ~/ 4 * i}'.padLeft(2, '0'),
                style: AppTextStyles.calendarWeekday()
                    .copyWith(color: t.textSecondary)),
        ]),
      ]),
    );
  }
}

class _TimelinePainter extends CustomPainter {
  const _TimelinePainter({
    required this.start,
    required this.end,
    required this.breaks,
    required this.from,
    required this.to,
    required this.t,
  });

  /// Minutes from midnight, as [from] and [to].
  final int start;
  final int end;
  final List<(int, int)> breaks;
  final int from;
  final int to;
  final AppTokens t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRRect(RRect.fromRectAndRadius(
        Offset.zero & size, const Radius.circular(AppRadius.sm)));
    canvas.drawPaint(Paint()..color = t.bgSurfaceRaised);
    Rect block(int a, int b) => Rect.fromLTRB(
        (a - from) / (to - from) * size.width,
        0,
        (b - from) / (to - from) * size.width,
        size.height);

    if (start < end) {
      final work = block(start, end);
      final edge = Paint()..color = t.textAccent;
      canvas
        ..drawRect(work, Paint()..color = t.bgAccentSubtle)
        ..drawRect(Rect.fromLTWH(work.left, 0, 2, size.height), edge)
        ..drawRect(Rect.fromLTWH(work.right - 2, 0, 2, size.height), edge);
    }
    final stripe = Paint()
      ..color = t.borderStrong
      ..strokeWidth = 2;
    for (final (a, b) in breaks) {
      final r = block(a, b);
      if (r.width <= 0) continue;
      canvas
        ..save()
        ..clipRect(r);
      for (var x = r.left - size.height; x < r.right; x += 7) {
        canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), stripe);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_TimelinePainter old) => true;
}
