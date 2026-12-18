import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/features/auth/presentation/sign_in_screen.dart';
import 'package:sheasy/features/auth/presentation/widgets/legal_accept_line.dart';
import 'package:sheasy/features/legal/domain/legal_document.dart';
import 'package:sheasy/features/legal/presentation/legal_document_screen.dart';
import 'package:sheasy/features/settings/presentation/settings_screen.dart';

import '../auth/auth_harness.dart';
import 'legal_harness.dart';

Future<void> tapLink(WidgetTester tester, String text) async {
  TextSpan? hit;
  for (final r in tester.widgetList<RichText>(find.descendant(
      of: find.byType(LegalAcceptLine), matching: find.byType(RichText)))) {
    r.text.visitChildren((s) {
      if (s is TextSpan && s.text == text) hit = s;
      return hit == null;
    });
  }
  (hit!.recognizer! as TapGestureRecognizer).onTap!();
  await settle(tester);
}

Finder appBarTitle(String text) =>
    find.descendant(of: find.byType(AppBar), matching: find.text(text));

Future<void> pumpDoc(WidgetTester tester, LegalDoc doc, String lang,
        {String? text, bool dark = true, Size size = const Size(390, 844)}) =>
    pumpAuth(tester, backend(),
        locale: Locale(lang),
        dark: dark,
        size: size,
        home: text == null
            ? LegalDocumentScreen(doc: doc)
            : DefaultAssetBundle(
                bundle: StringBundle(text),
                child: LegalDocumentScreen(doc: doc)));

void main() {
  testWidgets('AC-S1/AC-P1: Sign-in «İstifadə şərtləri» → terms_az, no request, '
      'no log', (tester) async {
    final fake = backend();
    await pumpAuth(tester, fake);
    final before = fake.requests.length;
    final logs = <String>[];
    final old = debugPrint;
    debugPrint = (m, {wrapWidth}) => logs.add(m ?? '');
    await tapLink(tester, 'İstifadə şərtləri');
    debugPrint = old; // before the test ends: the binding checks it

    expect(find.byType(LegalDocumentScreen), findsOneWidget);
    expect(appBarTitle('İstifadə şərtləri'), findsOneWidget);
    expect(find.text(firstHeading(bundled(LegalDoc.terms, 'az'))), findsOneWidget);
    expect(fake.requests.length, before, reason: 'no HTTP request');
    expect(logs.where((m) => m.contains('legal') || m.contains('http')), isEmpty);
    await drain(tester);
  });

  testWidgets('AC-S7: back returns to Sign-in; legal is not reloaded; '
      'system back too', (tester) async {
    final fake = backend();
    await pumpAuth(tester, fake);
    await tapLink(tester, 'Məxfilik siyasəti');
    expect(appBarTitle('Məxfilik siyasəti'), findsOneWidget);

    await tester.tap(find.byType(BackButton)); // app bar arrow
    await settle(tester);
    expect(find.byType(LegalDocumentScreen), findsNothing);
    expect(find.byType(SignInScreen), findsOneWidget);

    await tapLink(tester, 'İstifadə şərtləri');
    // Android system back.
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter/navigation',
        const JSONMethodCodec()
            .encodeMethodCall(const MethodCall('popRoute')),
        (_) {});
    await settle(tester);
    expect(find.byType(LegalDocumentScreen), findsNothing);
    expect(fake.count('/v1/public/legal'), 1);
    await drain(tester);
  });

  testWidgets('AC-S2: Settings → «Политика конфиденциальности» (RU) → '
      'privacy_ru', (tester) async {
    await pumpAuth(tester, backend(),
        locale: const Locale('ru'),
        size: const Size(390, 1600),
        home: const Scaffold(body: SettingsScreen()));
    await tester.tap(find.text('Политика конфиденциальности'));
    await settle(tester);

    expect(appBarTitle('Политика конфиденциальности'), findsOneWidget);
    expect(find.text(firstHeading(bundled(LegalDoc.privacy, 'ru'))),
        findsOneWidget);
    await drain(tester);
  });

  testWidgets('AC-S2: Settings → «İstifadə şərtləri» (AZ) opens the screen',
      (tester) async {
    await pumpAuth(tester, backend(),
        size: const Size(390, 1600),
        home: const Scaffold(body: SettingsScreen()));
    await tester.tap(find.text('İstifadə şərtləri'));
    await settle(tester);
    expect(appBarTitle('İstifadə şərtləri'), findsOneWidget);
    await drain(tester);
  });

  for (final doc in LegalDoc.values) {
    testWidgets('AC-S3: EN → ${doc.name}_en', (tester) async {
      await pumpDoc(tester, doc, 'en');
      expect(
          appBarTitle(doc == LegalDoc.terms ? 'Terms of Use' : 'Privacy Policy'),
          findsOneWidget);
      expect(find.text(firstHeading(bundled(doc, 'en'))), findsOneWidget);
      await drain(tester);
    });
  }

  for (final (lang, draft, version) in [
    ('az', 'Layihə', 'Versiya: 01.12.2026'),
    ('ru', 'Черновик', 'Версия: 01.12.2026'),
    ('en', 'Draft', 'Version: 01.12.2026'),
  ]) {
    testWidgets('AC-S4/S5: $lang — draft badge and version line',
        (tester) async {
      await pumpDoc(tester, LegalDoc.terms, lang);
      expect(find.text(draft), findsOneWidget);
      expect(find.text(version), findsOneWidget);
      await drain(tester);
    });
  }

  testWidgets('AC-S4: no @status draft → no badge; blocks rendered',
      (tester) async {
    await pumpDoc(tester, LegalDoc.terms, 'az',
        text: '@version 2027-01-05\n## A\ntext\n- item');
    expect(find.text('Layihə'), findsNothing);
    expect(find.text('Versiya: 05.01.2027'), findsOneWidget);
    expect(find.text('A'), findsOneWidget);
    expect(find.text('text'), findsOneWidget);
    expect(find.text('item'), findsOneWidget);
    expect(find.text('•'), findsOneWidget);
    await drain(tester);
  });

  for (final dark in [false, true]) {
    testWidgets('AC-S8: 320 × 568, text ×2, ${dark ? 'dark' : 'light'} — no '
        'overflow, scrolls to the last section', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpDoc(tester, LegalDoc.privacy, 'az',
          dark: dark, size: const Size(320, 568));
      await tester.scrollUntilVisible(
          find.text(lastHeading(bundled(LegalDoc.privacy, 'az'))), 250,
          scrollable: find.byType(Scrollable).last, maxScrolls: 200);
      expect(tester.takeException(), isNull);
      await drain(tester);
    });
  }

  testWidgets('the asset key follows the app language', (tester) async {
    final bundle = StringBundle(shortDoc);
    await pumpAuth(tester, backend(),
        locale: const Locale('en'),
        home: DefaultAssetBundle(
            bundle: bundle,
            child: const LegalDocumentScreen(doc: LegalDoc.privacy)));
    expect(bundle.keys, ['assets/legal/privacy_en.txt']);
    await drain(tester);
  });
}
