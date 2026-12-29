// Golden for the form (UI-26 DoD). Excluded from CI like the other goldens:
// run on macOS with `flutter test --update-goldens test/features/appointment_form`.
import 'package:flutter/material.dart';
import 'package:flutter_native_contact_picker/model/contact.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/appointment_form/presentation/client_picker.dart';

import '../auth/auth_harness.dart';
import 'appointment_form_test.dart' show api, now;

void main() {
  setUpAll(initBakuTime);
  for (final dark in [false, true]) {
    final theme = dark ? 'dark' : 'light';
    // Search state with «Kontaktlardan seç» (FB-06).
    testWidgets('AppointmentFormSheet · $theme', (tester) async {
      await pumpAuth(tester, api(),
          dark: dark,
          size: const Size(390, 1100),
          home: Scaffold(body: AppointmentFormSheet(now: now)));
      await expectLater(find.byType(AppointmentFormSheet),
          matchesGoldenFile('goldens/appointment_form_$theme.png'));
      await drain(tester);
    });

    // FB-06: a foreign contact number → NewClient card with the hint.
    testWidgets('AppointmentFormSheet · contact not +994 · $theme', (tester) async {
      await pumpAuth(tester, api(),
          dark: dark,
          size: const Size(390, 1100),
          overrides: [
            contactPickerProvider.overrideWithValue(() async =>
                Contact(fullName: 'Ivan Petrov', selectedPhoneNumber: '+7 916 123 45 67')),
          ],
          home: Scaffold(body: AppointmentFormSheet(now: now)));
      await tester.tap(find.text('Kontaktlardan seç'));
      await settle(tester, 4);
      await expectLater(find.byType(AppointmentFormSheet),
          matchesGoldenFile('goldens/appointment_form_contact_hint_$theme.png'));
      await drain(tester);
    });
  }
}
