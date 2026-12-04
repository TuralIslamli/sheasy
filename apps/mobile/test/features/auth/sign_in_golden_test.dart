// Golden tests (A2 §6, UI-21 DoD). Excluded from CI like the other goldens:
// run on macOS with `flutter test --update-goldens test/features/auth`.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/features/auth/presentation/widgets/social_sign_in_button.dart';

import 'auth_harness.dart';

void main() {
  for (final dark in [false, true]) {
    final theme = dark ? 'dark' : 'light';

    testWidgets('SocialSignInButton email · $theme', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(children: [
              SocialSignInButton(
                  variant: SocialSignInVariant.email,
                  label: 'E-poçt ilə davam et',
                  onPressed: () {}),
              const SizedBox(height: 12),
              const SocialSignInButton(
                  variant: SocialSignInVariant.email,
                  label: 'E-poçt ilə davam et',
                  onPressed: null),
              const SizedBox(height: 12),
              SocialSignInButton(
                  variant: SocialSignInVariant.email,
                  label: 'E-poçt ilə davam et',
                  onPressed: () {},
                  busy: true),
            ]),
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 300));
      await expectLater(find.byType(Scaffold),
          matchesGoldenFile('goldens/social_sign_in_button_$theme.png'));
    });

    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      testWidgets('SignInScreen · $theme · ${platform.name}', (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        await tester.binding.setSurfaceSize(const Size(390, 844));
        await pumpAuth(tester, backend(), dark: dark);
        await expectLater(find.byType(MaterialApp),
            matchesGoldenFile('goldens/sign_in_${theme}_${platform.name}.png'));
        debugDefaultTargetPlatformOverride = null;
        await drain(tester);
      });
    }
  }
}
