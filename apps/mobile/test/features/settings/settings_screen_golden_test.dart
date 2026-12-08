import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/features/settings/presentation/settings_screen.dart';

import '../../core/api/fake_backend.dart';
import '../auth/auth_harness.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets('SettingsScreen golden — ${dark ? 'dark' : 'light'}', (tester) async {
      final fake = FakeBackend((o) async => (200, <String, Object>{}));
      await pumpAuth(tester, fake,
          home: const Scaffold(body: SettingsScreen()),
          dark: dark,
          size: const Size(390, 1400));
      await expectLater(find.byType(Scaffold),
          matchesGoldenFile('goldens/settings_${dark ? 'dark' : 'light'}.png'));
      await drain(tester);
    });
  }
}
