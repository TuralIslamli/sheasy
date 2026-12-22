import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/home/presentation/widgets/today_summary_card.dart';

import '../../test_me.dart';
import '../calendar/appointments_harness.dart';

/// Audit 22.12 №2–5: data freshness, money and unclosed appointments on Home.
void main() {
  setUpAll(initBakuTime);

  // Friday 5 Jun 2026, 13:00 Baku (= 09:00Z).
  final clock = DateTime.utc(2026, 6, 5, 9);
  const tall = Size(390, 1400);

  Finder inSummary(String text) => find.descendant(
      of: find.byType(TodaySummaryCard), matching: find.textContaining(text));

  // A lifecycle or timer change schedules a single frame; give the request
  // (Dio runs it on zero-length timers) time to finish before settling.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
  }

  Finder completeOn(String id) => find.descendant(
      of: find.byKey(ValueKey(id)), matching: find.text('Tamamlandı'));

  // Ended today 11:00–12:00 Baku and yesterday, both still «Gözlənilir».
  List<Map<String, Object?>> unclosedItems() => [
        appt(
          id: 'p-today',
          startsAt: '2026-06-05T07:00:00Z',
          endsAt: '2026-06-05T08:00:00Z',
          clientName: 'Bu Günkü',
          priceAmount: '40.50',
        ),
        appt(
          id: 'p-yesterday',
          startsAt: '2026-06-04T07:00:00Z',
          endsAt: '2026-06-04T08:00:00Z',
          clientName: 'Dünənki',
          priceAmount: '25.50',
        ),
      ];

  testWidgets('Home loads today and the 7 days before it in one request',
      (tester) async {
    final api = AppointmentsApi([]);
    await pumpScreen(tester,
        api: api,
        overrides: [bookedMe],
        home: HomeScreen(clock: clock));

    expect(api.getCount, 1);
    final q = api.lastListRequest!.uri.queryParameters;
    expect(q['from'], '2026-05-29');
    expect(q['to'], '2026-06-05');
  });

  group('Bağlanmamış qeydlər', () {
    testWidgets('lists past scheduled appointments with a one-tap close',
        (tester) async {
      final api = AppointmentsApi(unclosedItems());
      await pumpScreen(tester,
          api: api,
          overrides: [bookedMe],
          size: tall,
          home: HomeScreen(clock: clock));

      expect(find.text('Bağlanmamış qeydlər'), findsOneWidget);
      expect(find.byKey(const ValueKey('p-today')), findsOneWidget);
      expect(find.byKey(const ValueKey('p-yesterday')), findsOneWidget);
      // Not money yet: nothing is completed.
      expect(inSummary('40,50'), findsNothing);

      await tester.tap(completeOn('p-today'));
      await tester.pumpAndSettle();

      expect(api.statusBodies(), [
        {'status': 'completed'}
      ]);
      expect(find.byKey(const ValueKey('p-today')), findsNothing);
      expect(find.byKey(const ValueKey('p-yesterday')), findsOneWidget);
      // Closed today → «Məbləğ» grows.
      expect(inSummary('40,50'), findsOneWidget);
    });

    testWidgets('renders in the light theme too', (tester) async {
      final api = AppointmentsApi(unclosedItems());
      await pumpScreen(tester,
          api: api,
          overrides: [bookedMe],
          dark: false,
          size: tall,
          home: HomeScreen(clock: clock));

      expect(tester.takeException(), isNull);
      expect(find.text('Bağlanmamış qeydlər'), findsOneWidget);
      expect(completeOn('p-yesterday'), findsOneWidget);
    });

    testWidgets('hidden when nothing is left to close', (tester) async {
      final api = AppointmentsApi([
        appt(
          id: 'done',
          startsAt: '2026-06-05T07:00:00Z',
          endsAt: '2026-06-05T08:00:00Z',
          status: 'completed',
        ),
      ]);
      await pumpScreen(tester,
          api: api,
          overrides: [bookedMe],
          home: HomeScreen(clock: clock));

      expect(find.text('Bağlanmamış qeydlər'), findsNothing);
    });

    testWidgets('a failed close keeps the item and shows an error',
        (tester) async {
      final api = AppointmentsApi(unclosedItems(), statusError: true);
      await pumpScreen(tester,
          api: api,
          overrides: [bookedMe],
          size: tall,
          home: HomeScreen(clock: clock));

      await tester.tap(completeOn('p-today'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('p-today')), findsOneWidget);
      expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsOneWidget);
    });
  });

  testWidgets('a status change on Home reloads the Calendar ranges too',
      (tester) async {
    final api = AppointmentsApi(unclosedItems());
    await pumpScreen(tester,
        api: api,
        overrides: [bookedMe],
        size: tall,
        home: HomeScreen(clock: clock));

    // The Calendar tab already holds this week (it lives in an IndexedStack).
    final container =
        ProviderScope.containerOf(tester.element(find.byType(HomeScreen)));
    final week = container.listen(
        appointmentsProvider(weekRange(DateTime(2026, 6, 5))), (_, __) {});
    await tester.pumpAndSettle();
    AppointmentStatus statusInWeek() =>
        week.read().value!.firstWhere((a) => a.id == 'p-today').status;
    expect(statusInWeek(), AppointmentStatus.scheduled);

    await tester.tap(completeOn('p-today'));
    await tester.pumpAndSettle();

    expect(statusInWeek(), AppointmentStatus.completed);
    week.close();
  });

  group('«today» follows the Baku date', () {
    // 23:59 Baku on 5 Jun.
    final lateEvening = DateTime.utc(2026, 6, 5, 19, 59);
    // 00:00:30 Baku on 6 Jun.
    final afterMidnight = DateTime.utc(2026, 6, 5, 20, 0, 30);

    Future<ValueNotifier<DateTime>> pumpWithClock(
        WidgetTester tester, AppointmentsApi api) async {
      final clockN = ValueNotifier(lateEvening);
      addTearDown(clockN.dispose);
      await pumpScreen(tester,
          api: api,
          overrides: [bookedMe],
          home: ValueListenableBuilder<DateTime>(
            valueListenable: clockN,
            builder: (_, c, __) => HomeScreen(clock: c),
          ));
      expect(api.lastListRequest!.uri.queryParameters['to'], '2026-06-05');
      return clockN;
    }

    testWidgets('on app resume', (tester) async {
      final api = AppointmentsApi([]);
      final clockN = await pumpWithClock(tester, api);

      clockN.value = afterMidnight;
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);

      final q = api.lastListRequest!.uri.queryParameters;
      expect(q['from'], '2026-05-30');
      expect(q['to'], '2026-06-06');
    });

    testWidgets('at midnight while the app stays open', (tester) async {
      final api = AppointmentsApi([]);
      final clockN = await pumpWithClock(tester, api);

      clockN.value = afterMidnight;
      await tester.pump(); // the screen now reads the new clock
      await tester.pump(const Duration(seconds: 61)); // midnight timer fires
      await settle(tester);

      expect(api.lastListRequest!.uri.queryParameters['to'], '2026-06-06');
    });
  });

  group('offline', () {
    testWidgets('no data yet: an error with retry, never zeros',
        (tester) async {
      final api = AppointmentsApi([
        appt(
          id: 'done',
          startsAt: '2026-06-05T07:00:00Z',
          endsAt: '2026-06-05T08:00:00Z',
          status: 'completed',
          priceAmount: '40.50',
        ),
      ])
        ..offline = true;
      await pumpScreen(tester,
          api: api,
          overrides: [bookedMe],
          home: HomeScreen(clock: clock));

      expect(find.byType(TodaySummaryCard), findsNothing);
      expect(find.byType(StateMessage), findsOneWidget);
      expect(find.text('İnternet bağlantısı yoxdur'), findsOneWidget);

      api.offline = false;
      await tester.tap(find.text('Yenidən cəhd et'));
      await tester.pumpAndSettle();

      expect(find.byType(StateMessage), findsNothing);
      expect(inSummary('40,50'), findsOneWidget);
    });

    testWidgets('a failed reload keeps the last data with a notice',
        (tester) async {
      final api = AppointmentsApi([
        appt(
          id: 'done',
          startsAt: '2026-06-05T07:00:00Z',
          endsAt: '2026-06-05T08:00:00Z',
          status: 'completed',
          priceAmount: '40.50',
        ),
      ]);
      await pumpScreen(tester,
          api: api,
          overrides: [bookedMe],
          home: HomeScreen(clock: clock));
      expect(inSummary('40,50'), findsOneWidget);

      api.offline = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);

      expect(find.text('İnternet bağlantısı yoxdur'), findsOneWidget);
      expect(inSummary('40,50'), findsOneWidget);
      expect(find.byType(StateMessage), findsNothing);

      api.offline = false;
      await tester.tap(find.text('Yenidən cəhd et'));
      await tester.pumpAndSettle();
      expect(find.text('İnternet bağlantısı yoxdur'), findsNothing);
    });
  });
}
