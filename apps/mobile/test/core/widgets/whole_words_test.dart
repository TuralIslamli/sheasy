import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/widgets/whole_words.dart';

import 'visual_check.dart';

void main() {
  for (final (name, style) in [
    ('without', AppTextStyles.labelSmStrong()),
    ('with', AppTextStyles.titleSm()),
  ]) {
    testWidgets('a style $name letter spacing: the text shrinks to the line, no '
        'word is broken (TECH-175 item 9)', (t) async {
      const text = 'Next: tomorrow,\u00a014:30';
      expect(style.letterSpacing, name == 'with' ? isNotNull : isNull);
      Future<RenderParagraph> draw(double width) async {
        await t.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
              child: SizedBox(
                  width: width, child: WholeWords(text, style: style))),
        ));
        expect(t.takeException(), isNull);
        return t.renderObject(find.byType(RichText));
      }

      await draw(1000);
      await loadInter(t);
      final usual = await draw(1000);
      expect(usual.textScaler.scale(10), 10);
      final part = usual.getMinIntrinsicWidth(double.infinity);

      final width = part * .7;
      final p = await draw(width);
      expect(p.textScaler.scale(10), lessThan(10));
      expect(p.getMinIntrinsicWidth(double.infinity),
          inInclusiveRange(width - 2, width));
      final drawn = find.byType(WholeWords);
      expectOneLine(t, drawn, 'Next:');
      expectOneLine(t, drawn, 'tomorrow,\u00a014:30');
    });
  }
}
