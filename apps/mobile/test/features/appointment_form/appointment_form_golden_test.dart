// Golden for the form (UI-26 DoD). Excluded from CI like the other goldens:
// run on macOS with `flutter test --update-goldens test/features/appointment_form`.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';

import '../auth/auth_harness.dart';
import 'appointment_form_test.dart' show api, now;

void main() {
  setUpAll(initBakuTime);
  for (final dark in [false, true]) {
    testWidgets('AppointmentFormSheet · ${dark ? 'dark' : 'light'}', (tester) async {
      await pumpAuth(tester, api(),
          dark: dark,
          size: const Size(390, 1100),
          home: Scaffold(body: AppointmentFormSheet(now: now)));
      await expectLater(find.byType(AppointmentFormSheet),
          matchesGoldenFile('goldens/appointment_form_${dark ? 'dark' : 'light'}.png'));
      await drain(tester);
    });
  }
}
