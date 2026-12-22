// Golden tests of the email field and its hint (FB-14 DoD, TECH-64 M-12).
// Excluded from CI like the other goldens: run on macOS with
// `flutter test --update-goldens test/features/auth`.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'auth_harness.dart';
import 'email_hint_test.dart' show pumpEmail, type;

void main() {
  for (final dark in [false, true]) {
    final theme = dark ? 'dark' : 'light';
    for (final (look, input, leave) in [
      ('neutral', 'aynur', false),
      ('error', 'aynur', true),
      ('valid', 'aynur@gmail.com', false),
    ]) {
      testWidgets('email field · $look · $theme', (tester) async {
        await pumpEmail(tester, backend(), dark: dark);
        await type(tester, input);
        if (leave) FocusManager.instance.primaryFocus!.unfocus();
        await settle(tester, 2);
        await expectLater(find.byType(MaterialApp),
            matchesGoldenFile('goldens/email_field_${look}_$theme.png'));
        await drain(tester);
      });
    }
  }
}
