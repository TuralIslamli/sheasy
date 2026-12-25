// Golden test (FB-02 DoD). Excluded from CI like the other goldens:
// run on macOS with `flutter test --update-goldens test/features/legal`.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/features/legal/domain/legal_document.dart';
import 'package:sheasy/features/legal/presentation/legal_document_screen.dart';

import '../auth/auth_harness.dart';
import 'legal_harness.dart';

void main() {
  for (final dark in [false, true]) {
    final theme = dark ? 'dark' : 'light';
    testWidgets('LegalDocumentScreen · $theme', (tester) async {
      await pumpAuth(tester, backend(),
          dark: dark,
          home: DefaultAssetBundle(
              bundle: StringBundle(shortDoc),
              child: const LegalDocumentScreen(doc: LegalDoc.terms)));
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('goldens/legal_document_$theme.png'));
      await drain(tester);
    });
  }
}
