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
}
