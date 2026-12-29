import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/navigation/main_tab.dart';
import 'package:sheasy/core/navigation/sheasy_fab.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_empty_state.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_cell.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_summary.dart';
import 'package:sheasy/features/calendar/presentation/widgets/online_badge.dart';
import 'package:sheasy/features/calendar/presentation/widgets/status_tabs.dart';

import 'appointments_harness.dart';

void main() {
  setUpAll(initBakuTime);

  // Thursday 23 Apr 2026 in Asia/Baku. 10:00 Baku = 06:00Z.
  final clock = DateTime(2026, 4, 23, 10);

  // 06:00Z = 10:00 Baku (90 min), 10:00Z = 14:00 Baku, online.
  List<Map<String, Object?>> todayItems() => [
        appt(
          id: 'a1',
          startsAt: '2026-04-23T06:00:00Z',
          endsAt: '2026-04-23T07:30:00Z',
          clientName: 'Könül Rəhimova',
          priceAmount: '60.00',
          durationMinutes: 90,
        ),
        appt(
          id: 'a2',
          startsAt: '2026-04-23T10:00:00Z',
          endsAt: '2026-04-23T10:45:00Z',
          clientName: 'Leyla Məmmədova',
          priceAmount: '30.00',
          source: 'online',
          bookedName: 'Leyla M.',
          phone: null,
        ),
      ];

  testWidgets('one list request with from=Mon, to=Sun on open (week view)',
      (tester) async {
    final api = AppointmentsApi(todayItems());
    await pumpScreen(tester, api: api, home: CalendarScreen(clock: clock));

    expect(api.getCount, 1);
    final q = api.lastListRequest!.uri.queryParameters;
    expect(q['from'], '2026-04-20'); // Monday
    expect(q['to'], '2026-04-26'); // Sunday
  });

  testWidgets('«today» is the Asia/Baku date, not the clock zone date',
      (tester) async {
    final api = AppointmentsApi([]);
    // Sunday 26 Apr 21:00Z = Monday 27 Apr 01:00 Baku → the next week.
    await pumpScreen(tester,
        api: api, home: CalendarScreen(clock: DateTime.utc(2026, 4, 26, 21)));

    final q = api.lastListRequest!.uri.queryParameters;
    expect(q['from'], '2026-04-27');
    expect(q['to'], '2026-05-03');
  });

  testWidgets('renders today appointments as cards', (tester) async {
    final api = AppointmentsApi(todayItems());
    await pumpScreen(tester, api: api, home: CalendarScreen(clock: clock));

    expect(find.byType(AppointmentCard), findsNWidgets(2));
    expect(find.text('Könül Rəhimova'), findsOneWidget);
    expect(find.text('Leyla Məmmədova'), findsOneWidget);
  });

  testWidgets('online appointment shows the Online badge, manual does not',
      (tester) async {
    final api = AppointmentsApi(todayItems());
    await pumpScreen(tester, api: api, home: CalendarScreen(clock: clock));

    // Exactly one of the two cards is online.
    expect(find.byType(OnlineBadge), findsOneWidget);
  });

  testWidgets('tz conversion: 06:00Z shows at 10:00 (Asia/Baku)',
      (tester) async {
    final api = AppointmentsApi(todayItems());
    await pumpScreen(tester, api: api, home: CalendarScreen(clock: clock));

    expect(find.textContaining('10:00'), findsWidgets);
  });

  testWidgets('duration localized in AZ: 1 saat 30 dəq', (tester) async {
    final api = AppointmentsApi(todayItems());
    await pumpScreen(tester, api: api, home: CalendarScreen(clock: clock));
    expect(find.text('1 saat 30 dəq'), findsOneWidget);
  });

  testWidgets('empty day shows the empty state', (tester) async {
    final api = AppointmentsApi([]); // no appointments at all
    await pumpScreen(tester, api: api, home: CalendarScreen(clock: clock));
    expect(find.byType(CalendarEmptyState), findsOneWidget);
  });

  testWidgets('status filter narrows the list', (tester) async {
    final api = AppointmentsApi(todayItems());
    await pumpScreen(tester, api: api, home: CalendarScreen(clock: clock));

    // Both of today's items are scheduled → "Tamamlandı" leaves the day empty.
    await tester.tap(find.text('Tamamlandı'));
    await tester.pumpAndSettle();
    expect(find.byType(CalendarEmptyState), findsOneWidget);
    expect(find.text('Könül Rəhimova'), findsNothing);
  });

  testWidgets('tapping a card opens the detail sheet', (tester) async {
    final api = AppointmentsApi(todayItems());
    await pumpScreen(tester, api: api, home: CalendarScreen(clock: clock));

    await tester.tap(find.text('Könül Rəhimova'));
    await tester.pumpAndSettle();

    expect(find.byType(AppointmentDetailSheet), findsOneWidget);
    // Service row label is present in the sheet.
    expect(find.text('Xidmət'), findsOneWidget);
  });

  testWidgets('day total is money of completed only (audit №4)',
      (tester) async {
    final api = AppointmentsApi([
      appt(
          id: 'c',
          startsAt: '2026-04-23T05:00:00Z',
          endsAt: '2026-04-23T06:00:00Z',
          status: 'completed',
          priceAmount: '60.50'),
      appt(
          id: 's',
          startsAt: '2026-04-23T07:00:00Z',
          endsAt: '2026-04-23T08:00:00Z',
          priceAmount: '30.25'),
      appt(
          id: 'n',
          startsAt: '2026-04-23T08:00:00Z',
          endsAt: '2026-04-23T09:00:00Z',
          status: 'no_show',
          priceAmount: '20.10'),
    ]);
    await pumpScreen(tester, api: api, home: CalendarScreen(clock: clock));

    Finder inSummary(String t) => find.descendant(
        of: find.byType(DaySummary), matching: find.textContaining(t));
    expect(inSummary('60,50'), findsOneWidget);
    expect(inSummary('110,85'), findsNothing); // all three
    expect(inSummary('90,75'), findsNothing); // completed + pending
  });

  for (final dayOff in [false, true]) {
    testWidgets('«+» opens the form on the selected day (audit №6), '
        'day off: $dayOff (AUD-08 AC11)', (tester) async {
      final api = AppointmentsApi([], daysOff: [
        if (dayOff) {'id': 'd', 'startDate': '2026-04-24', 'endDate': '2026-04-24'}
      ]);
      await pumpScreen(tester,
          api: api,
          home: Column(children: [
            Expanded(child: CalendarScreen(clock: clock)),
            const SheasyFab(),
          ]),
          overrides: [mainTabIndexProvider.overrideWith((ref) => 1)]);

      // The week strip and the month grid both hold a 24; tap the visible one.
      await tester.tap(find
          .byWidgetPredicate((w) => w is DayCell && w.dayNumber == 24)
          .hitTestable());
      await tester.pumpAndSettle();
      expect(tester.widget<DaySummary>(find.byType(DaySummary)).isDayOff, dayOff);
      await tester.tap(find.byType(SheasyFab));
      await tester.pumpAndSettle();

      final form = find.byType(AppointmentFormSheet);
      expect(form, findsOneWidget);
      String day(int d) => DateFormat('d MMMM', 'az').format(DateTime(2026, 4, d));
      expect(find.descendant(of: form, matching: find.text(day(24))),
          findsOneWidget);
      expect(find.descendant(of: form, matching: find.text(day(23))),
          findsNothing);
    });
  }

  testWidgets('month arrow selects the 1st, or today in the current month '
      '(CAL-01, D-207)', (tester) async {
    final api = AppointmentsApi([
      ...todayItems(),
      appt(
          id: 'm',
          startsAt: '2026-05-01T06:00:00Z',
          endsAt: '2026-05-01T07:00:00Z',
          clientName: 'Nigar'),
    ]);
    await pumpScreen(tester,
        api: api,
        size: const Size(390, 1400),
        home: CalendarScreen(clock: clock));
    Future<void> tapIcon(IconData icon) async {
      await tester.tap(find.byIcon(icon));
      await tester.pumpAndSettle();
    }

    DaySummary summary() => tester.widget<DaySummary>(find.byType(DaySummary));

    await tapIcon(LucideIcons.chevronDown); // month view, today selected
    await tapIcon(LucideIcons.chevronRight); // May
    expect(summary().selectedDay, DateTime(2026, 5, 1));
    expect(summary().count, 1);
    expect(find.text('Nigar'), findsOneWidget);
    expect(find.text('Könül Rəhimova'), findsNothing);

    await tapIcon(LucideIcons.chevronRight); // June: really empty
    expect(summary().selectedDay, DateTime(2026, 6, 1));
    expect(find.byType(CalendarEmptyState), findsOneWidget);

    await tapIcon(LucideIcons.chevronLeft);
    await tapIcon(LucideIcons.chevronLeft); // the current month
    expect(summary().selectedDay, DateTime(2026, 4, 23));
    expect(summary().count, 2);
    expect(find.text('Könül Rəhimova'), findsOneWidget);

    await tapIcon(LucideIcons.chevronLeft); // March
    expect(summary().selectedDay, DateTime(2026, 3, 1));
    // The day the central «+» opens the form on.
    expect(
        ProviderScope.containerOf(tester.element(find.byType(DaySummary)))
            .read(calendarFocusDayProvider),
        DateTime(2026, 3, 1));
    await tapIcon(LucideIcons.chevronUp); // the week of 1 March
    final q = api.lastListRequest!.uri.queryParameters;
    expect((q['from'], q['to']), ('2026-02-23', '2026-03-01'));
  });

  testWidgets('«Bu gün» moves to the new Baku day on app resume (audit №3)',
      (tester) async {
    final api = AppointmentsApi([]);
    // Sunday 26 Apr 23:59 Baku → the week of 20–26 Apr.
    final clockN = ValueNotifier(DateTime.utc(2026, 4, 26, 19, 59));
    addTearDown(clockN.dispose);
    await pumpScreen(tester,
        api: api,
        home: ValueListenableBuilder<DateTime>(
          valueListenable: clockN,
          builder: (_, c, __) => CalendarScreen(clock: c),
        ));
    expect(api.lastListRequest!.uri.queryParameters['from'], '2026-04-20');

    // Monday 27 Apr 00:00:30 Baku.
    clockN.value = DateTime.utc(2026, 4, 26, 20, 0, 30);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    // Dio runs the request on zero-length timers: let them fire.
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    final q = api.lastListRequest!.uri.queryParameters;
    expect(q['from'], '2026-04-27');
    expect(q['to'], '2026-05-03');
    final today = tester.widget<DayCell>(find
        .byWidgetPredicate((w) => w is DayCell && w.isToday)
        .hitTestable());
    expect(today.dayNumber, 27);
    expect(today.isSelected, isTrue);
  });

  testWidgets('«Gözlənilir» tab shows the count without a day total',
      (tester) async {
    final api = AppointmentsApi([
      appt(
          id: 'c',
          startsAt: '2026-04-23T05:00:00Z',
          endsAt: '2026-04-23T06:00:00Z',
          status: 'completed',
          priceAmount: '60.50'),
      appt(
          id: 's1',
          startsAt: '2026-04-23T07:00:00Z',
          endsAt: '2026-04-23T08:00:00Z',
          priceAmount: '30.25'),
      appt(
          id: 's2',
          startsAt: '2026-04-23T11:00:00Z',
          endsAt: '2026-04-23T12:00:00Z',
          priceAmount: '20.10'),
    ]);
    await pumpScreen(tester, api: api, home: CalendarScreen(clock: clock));

    String meta() => tester
        .widget<Text>(find.descendant(
            of: find.byType(DaySummary), matching: find.textContaining('qeyd')))
        .textSpan!
        .toPlainText();

    // «Hamısı»: every non-cancelled is counted, only the completed is money.
    expect(meta(), endsWith('3 qeyd · 60,50\u00a0₼'));

    await tester.tap(find.descendant(
        of: find.byType(StatusTabs), matching: find.text('Gözlənilir')));
    await tester.pumpAndSettle();

    // «Gözlənilir»: the count stays, the total and its separator go.
    expect(meta(), endsWith('2 qeyd'));
    expect(meta(), isNot(contains('₼')));
  });
}
