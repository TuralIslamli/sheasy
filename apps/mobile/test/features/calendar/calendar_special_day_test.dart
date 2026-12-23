// FB-10 rules 34–36: the marker and the hours row in the Calendar.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_cell.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_hours_row.dart';

import '../../core/widgets/visual_check.dart';
import '../schedule/schedule_harness.dart' hide conflict;
import 'appointments_harness.dart';

void main() {
  setUpAll(initBakuTime);

  // Tuesday 22.12.2026, 10:00 in Baku.
  final clock = DateTime.utc(2026, 12, 22, 6);

  AppointmentsApi api({List<Map<String, Object?>> daysOff = const []}) =>
      AppointmentsApi([],
          daysOff: daysOff,
          specialDays: [specialDay('2026-12-24')],
          week: weekW(override: {5: whDay(5, breaks: [('13:00', '14:00')])}));

  Set<int> marked(WidgetTester t) => {
        for (final c in t.widgetList<DayCell>(find.byType(DayCell)))
          if (c.specialDate != null) c.dayNumber
      };

  Future<void> select(WidgetTester t, int day) async {
    await t.tap(find
        .byWidgetPredicate((w) => w is DayCell && w.dayNumber == day)
        .hitTestable()
        .first);
    await t.pumpAndSettle();
  }

  testWidgets('week and month mark the date, with a label', (t) async {
    final handle = t.ensureSemantics();
    await pumpScreen(t, api: api(), home: CalendarScreen(clock: clock));
    expect(marked(t), {24});
    expect(find.bySemanticsLabel('24 dekabr, xüsusi saatlar'), findsWidgets);
    await t.tap(find.text('Ayı göstər'));
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel('24 dekabr, xüsusi saatlar'), findsWidgets);
    expect(marked(t), {24});
    handle.dispose();
  });

  testWidgets('the row of the selected day', (t) async {
    await pumpScreen(t,
        api: api(daysOff: [dayOff('d1', '2026-12-26', '2026-12-26')]),
        home: CalendarScreen(clock: clock));
    Finder inRow(String text) =>
        find.descendant(of: find.byType(DayHoursRow), matching: find.text(text));

    expect(inRow('10:00 – 19:00'), findsOneWidget); // today
    expect(inRow('İş saatları'), findsOneWidget);
    await select(t, 24);
    expect(inRow('10:00 – 17:00 · fasilə 13:00 – 15:00'), findsOneWidget);
    expect(inRow('Bu gün üçün xüsusi saatlar'), findsOneWidget);
    await select(t, 25);
    expect(inRow('10:00 – 19:00 · fasilə 13:00 – 14:00'), findsOneWidget);
    for (final closed in [26, 27]) {
      await select(t, closed); // a day off, a closed Sunday
      expect(inRow('Bütün gün bağlı'), findsOneWidget);
      expect(inRow('İş saatları'), findsOneWidget);
    }
    await select(t, 21); // past
    expect(find.byType(DayHoursRow), findsNothing);
  });

  testWidgets('no week loaded → no row, not made-up hours', (t) async {
    await pumpScreen(t, api: api()..week = null, home: CalendarScreen(clock: clock));
    expect(marked(t), {24});
    expect(find.byType(DayHoursRow), findsNothing);
  });

  testWidgets('pull-to-refresh asks for the week and both lists again', (t) async {
    final backend = api();
    await pumpScreen(t, api: backend, home: CalendarScreen(clock: clock));
    int gets(String path) =>
        backend.fake.requests.where((r) => r.uri.path == path).length;
    const paths = ['/v1/me/special-days', '/v1/me/days-off', '/v1/me/working-hours'];
    expect(paths.map(gets), [1, 1, 1]);
    await t.fling(find.byType(ListView), const Offset(0, 400), 1000);
    await t.pumpAndSettle();
    expect(paths.map(gets), [2, 2, 2]);
  });

  for (final dark in [true, false]) {
    testWidgets('320 pt, text ×2: the row is not cut, dark: $dark', (t) async {
      await pumpScreen(t,
          api: api(),
          dark: dark,
          size: const Size(320, 1400),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: CalendarScreen(clock: DateTime.utc(2026, 12, 24, 6)),
            ),
          ));
      expect(t.takeException(), isNull);
      expectNotCut(t, find.byType(DayHoursRow));
    });
  }
}
