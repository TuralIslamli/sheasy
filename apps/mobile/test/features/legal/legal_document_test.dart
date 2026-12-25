import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/features/legal/domain/legal_document.dart';
import 'package:sheasy/features/legal/legal_versions.dart';

const _langs = ['az', 'ru', 'en'];

Future<String> _load(LegalDoc doc, String lang) =>
    rootBundle.loadString(LegalDocument.asset(doc, lang));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AC-S6: parser — header, heading, paragraph, empty line, bullet', () {
    final d = LegalDocument.parse(
        '@version 2026-12-01\n@status draft\n@unknown x\n## A\ntext\n\n- item\n@later [support email]');
    expect(d.version, '2026-12-01');
    expect(d.draft, isTrue);
    expect(d.blocks.map((b) => (b.kind, b.text)), [
      (LegalBlockKind.heading, 'A'),
      (LegalBlockKind.paragraph, 'text'),
      (LegalBlockKind.bullet, 'item'),
      (LegalBlockKind.paragraph, '@later [support email]'),
    ]);
    expect(LegalDocument.parse('@version 2026-12-01\n## A').draft, isFalse);
  });

  test('parser edge cases: CRLF, empty file, empty section', () {
    final crlf = LegalDocument.parse(
        '@version 2026-12-01\r\n@status draft\r\n## A\r\n- item\r\n');
    expect(crlf.version, '2026-12-01');
    expect(crlf.draft, isTrue);
    expect(crlf.blocks.map((b) => (b.kind, b.text)), [
      (LegalBlockKind.heading, 'A'),
      (LegalBlockKind.bullet, 'item'),
    ]);

    final empty = LegalDocument.parse('');
    expect(empty.version, '');
    expect(empty.draft, isFalse);
    expect(empty.blocks, isEmpty);

    // A heading with no content before the next one is kept as is.
    expect(
        LegalDocument.parse('@version 2026-12-01\n## A\n\n## B')
            .blocks
            .map((b) => b.text),
        ['A', 'B']);
  });

  test('AC-S3: asset by language; any other code → az', () {
    expect(LegalDocument.asset(LegalDoc.terms, 'en'), 'assets/legal/terms_en.txt');
    expect(LegalDocument.asset(LegalDoc.privacy, 'ru'), 'assets/legal/privacy_ru.txt');
    expect(LegalDocument.asset(LegalDoc.privacy, 'az'), 'assets/legal/privacy_az.txt');
    expect(LegalDocument.asset(LegalDoc.terms, 'tr'), 'assets/legal/terms_az.txt');
  });

  for (final doc in LegalDoc.values) {
    final expected = doc == LegalDoc.terms ? kTermsVersion : kPrivacyPolicyVersion;

    test('AC-T1/T2/T3: ${doc.name} — 3 languages load, same version and '
        'section count', () async {
      expect(expected, matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
      final headings = <int>{};
      for (final lang in _langs) {
        final d = LegalDocument.parse(await _load(doc, lang));
        expect(d.blocks, isNotEmpty, reason: lang);
        expect(d.version, expected, reason: lang);
        headings.add(d.blocks.where((b) => b.kind == LegalBlockKind.heading).length);
      }
      expect(headings, hasLength(1), reason: 'same number of ## headings');
      expect(headings.single, greaterThan(0));
    });

    test('AC-T4: ${doc.name} — no «Bir…» names, plan names or prices', () async {
      final banned = [
        RegExp(r'\bBir\p{L}', unicode: true),
        RegExp(r'\bPro\b'),
        RegExp(r'\bFree\b'),
        RegExp('premium', caseSensitive: false),
        RegExp(r'\d+\s*AZN|₼'),
      ];
      for (final lang in _langs) {
        final text = await _load(doc, lang);
        for (final r in banned) {
          expect(r.hasMatch(text), isFalse, reason: '$lang: ${r.pattern}');
        }
      }
    });
  }
}
