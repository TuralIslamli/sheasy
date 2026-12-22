import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/presentation/day_off_editor_sheet.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_cell.dart';
import 'package:sheasy/features/calendar/presentation/widgets/month_grid.dart';

import '../auth/auth_harness.dart';
import '../schedule/schedule_harness.dart';
import 'appointments_harness.dart';

/// UI-31 AC10 as decided in D-98: hatched cells in week and month, the
/// «İstirahət» label in the day header and the info banner, not in the cell.
void main() {
  setUpAll(initBakuTime);

  // Thursday 23 Apr 2026.
  final clock = DateTime(2026, 4, 23, 10);
  final daysOff = [
    {'id': 'd1', 'startDate': '2026-04-23', 'endDate': '2026-04-24', 'label': 'Məzuniyyət'},
  ];

  bool cellIsDayOff(WidgetTester t, int day) =>
      t.widgetList<DayCell>(find.byType(DayCell)).firstWhere((c) => c.dayNumber == day).isDayOff;

  testWidgets('week: day-off cells hatched; header pill and info banner', (tester) async {
    final api = AppointmentsApi([
      appt(id: 'a1', startsAt: '2026-04-23T06:00:00Z', endsAt: '2026-04-23T07:00:00Z'),
    ], daysOff: daysOff);
    await pumpScreen(tester, api: api, home: CalendarScreen(clock: clock));

    expect(cellIsDayOff(tester, 22), isFalse);
    expect(cellIsDayOff(tester, 23), isTrue);
    expect(cellIsDayOff(tester, 24), isTrue);
    expect(cellIsDayOff(tester, 25), isFalse);
    // Label only once: in the day header, never inside a week cell.
    expect(find.text('İstirahət'), findsOneWidget);
    expect(
        find.text('İstirahət günü — online qeyd bağlıdır. Bu gün üçün 1 qeyd qalıb, '
            'o ləğv edilməyib.'),
        findsOneWidget);
  });

  testWidgets('a day off without appointments: pill, no banner', (tester) async {
    await pumpScreen(tester,
        api: AppointmentsApi([], daysOff: daysOff), home: CalendarScreen(clock: clock));
    expect(find.text('İstirahət'), findsOneWidget);
    expect(find.textContaining('online qeyd bağlıdır'), findsNothing);
  });

  testWidgets('no days off: no markers', (tester) async {
    await pumpScreen(tester, api: AppointmentsApi([]), home: CalendarScreen(clock: clock));
    expect(tester.widgetList<DayCell>(find.byType(DayCell)).any((c) => c.isDayOff), isFalse);
    expect(find.text('İstirahət'), findsNothing);
  });

  testWidgets('month grid marks the range', (tester) async {
    await pumpScreen(tester,
        api: AppointmentsApi([]),
        home: Scaffold(
          body: MonthGrid(
            visibleMonth: DateTime(2026, 4),
            selectedDay: DateTime(2026, 4, 1),
            today: DateTime(2026, 4, 1),
            dotCounts: const {},
            onSelect: (_) {},
            isDayOff: (d) => d.day >= 23 && d.day <= 24,
          ),
        ));
    expect(cellIsDayOff(tester, 23), isTrue);
    expect(cellIsDayOff(tester, 24), isTrue);
    expect(cellIsDayOff(tester, 25), isFalse);
  });

  testWidgets('a day off saved in the editor marks the calendar date', (tester) async {
    final api = ScheduleApi();
    await pumpAuth(tester, api.fake,
        home: Scaffold(body: CalendarScreen(clock: testToday)),
        size: const Size(390, 1600),
        overrides: [
          bakuTodayProvider.overrideWithValue(testToday),
          secureCacheProvider.overrideWithValue(NoCache()),
        ]);
    expect(cellIsDayOff(tester, testToday.day), isFalse);

    unawaited(showDayOffEditorSheet(tester.element(find.byType(CalendarScreen))));
    await settle(tester);
    // Mode «Gün», today preselected.
    await tapText(tester, 'Saxla');

    expect(api.requests('POST', '/v1/me/days-off'), hasLength(1));
    expect(cellIsDayOff(tester, testToday.day), isTrue);
    await drain(tester);
  });
}
