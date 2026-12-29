import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/features/onboarding/presentation/name_step.dart';
import 'package:sheasy/features/onboarding/presentation/onboarding_flow.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';

import '../../core/api/fake_backend.dart';
import '../../test_me.dart';
import '../auth/auth_harness.dart';

const reserved = 'Bu ad istifadə edilə bilməz. Başqa ad yazın';
const invalid = 'Ad 2–60 hərfdən ibarət olmalıdır';

FakeBackend nameError(String code) => FakeBackend((o) async => (
      400,
      {
        ...err('VALIDATION_ERROR'),
        'details': {
          'fields': [
            {'field': 'displayName', 'code': code}
          ]
        },
      }
    ));

Future<void> submit(WidgetTester tester, Finder name, String button) async {
  await tester.enterText(name, 'Sheasy Studio');
  await settle(tester, 2);
  await tester.tap(find.text(button));
  await settle(tester, 6);
}

void main() {
  for (final (code, text) in [('reserved', reserved), ('pattern', invalid)]) {
    testWidgets('onboarding: displayName $code', (tester) async {
      await pumpAuth(tester, nameError(code),
          home: const OnboardingFlow(),
          me: testMe.copyWith(
              profile: testMe.profile.copyWith(
                  displayName: null, contactPhone: null, sectors: const []),
              bookingReadiness: const BookingReadiness(
                  ready: false, missing: ['working_hours'])),
          size: const Size(390, 1000));
      await tester.tap(find.text('Keç'));
      await settle(tester, 6);
      await submit(
          tester,
          find
              .descendant(
                  of: find.byType(NameStep), matching: find.byType(TextField))
              .first,
          'Davam et');
      expect(find.text(text), findsOneWidget);
      await drain(tester);
    });

    testWidgets('profile edit: displayName $code', (tester) async {
      await pumpAuth(tester, nameError(code),
          home: const ProfileEditScreen(),
          me: testMe,
          size: const Size(390, 1000));
      await settle(tester, 4);
      await submit(tester, find.byType(TextField).first, 'Saxla');
      expect(find.text(text), findsOneWidget);
      await drain(tester);
    });
  }

  testWidgets('profile edit: 429 → err_rate_limited', (tester) async {
    final fake = FakeBackend((o) async => (429, err('RATE_LIMITED')));
    await pumpAuth(tester, fake,
        home: const ProfileEditScreen(),
        me: testMe,
        size: const Size(390, 1000));
    await settle(tester, 4);
    await submit(tester, find.byType(TextField).first, 'Saxla');
    expect(find.text('Çox sayda sorğu. Sonra yenidən cəhd edin'), findsOneWidget);
    await drain(tester);
  });
}
