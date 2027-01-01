import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/navigation/sheasy_fab.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/home/presentation/widgets/share_booking_banner.dart';
import 'package:sheasy/features/home/presentation/widgets/today_summary_card.dart';

import '../calendar/appointments_harness.dart';

void main() {
  setUpAll(initBakuTime);

  // Thursday 5 Jun 2026, 13:00 Baku (= 09:00Z).
  // 13:00 Baku as an instant: the CI runner is in UTC, not Asia/Baku.
  final clock = DateTime.utc(2026, 6, 5, 9);

  Map<String, Object?> todayAppt(String id, int hourZ,
          {String status = 'scheduled', String price = '30.00'}) =>
      appt(
        id: id,
        startsAt: '2026-06-05T${hourZ.toString().padLeft(2, '0')}:00:00Z',
        endsAt: '2026-06-05T${(hourZ + 1).toString().padLeft(2, '0')}:00:00Z',
        status: status,
        priceAmount: price,
      );

  group('HomeScreen', () {
    testWidgets('renders greeting + master name (AZ, afternoon)',
        (tester) async {
      final api = AppointmentsApi([]);
      await pumpScreen(tester, api: api, home: HomeScreen(clock: clock));

      expect(find.text('Günortanız xeyir,'), findsOneWidget);
      expect(find.text('Əli M.'), findsOneWidget);
    });

    testWidgets('weekly card and notifications bell are gone', (tester) async {
      final api = AppointmentsApi([]);
      await pumpScreen(tester, api: api, home: HomeScreen(clock: clock));

      expect(find.text('Keçən həftə'), findsNothing);
      expect(find.bySemanticsLabel('Bildirişlər'), findsNothing);
    });

    testWidgets('Qeydlər counts non-cancelled, Məbləğ sums completed only',
        (tester) async {
      final api = AppointmentsApi([
        todayAppt('a1', 11, status: 'completed', price: '30.50'),
        todayAppt('a2', 13, price: '45.50'),
        todayAppt('a3', 15, status: 'cancelled', price: '99.00'),
        todayAppt('a4', 16, status: 'no_show', price: '20.00'),
      ]);
      await pumpScreen(tester, api: api, home: HomeScreen(clock: clock));

      expect(find.text('Qeydlər'), findsOneWidget);
      expect(find.text('Məbləğ'), findsOneWidget);
      // Three non-cancelled (scheduled, completed, no-show)...
      expect(find.text('3'), findsOneWidget);
      // ...but only the completed 30 is money (no-show and pending are not).
      final sum = find.descendant(
          of: find.byType(TodaySummaryCard), matching: find.textContaining('₼'));
      expect(tester.widget<Text>(sum).data, '30,50\u00a0₼');
    });

    testWidgets('pending list shows future scheduled appointments only',
        (tester) async {
      final api = AppointmentsApi([
        // 10:00Z = 14:00 Baku → future.
        appt(
          id: 'future',
          startsAt: '2026-06-05T10:00:00Z',
          endsAt: '2026-06-05T11:00:00Z',
          clientName: 'Gələcək Müştəri',
        ),
      ]);
      await pumpScreen(tester, api: api, home: HomeScreen(clock: clock));

      expect(find.text('Gözləyən qeydlər'), findsOneWidget);
      expect(find.byType(AppointmentCard), findsOneWidget);
      expect(find.text('Gələcək Müştəri'), findsOneWidget);
      expect(find.text('Bağlanmamış qeydlər'), findsNothing);
    });

    testWidgets('empty day shows the empty hint', (tester) async {
      final api = AppointmentsApi([]);
      await pumpScreen(tester, api: api, home: HomeScreen(clock: clock));

      expect(find.text('Bu gün qeyd yoxdur'), findsOneWidget);
      expect(find.text('SHEASY düyməsi ilə qeyd əlavə edin.'), findsOneWidget);
    });

    testWidgets('share banner shows while onlineBookingCount == 0',
        (tester) async {
      final api = AppointmentsApi([]);
      await pumpScreen(tester, api: api, home: HomeScreen(clock: clock));

      expect(find.byType(ShareBookingBanner), findsOneWidget);

      await tester.tap(find.text('Sonra'));
      await tester.pumpAndSettle();
      expect(find.byType(ShareBookingBanner), findsNothing);
    });

    testWidgets('share banner hidden when onlineBookingCount > 0',
        (tester) async {
      final api = AppointmentsApi([]);
      await pumpScreen(
        tester,
        api: api,
        home: HomeScreen(clock: clock, onlineBookingCount: 2),
      );

      expect(find.byType(ShareBookingBanner), findsNothing);
    });
  });

  group('MainShell', () {
    testWidgets('renders nav tabs + switches to Calendar', (tester) async {
      final api = AppointmentsApi([]);
      await pumpScreen(tester, api: api, home: const MainShell());

      expect(find.text('Əsas'), findsOneWidget);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(MainShell)),
      );
      expect(container.read(mainTabIndexProvider), 0);

      await tester.tap(find.byKey(const ValueKey('nav_tab_calendar')));
      await tester.pumpAndSettle();
      expect(container.read(mainTabIndexProvider), 1);
    });

    testWidgets('tapping the central SHEASY FAB opens the new appointment form',
        (tester) async {
      await pumpScreen(tester, api: AppointmentsApi([]), home: const MainShell());

      await tester.tap(find.byType(SheasyFab));
      await tester.pumpAndSettle();
      expect(find.byType(AppointmentFormSheet), findsOneWidget);
      expect(find.text('Yeni qeyd'), findsOneWidget);
    });
  });
}
