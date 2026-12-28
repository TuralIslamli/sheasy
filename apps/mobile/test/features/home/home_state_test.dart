import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:sheasy/core/api/api_models.dart' show AuthSessionResponse;
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/features/auth/domain/sign_in_providers.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/home/presentation/widgets/today_summary_card.dart';

import '../../core/api/fake_backend.dart' show tokens;
import '../../test_me.dart';
import '../calendar/appointments_harness.dart';

/// The encrypted disk cache, kept in memory: what a list answer writes stays
/// there for the next read until [wipe].
class _MemoryCache extends SecureCache {
  final data = <dynamic, Object?>{};
  @override
  Future<Box<T>> open<T>(String name) async => _MapBox<T>(data);
  @override
  Future<void> wipe() async => data.clear();
}

class _MapBox<T> implements Box<T> {
  _MapBox(this._data);
  final Map<dynamic, Object?> _data;
  @override
  T? get(dynamic key, {T? defaultValue}) => _data[key] as T? ?? defaultValue;
  @override
  Future<void> putAll(Map<dynamic, T> entries) async => _data.addAll(entries);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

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

  testWidgets('Home loads today, the scheduled ones of 30 days and the new online ones '
      'of the next 30',
      (tester) async {
    final api = AppointmentsApi([]);
    await pumpScreen(tester,
        api: api,
        overrides: [bookedMe],
        home: HomeScreen(clock: clock));

    expect([for (final r in api.fake.requests) if (r.uri.path == '/v1/appointments') r.uri.query], unorderedEquals([
      'from=2026-06-05&to=2026-06-05',
      'from=2026-05-06&to=2026-06-05&status=scheduled',
      'from=2026-06-05&to=2026-07-05&status=scheduled&unseen=true',
    ]));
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

      expect(find.textContaining('Bağlanmamış qeydlər'), findsOneWidget);
      expect(find.byKey(const ValueKey('p-today')), findsOneWidget);
      expect(find.byKey(const ValueKey('p-yesterday')), findsOneWidget);
      // Not money yet: nothing is completed.
      expect(inSummary('40,50'), findsNothing);

      await tester.tap(completeOn('p-today'));
      await tester.pumpAndSettle();

      expect(api.statusBodies(), [
        {'status': 'completed', 'priceAmount': '40.50'}
      ]);
      expect(find.byKey(const ValueKey('p-today')), findsNothing);
      expect(find.byKey(const ValueKey('p-yesterday')), findsOneWidget);
      // Closed today → «Məbləğ» grows.
      expect(inSummary('40,50'), findsOneWidget);
    });

    testWidgets(
        'a double tap closes one appointment, a tap a second later the next '
        '(Idrak: the list moves up under the finger)', (tester) async {
      final api = AppointmentsApi(unclosedItems());
      await pumpScreen(tester,
          api: api,
          overrides: [bookedMe],
          size: tall,
          home: HomeScreen(clock: clock));
      List<String> closed() => [
            for (final r in api.fake.requests)
              if (r.method == 'POST' && r.uri.pathSegments.last == 'status')
                r.uri.pathSegments[2],
          ];
      final spot = tester.getCenter(completeOn('p-today'));

      await tester.tapAt(spot);
      await tester.pump(const Duration(milliseconds: 300));
      // «p-today» is closed and «p-yesterday» has moved up under the finger.
      expect(tester.getCenter(completeOn('p-yesterday')), spot);
      await tester.tapAt(spot); // 300 ms after the first tap
      // Long enough for a request to go out (Dio runs on zero-length timers).
      await tester.pump(const Duration(milliseconds: 100));
      expect(closed(), ['p-today']);
      expect(completeOn('p-yesterday'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 600)); // 1 s after the first
      await tester.tapAt(spot);
      await settle(tester);
      expect(closed(), ['p-today', 'p-yesterday']);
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
      expect(find.textContaining('Bağlanmamış qeydlər'), findsOneWidget);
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

      expect(find.textContaining('Bağlanmamış qeydlər'), findsNothing);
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
      expect(find.text('Qeydin statusu artıq dəyişib. Yeni statusa baxın'), findsOneWidget);
    });

