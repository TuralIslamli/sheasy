import 'package:flutter/material.dart';

/// Wraps between words only. When a part held by no-break spaces is wider than
/// the line (EN, 320, 200 %), the text gets smaller, or «12» would become «1»
/// and «2» (M-AC47, 175-AC56).
class WholeWords extends StatelessWidget {
  const WholeWords(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final scaler = MediaQuery.textScalerOf(context);
        final size = style.fontSize!;
        var drawn = DefaultTextStyle.of(context).style.merge(style);
        if (MediaQuery.boldTextOf(context)) {
          drawn = drawn.copyWith(fontWeight: FontWeight.bold);
        }
        final painter = TextPainter(
            text: TextSpan(text: text, style: drawn),
            textDirection: Directionality.of(context),
            textScaler: scaler)
          ..layout();
        final part = painter.minIntrinsicWidth;
        painter.dispose();
        if (part <= box.maxWidth) return Text(text, style: style);
        // 1 less: the width is not quite in proportion to the size.
        final less = (box.maxWidth - 1) / part;
        return Text(text,
            // The scaler does not touch the space between letters.
            style: style.letterSpacing == null
                ? style
                : style.apply(letterSpacingFactor: less),
            textScaler: TextScaler.linear(scaler.scale(size) / size * less));
      });
}
