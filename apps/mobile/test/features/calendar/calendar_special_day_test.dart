// FB-10 rules 34–36: the marker and the hours row in the Calendar.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_cell.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_hours_row.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';

import '../../core/widgets/visual_check.dart';
import '../auth/auth_harness.dart';
import '../schedule/schedule_harness.dart' hide conflict;
import '../schedule/special_day_harness.dart';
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
          if (c.isSpecial) c.dayNumber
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
    expect(find.bySemanticsLabel('24 dekabr, cümə axşamı, xüsusi saatlar'), findsWidgets);
    await t.tap(find.text('Ayı göstər'));
    await t.pumpAndSettle();
    expect(find.bySemanticsLabel('24 dekabr, cümə axşamı, xüsusi saatlar'), findsWidgets);
    expect(marked(t), {24});
    handle.dispose();
  });

  testWidgets('the row of the selected day', (t) async {
    await pumpScreen(t,
        api: api(daysOff: [dayOff('d1', '2026-12-26', '2026-12-26')]),
        home: CalendarScreen(clock: clock));
    Finder inRow(String text) =>
        find.descendant(of: find.byType(DayHoursRow), matching: find.text(text));

    expect(inRow('10:00\u00a0–\u2060\u00a019:00'), findsOneWidget); // today
    expect(inRow('İş saatları'), findsOneWidget);
    await select(t, 24);
    expect(inRow('10:00\u00a0–\u2060\u00a017:00 · fasilə 13:00\u00a0–\u2060\u00a015:00'), findsOneWidget);
    expect(inRow('Bu tarix üçün xüsusi saatlar'), findsOneWidget);
    await select(t, 25);
    expect(inRow('10:00\u00a0–\u2060\u00a019:00 · fasilə 13:00\u00a0–\u2060\u00a014:00'), findsOneWidget);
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
    expect(find.byType(StaleNotice), findsOneWidget);
  });

  // Entry point B.
  testWidgets('«Dəyiş» → the editor of the day → the marker and the hours',
      (t) async {
    final handle = t.ensureSemantics();
    final backend = ScheduleApi();
    await pumpAuth(t, backend.fake,
        home: Scaffold(body: CalendarScreen(clock: testToday)),
        size: const Size(390, 1600),
        overrides: [
          bakuTodayProvider.overrideWithValue(testToday),
          secureCacheProvider.overrideWithValue(NoCache()),
        ]);
    await tapText(t, 'Ayı göstər');
    await select(t, 24);
    final row = find.byType(DayHoursRow);
    expect(t.getSize(row).height, greaterThanOrEqualTo(44));
    expect(
        t.getSemantics(find.text('Dəyiş')),
        matchesSemantics(
            label: '10:00\u00a0–\u2060\u00a019:00 · fasilə 13:00\u00a0–\u2060\u00a014:00\nİş saatları\nDəyiş',
            isButton: true,
            isFocusable: true,
            hasTapAction: true,
            hasFocusAction: true));
    await tapText(t, 'Dəyiş');
    expect(find.text('24 dekabr, cümə axşamı'), findsOneWidget);
    await shortenThursday(t);
    await tapText(t, 'Saxla');
    expect(backend.writes, ['PUT /v1/me/special-days/2026-12-24']);
    expect(find.text('10:00\u00a0–\u2060\u00a017:00 · fasilə 13:00\u00a0–\u2060\u00a015:00'), findsOneWidget);
    expect(marked(t), {24});
    handle.dispose();
    await drain(t);
  });

  testWidgets('past 365 days: the hours without «Dəyiş»', (t) async {
    await pumpScreen(t, api: api(), home: CalendarScreen(clock: clock));
    await t.tap(find.text('Ayı göstər'));
    await t.pumpAndSettle();
    for (var i = 0; i < 12; i++) {
      await t.tap(find.byIcon(LucideIcons.chevronRight).first);
      await t.pumpAndSettle();
    }
    await select(t, 22); // 22.12.2027 = today + 365
    expect(find.text('Dəyiş'), findsOneWidget);
    await select(t, 23);
    expect(find.byType(DayHoursRow), findsOneWidget);
    expect(find.text('Dəyiş'), findsNothing);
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

  for (final scale in [1.0, 1.2, 1.3, 2.0]) {
    testWidgets('RU, 320 pt, text ×$scale: no interval is torn', (t) async {
      await pumpScreen(t,
          api: api(),
          locale: const Locale('ru'),
          size: const Size(320, 1400),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: CalendarScreen(clock: DateTime.utc(2026, 12, 24, 6)),
            ),
          ));
      await loadInter(t);
      expect(t.takeException(), isNull);
      final row = find.byType(DayHoursRow);
      final hours = find.descendant(
          of: row, matching: find.textContaining('10:00'));
      expectOneLine(t, hours, '10:00\u00a0–\u2060\u00a017:00');
      expectOneLine(t, hours, 'перерыв');
      expectOneLine(t, hours, '13:00\u00a0–\u2060\u00a015:00');
      final change = t.getRect(find.text('Изменить'));
      final caption = t.getRect(find.text('Особые часы на этот день'));
      if (scale > 1.2) {
        expect(change.left, caption.left);
        expect(change.top - caption.bottom, 8);
      } else {
        expect(change.left, greaterThan(caption.right));
      }
      // The whole row is still the button.
      await t.tapAt(t.getTopLeft(row) + const Offset(24, 24));
      await t.pumpAndSettle();
      expect(find.text('24 декабря, четверг'), findsOneWidget);
    });
  }

  testWidgets('the month legend names both marks, 320 pt, text ×2', (t) async {
    await pumpScreen(t,
        api: api(),
        size: const Size(320, 1400),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: CalendarScreen(clock: clock),
          ),
        ));
    await loadInter(t);
    await t.tap(find.text('Ayı göstər'));
    await t.pumpAndSettle();
    final off = find.text('İstirahət günləri'), hours = find.text('Xüsusi saatlar');
    expect(t.getTopLeft(hours).dy, greaterThan(t.getTopLeft(off).dy));
    for (final text in [off, hours]) {
      expectOneLine(t, text, t.widget<Text>(text).data!);
    }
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