    testWidgets('TECH-73 A-7: cancelled elsewhere → its text, the row leaves',
        (tester) async {
      final api = AppointmentsApi(unclosedItems());
      await pumpScreen(tester,
          api: api,
          overrides: [bookedMe],
          size: tall,
          home: HomeScreen(clock: clock));

      api.items.first['status'] = 'cancelled';
      api.fake.write = Completer()
        ..complete((
          409,
          {
            'code': 'INVALID_STATUS_TRANSITION',
            'message': 'x',
            'traceId': 't',
            'details': {'from': 'cancelled', 'to': 'completed'},
          }
        ));
      await tester.tap(completeOn('p-today'));
      await tester.pumpAndSettle();

      expect(find.text('Qeydin statusu artıq dəyişib. Yeni statusa baxın'), findsOneWidget);
      expect(find.byKey(const ValueKey('p-today')), findsNothing);
      expect(find.byKey(const ValueKey('p-yesterday')), findsOneWidget);
    });

    testWidgets('TECH-73 A-16: no network → err_network, the row stays',
        (tester) async {
      final api = AppointmentsApi(unclosedItems());
      await pumpScreen(tester,
          api: api,
          overrides: [bookedMe],
          size: tall,
          home: HomeScreen(clock: clock));

      api
        ..writeOffline = true
        ..offline = true; // the reload after it fails too
      await tester.tap(completeOn('p-today'));
      await tester.pumpAndSettle();

      expect(
          find.descendant(
              of: find.byKey(const ValueKey('p-today')),
              matching: find.text('İnternet bağlantısı yoxdur')),
          findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byKey(const ValueKey('p-today')), findsOneWidget);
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

      expect([for (final r in api.fake.requests) r.uri.query], containsAll([
        'from=2026-06-06&to=2026-06-06',
        'from=2026-05-07&to=2026-06-06&status=scheduled',
      ]));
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

      // The global strip says «offline»; the notice says what that means.
      expect(find.text('Məlumatlar köhnə ola bilər'), findsOneWidget);
      expect(inSummary('40,50'), findsOneWidget);
      expect(find.byType(StateMessage), findsNothing);

      api.offline = false;
      await tester.tap(find.text('Yenidən cəhd et'));
      await tester.pumpAndSettle();
      expect(find.text('Məlumatlar köhnə ola bilər'), findsNothing);
    });
  });

  testWidgets(
      'account switch: B never sees A\'s appointments, '
      'neither while loading nor after a failed load (Leyla, PR #201)',
      (tester) async {
    final api = AppointmentsApi([
      // A's: today later (Home «Gözləyən» + Calendar) and yesterday unclosed.
      appt(
          id: 'a-next',
          startsAt: '2026-06-05T10:00:00Z',
          endsAt: '2026-06-05T11:00:00Z',
          clientName: 'Aysel A'),
      appt(
          id: 'a-open',
          startsAt: '2026-06-04T07:00:00Z',
          endsAt: '2026-06-04T08:00:00Z',
          clientName: 'Leyla A'),
    ]);
    final signedIn = ValueNotifier(true);
    addTearDown(signedIn.dispose);
    await pumpScreen(tester,
        api: api,
        overrides: [bookedMe],
        size: const Size(390, 2400),
        home: ValueListenableBuilder<bool>(
          valueListenable: signedIn,
          builder: (_, on, __) => on
              ? Column(children: [
                  Expanded(
                      child: HomeScreen(clock: clock)),
                  Expanded(child: CalendarScreen(clock: clock)),
                ])
              : const SizedBox.shrink(),
        ));
    expect(find.text('Aysel A'), findsNWidgets(2)); // Home and Calendar
    expect(find.text('Leyla A'), findsOneWidget); // «Bağlanmamış qeydlər»
    final container =
        ProviderScope.containerOf(tester.element(find.byType(HomeScreen)));

    // A logs out: Sign-in replaces the signed-in screens.
    signedIn.value = false;
    await tester.pumpAndSettle();
    await container.read(sessionProvider.notifier).signOutLocally();

    // B signs in on the same phone, without network.
    api.offline = true;
    await container.read(completeSignInProvider)(
        'b@sheasy.az',
        AuthSessionResponse.fromJson(
            {...tokens('acc-b', 'ref-b'), 'isNewUser': false}));
    signedIn.value = true;

    await tester.pump(); // B's first frame: loading
    expect(find.text('Aysel A'), findsNothing);
    expect(find.text('Leyla A'), findsNothing);

    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle(); // B's load failed
    expect(find.text('Aysel A'), findsNothing);
    expect(find.text('Leyla A'), findsNothing);
    // Home and Calendar both name the cause (TECH-135 item 12).
    expect(find.text('İnternet bağlantısı yoxdur'), findsNWidgets(2));
  });
  testWidgets(
      'account switch: A\'s answer that lands after the logout wipe never '
      'reaches B offline (Leyla, PR #201)', (tester) async {
    final cache = _MemoryCache();
    final api = AppointmentsApi([
      appt(
          id: 'a-next',
          startsAt: '2026-06-05T10:00:00Z',
          endsAt: '2026-06-05T11:00:00Z',
          clientName: 'Aysel A'),
    ]);
    final signedIn = ValueNotifier(true);
    addTearDown(signedIn.dispose);
    await pumpScreen(tester,
        api: api,
        size: const Size(390, 2400),
        overrides: [bookedMe, secureCacheProvider.overrideWithValue(cache)],
        home: ValueListenableBuilder<bool>(
          valueListenable: signedIn,
          builder: (_, on, __) => on
              ? Column(children: [
                  Expanded(
                      child: HomeScreen(clock: clock)),
                  Expanded(child: CalendarScreen(clock: clock)),
                ])
              : const SizedBox.shrink(),
        ));
    expect(find.text('Aysel A'), findsNWidgets(2)); // Home and Calendar
    final container =
        ProviderScope.containerOf(tester.element(find.byType(HomeScreen)));

    // A's app comes back to the foreground on a slow network: both screens
    // revalidate, and the answers are still on the wire.
    final wire = api.hold = Completer<void>();
    final sent = api.getCount;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(api.getCount, sent + 4); // Home asks three times

    // A logs out: Sign-in replaces the signed-in screens, the cache is wiped.
    final aCache = Map.of(cache.data);
    expect('${aCache.values.toList()}', contains('Aysel A'));
    signedIn.value = false;
    await tester.pumpAndSettle();
    await container.read(sessionProvider.notifier).signOutLocally();
    expect(cache.data, isEmpty);

    // A's answers arrive now: dropped, nothing is written (TECH-55).
    wire.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(cache.data, isEmpty);
    // The worst case: an answer received just before logout, written after it.
    cache.data.addAll(aCache);

    // B signs in on the same phone, without network.
    api.offline = true;
    await container.read(completeSignInProvider)(
        'b@sheasy.az',
        AuthSessionResponse.fromJson(
            {...tokens('acc-b', 'ref-b'), 'isNewUser': false}));
    expect(cache.data, isEmpty);
    signedIn.value = true;

    // Every frame of B's first load: loading, the cache read, the failure.
    await tester.pump();
    expect(find.text('Aysel A'), findsNothing);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.text('Aysel A'), findsNothing);
    }
    await tester.pumpAndSettle();
    expect(find.text('Aysel A'), findsNothing);
    expect(find.text('Məlumatlar köhnə ola bilər'), findsNothing);
    // Home and Calendar both name the cause (TECH-135 item 12).
    expect(find.text('İnternet bağlantısı yoxdur'), findsNWidgets(2));
  });
}
