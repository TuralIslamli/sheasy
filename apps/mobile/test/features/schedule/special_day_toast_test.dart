// TECH-138, item 3: «online booking is open» is said only when it is.
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/api_providers.dart';

import '../../test_me.dart';
import '../auth/auth_harness.dart';
import 'schedule_harness.dart';
import 'special_day_harness.dart';

const _open = 'Yadda saxlanıldı. Online qeyd yeni saatlarla açıqdır';
const _saved = 'Yadda saxlanıldı';

MeResponse _notReady(String missing) => onboardedMe.copyWith(
    bookingReadiness: BookingReadiness(ready: false, missing: [missing]));

Future<void> _saveShorter(WidgetTester t) async {
  await moveHour(t, 'Bitmə', -2);
  await tapText(t, 'Saxla');
}

void main() {
  testWidgets('3.1: ready → «booking is open»', (t) async {
    await openDate(t, ScheduleApi(), thursday);
    await _saveShorter(t);
    expect(find.text(_open), findsOneWidget);
    await drain(t);
  });

  for (final missing in [
    'working_hours', 'services', 'contact_phone', 'display_name', //
    'booking_disabled',
  ]) {
    testWidgets('3.2: $missing → only «saved»', (t) async {
      await openDate(t, ScheduleApi(), thursday, me: _notReady(missing));
      await _saveShorter(t);
      expect(find.text(_saved), findsOneWidget);
      expect(find.text(_open), findsNothing);
      await drain(t);
    });
  }

  testWidgets('3.3: no profile → only «saved»', (t) async {
    await openDate(t, ScheduleApi(), thursday,
        overrides: [currentMeProvider.overrideWith((ref) => null)]);
    await _saveShorter(t);
    expect(find.text(_saved), findsOneWidget);
    expect(find.text(_open), findsNothing);
    await drain(t);
  });

  testWidgets('3.4: closing the date says «saved»', (t) async {
    await openDate(t, ScheduleApi(), thursday);
    await toggleWorking(t);
    await tapText(t, 'Saxla');
    expect(find.text(_saved), findsOneWidget);
    await drain(t);
  });

  testWidgets('3.4: back to the usual hours says «saved»', (t) async {
    await openDate(
        t, ScheduleApi(specialDays: [specialDay('2026-12-24')]), thursday);
    await tapText(t, 'Adi qrafikə qaytar');
    await tapText(t, 'Qaytar');
    expect(find.text(_saved), findsOneWidget);
    await drain(t);
  });
}
