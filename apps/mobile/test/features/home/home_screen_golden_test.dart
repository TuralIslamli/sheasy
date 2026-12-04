import 'package:flutter_test/flutter_test.dart';

import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';

import '../calendar/appointments_harness.dart';

void main() {
  setUpAll(initBakuTime);

  final clock = DateTime(2026, 6, 5, 13);

  List<Map<String, Object?>> items() => [
        appt(
          id: 'g1',
          startsAt: '2026-06-05T10:00:00Z',
          endsAt: '2026-06-05T11:30:00Z',
          clientName: 'Könül Rəhimova',
          serviceName: 'Manikür + gel-lak',
          durationMinutes: 90,
          priceAmount: '60.00',
        ),
      ];

  testWidgets('HomeScreen golden — dark', (tester) async {
    final api = AppointmentsApi(items());
    await pumpScreen(tester, api: api, home: HomeScreen(clock: clock));
    await expectLater(
      find.byType(HomeScreen),
      matchesGoldenFile('goldens/home_screen_dark.png'),
    );
  }, skip: !_runGoldens);

  testWidgets('HomeScreen golden — light', (tester) async {
    final api = AppointmentsApi(items());
    await pumpScreen(
      tester,
      api: api,
      home: HomeScreen(clock: clock),
      dark: false,
    );
    await expectLater(
      find.byType(HomeScreen),
      matchesGoldenFile('goldens/home_screen_light.png'),
    );
  }, skip: !_runGoldens);
}

// Skipped by default; run with --dart-define=RUN_GOLDEN_TESTS=true
// --update-goldens and inspect before checking in.
const bool _runGoldens =
    bool.fromEnvironment('RUN_GOLDEN_TESTS', defaultValue: false);
