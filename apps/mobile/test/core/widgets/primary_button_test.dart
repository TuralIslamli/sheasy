import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/core/widgets/primary_button.dart';

void main() {
  testWidgets('TECH-81 N2: a two-line label is centred', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      home: Center(
        child: SizedBox(
          width: 150,
          child: PrimaryButton(
              label: 'Tamamla · 10 000 ₼', busy: false, onPressed: () {}),
        ),
      ),
    ));
    expect(tester.getSize(find.byType(PrimaryButton)).height, greaterThan(56));
    final p = tester.renderObject<RenderParagraph>(find.descendant(
        of: find.byType(PrimaryButton), matching: find.byType(RichText)));
    expect(p.textAlign, TextAlign.center);
  });

  for (final busy in [false, true]) {
    testWidgets('TECH-107 AC18: disabled${busy ? ' while saving' : ''}: '
        '${busy ? 'nothing' : 'onBlocked'}', (tester) async {
      var taps = 0;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: PrimaryButton(
            label: 'x',
            busy: busy,
            onPressed: null,
            onBlocked: () => taps++,
            blockedReason: 'why'),
      ));
      await tester.tap(find.byType(PrimaryButton));
      expect(taps, busy ? 0 : 1);
      expect(tester.getSemantics(find.byType(FilledButton)),
          containsSemantics(hint: busy ? '' : 'why'));
    });
  }
}
