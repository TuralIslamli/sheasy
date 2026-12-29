// TECH-16 QA: LabeledTextField counter — flag on (code points) vs default
// (Flutter grapheme counter, unchanged for notes fields).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/core/widgets/labeled_text_field.dart';

const fam = '👨‍👩‍👧'; // 1 grapheme, 5 code points

Future<TextEditingController> pump(WidgetTester tester,
    {int? maxLength, bool codePoints = false, List<TextInputFormatter>? formatters,
    bool dark = false, Locale locale = const Locale('en')}) async {
  final c = TextEditingController();
  addTearDown(c.dispose);
  await tester.pumpWidget(MaterialApp(
    theme: dark ? AppTheme.dark : AppTheme.light,
    locale: locale,
    supportedLocales: const [Locale('az'), Locale('ru'), Locale('en')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: Scaffold(
      body: LabeledTextField(
        label: 'Label',
        controller: c,
        onChanged: (_) {},
        maxLength: maxLength,
        maxLengthInCodePoints: codePoints,
        inputFormatters: formatters,
      ),
    ),
  ));
  return c;
}

void main() {
  testWidgets('default: grapheme counter as before (family emoji = 1/500)',
      (tester) async {
    await pump(tester, maxLength: 500);
    await tester.enterText(find.byType(TextField), fam);
    await tester.pump();
    expect(find.text('1/500'), findsOneWidget);
  });

  testWidgets('default: no maxLength → no counter, no limit', (tester) async {
    final c = await pump(tester);
    await tester.enterText(find.byType(TextField), 'a' * 2000);
    await tester.pump();
    expect(c.text.length, 2000);
    expect(find.textContaining('/'), findsNothing);
  });

  testWidgets('default: grapheme limit still enforced (500 emoji allowed)',
      (tester) async {
    final c = await pump(tester, maxLength: 5);
    await tester.enterText(find.byType(TextField), fam * 6);
    await tester.pump();
    expect(c.text, fam * 5);
  });

  testWidgets('caller inputFormatters still applied (flag off and on)',
      (tester) async {
    final digits = [FilteringTextInputFormatter.digitsOnly];
    var c = await pump(tester, formatters: digits);
    await tester.enterText(find.byType(TextField), 'a1b2');
    expect(c.text, '12');
    c = await pump(tester, maxLength: 3, codePoints: true, formatters: digits);
    await tester.enterText(find.byType(TextField), 'a1b2c3d4');
    expect(c.text, '123');
  });

  testWidgets('flag on: counter in code points, updates on controller change',
      (tester) async {
    final c = await pump(tester, maxLength: 60, codePoints: true);
    expect(find.text('0/60'), findsOneWidget);
    await tester.enterText(find.byType(TextField), fam);
    await tester.pump();
    expect(find.text('5/60'), findsOneWidget);
    c.text = 'abc'; // programmatic (e.g. edit an existing day off)
    await tester.pump();
    expect(find.text('3/60'), findsOneWidget);
  });

  testWidgets('flag on: screen reader hears remaining characters', (tester) async {
    final h = tester.ensureSemantics();
    await pump(tester, maxLength: 60, codePoints: true);
    await tester.enterText(find.byType(TextField), fam);
    await tester.pump();
    expect(find.bySemanticsLabel('55 characters remaining'), findsOneWidget);
    h.dispose();
  });

  testWidgets('flag on: AZ semantics label is localized', (tester) async {
    final h = tester.ensureSemantics();
    await pump(tester, maxLength: 60, codePoints: true, locale: const Locale('az'));
    await tester.enterText(find.byType(TextField), 'a' * 60);
    await tester.pump();
    final az = MaterialLocalizations.of(tester.element(find.byType(TextField)));
    expect(az.remainingTextFieldCharacterCount(0), isNot(contains('characters')));
    expect(find.bySemanticsLabel(az.remainingTextFieldCharacterCount(0)),
        findsOneWidget);
    h.dispose();
  });

  testWidgets('flag on, dark theme: 60/60 shown, 61st char rejected',
      (tester) async {
    final c = await pump(tester, maxLength: 60, codePoints: true, dark: true);
    await tester.enterText(find.byType(TextField), 'ş' * 61);
    await tester.pump();
    expect(c.text, 'ş' * 60);
    expect(find.text('60/60'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('flag off: no per-keystroke rebuild wrapper, as before',
      (tester) async {
    await pump(tester, maxLength: 500);
    expect(find.byType(ValueListenableBuilder<TextEditingValue>), findsNothing);
    await pump(tester, maxLength: 60, codePoints: true);
    expect(find.byType(ValueListenableBuilder<TextEditingValue>), findsOneWidget);
  });
}
