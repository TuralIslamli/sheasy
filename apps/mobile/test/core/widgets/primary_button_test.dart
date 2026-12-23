import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/primary_button.dart';

import 'visual_check.dart';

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

  for (final dark in [false, true]) {
    final t = dark ? AppTokens.dark : AppTokens.light;

    Future<(Color, Color)> look(WidgetTester tester,
        {bool busy = false, VoidCallback? onPressed}) async {
      await tester.pumpWidget(MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        home: PrimaryButton(label: 'x', busy: busy, onPressed: onPressed),
      ));
      await tester.pump(const Duration(milliseconds: 300));
      final fill = tester
          .widget<Material>(find
              .descendant(
                  of: find.byType(FilledButton), matching: find.byType(Material))
              .first)
          .color!;
      return (
        fill,
        busy
            ? tester
                .widget<CircularProgressIndicator>(
                    find.byType(CircularProgressIndicator))
                .color!
            : textColor(tester, find.text('x')),
      );
    }

    testWidgets('TECH-117 AC1, AC2: the inactive look, dark: $dark',
        (tester) async {
      final (fill, label) = await look(tester);
      expect((fill, label), (t.accentFillDisabled, t.textOnAccentDisabled));
      for (final under in [t.bgScreen, t.bgSurface]) {
        expect(contrast(label, fill, under), greaterThanOrEqualTo(4.5));
      }
      if (dark) {
        expect(fill.toARGB32(), t.accentFill.withValues(alpha: 0.38).toARGB32());
        expect(label.toARGB32(), Colors.white.withValues(alpha: 0.6).toARGB32());
      }
    });

    testWidgets('TECH-117 AC3: active and busy as before, dark: $dark',
        (tester) async {
      final active = (t.accentFill, t.textOnAccent);
      expect(await look(tester, onPressed: () {}), active);
      expect(await look(tester, busy: true, onPressed: () {}), active);
      expect(await look(tester, busy: true), active);
    });
  }
}
