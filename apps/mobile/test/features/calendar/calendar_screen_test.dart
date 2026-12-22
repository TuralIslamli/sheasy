import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_empty_state.dart';
import 'package:sheasy/features/calendar/presentation/widgets/online_badge.dart';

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
}
