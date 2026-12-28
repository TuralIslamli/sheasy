import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:sheasy/core/api/api_models.dart' as models;
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/calendar/data/appointments_repository.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/home/presentation/widgets/today_summary_card.dart';

import '../../test_me.dart';
import '../appointment_form/appointment_form_test.dart' show api, pickLeyla, tap;
import '../auth/auth_harness.dart' show drain, pumpAuth, settle;
import '../calendar/appointments_harness.dart';

/// The encrypted cache already holds [seed]; the network answers as usual.
class _CachedRepo extends AppointmentsRepository {
  _CachedRepo(super.dio, super.cache, this.seed);
  final List<Appointment> seed;
  @override
  Future<List<Appointment>?> cached(DateTime from, DateTime to) async => seed;
}

class _NoCache extends SecureCache {
  @override
  Future<Box<T>> open<T>(String name) async => throw HiveError('no cache');
}

/// QA (Idrak): edge cases of PR #201.
void main() {
  setUpAll(initBakuTime);

  // Friday 5 Jun 2026, 13:00 Baku (= 09:00Z).
  final clock = DateTime.utc(2026, 6, 5, 9);

  Map<String, Object?> at(String id, String from, String to,
          {String status = 'scheduled', String price = '10.50'}) =>
      appt(id: id, startsAt: from, endsAt: to, status: status, priceAmount: price);

  Finder closeOf(String id) => find.descendant(
      of: find.byKey(ValueKey(id)), matching: find.text('Tamamlandı'));

  Finder inSummary(String text) => find.descendant(
      of: find.byType(TodaySummaryCard), matching: find.textContaining(text));

  Future<void> pumpHome(WidgetTester tester, AppointmentsApi api,
          {List<Override> overrides = const []}) =>
      pumpScreen(tester,
          api: api,
          size: const Size(390, 1800),
          overrides: [bookedMe, ...overrides],
          home: HomeScreen(clock: clock));

  testWidgets('unclosed block: boundaries by time and by status', (tester) async {
    await pumpHome(
        tester,
        AppointmentsApi([
          at('week-ago', '2026-05-29T08:00:00Z', '2026-05-29T09:00:00Z'),
          at('ends-now', '2026-06-05T08:00:00Z', '2026-06-05T09:00:00Z'),
          at('running', '2026-06-05T08:30:00Z', '2026-06-05T09:01:00Z'),
          at('future', '2026-06-05T11:00:00Z', '2026-06-05T12:00:00Z'),
          at('done', '2026-06-04T08:00:00Z', '2026-06-04T09:00:00Z', status: 'completed'),
          at('no-show', '2026-06-04T10:00:00Z', '2026-06-04T11:00:00Z', status: 'no_show'),
          at('cancelled', '2026-06-04T12:00:00Z', '2026-06-04T13:00:00Z', status: 'cancelled'),
        ]));
    expect(closeOf('week-ago'), findsOneWidget);
    expect(closeOf('ends-now'), findsOneWidget);
    // Nothing else can be closed from Home, and there is no «close all».
    expect(find.text('Tamamlandı'), findsNWidgets(2));
    // Newest first.
    expect(tester.getTopLeft(closeOf('ends-now')).dy,
        lessThan(tester.getTopLeft(closeOf('week-ago')).dy));
  });

  testWidgets('repeated taps on one «Tamamlandı» send one request', (tester) async {
    final api = AppointmentsApi(
        [at('p', '2026-06-05T06:00:00Z', '2026-06-05T07:00:00Z')]);
    await pumpHome(tester, api);
    final where = tester.getCenter(closeOf('p'));
    for (var i = 0; i < 4; i++) {
      await tester.tapAt(where);
      await tester.pump(); // the button is disabled from the next frame
    }
    await tester.pumpAndSettle();
    expect(api.statusBodies(), hasLength(1));
    expect(find.byKey(const ValueKey('p')), findsNothing);
  });

  testWidgets('two appointments closed right after each other both stay closed',
      (tester) async {
    final api = AppointmentsApi([
      at('a', '2026-06-05T06:00:00Z', '2026-06-05T07:00:00Z', price: '20.50'),
      at('b', '2026-06-05T04:00:00Z', '2026-06-05T05:00:00Z', price: '10.25'),
    ]);
    await pumpHome(tester, api);
    await tester.tap(closeOf('a'));
    // After a close the block ignores taps for a moment (double-tap guard).
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(closeOf('b'));
    await tester.pumpAndSettle();
    expect(api.statusBodies(), hasLength(2));
    expect(find.textContaining('Bağlanmamış qeydlər'), findsNothing);
    expect(inSummary('30,75'), findsOneWidget);
  });

  testWidgets('midnight with the screen open: money starts from zero and the '
      'evening appointment becomes unclosed', (tester) async {
    final clockN = ValueNotifier(DateTime.utc(2026, 6, 5, 19, 59)); // 23:59 Baku
    addTearDown(clockN.dispose);
    final api = AppointmentsApi([
      at('done', '2026-06-05T07:00:00Z', '2026-06-05T08:00:00Z',
          status: 'completed', price: '40.50'),
      at('evening', '2026-06-05T19:00:00Z', '2026-06-05T20:00:00Z'), // 23:00–00:00
    ]);
    await pumpScreen(tester,
        api: api,
        overrides: [bookedMe],
        size: const Size(390, 1800),
        home: ValueListenableBuilder<DateTime>(
          valueListenable: clockN,
          builder: (_, c, __) => HomeScreen(clock: c),
        ));
    expect(inSummary('40,50'), findsOneWidget);
    expect(find.textContaining('Bağlanmamış qeydlər'), findsNothing);

    clockN.value = DateTime.utc(2026, 6, 5, 20, 0, 1);
    await tester.pump();
    await tester.pump(const Duration(seconds: 61)); // the midnight timer
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();

    expect(inSummary('40,50'), findsNothing);
    expect(closeOf('evening'), findsOneWidget);
  });

  testWidgets('cold start offline: the cached data stays with a notice',
      (tester) async {
    final api = AppointmentsApi([])..offline = true;
    final seed = Appointment.fromApi(models.Appointment.fromJson(at(
        'c', '2026-06-05T07:00:00Z', '2026-06-05T08:00:00Z',
        status: 'completed', price: '40.50')));
    await pumpHome(tester, api, overrides: [
      appointmentsRepositoryProvider.overrideWith((ref) => _CachedRepo(
          ref.watch(apiClientProvider), ref.watch(secureCacheProvider), [seed])),
    ]);
    expect(inSummary('40,50'), findsOneWidget);
    // One for the old data, the unclosed ones and the new online ones: those
    // two are not kept on the phone (BOOK-04 rule 34).
    expect(find.text('Məlumatlar köhnə və ya natamam ola bilər'), findsOneWidget);
    expect(find.text('Yenidən cəhd et'), findsOneWidget);
  });

  testWidgets('closing on Home reloads the client list, card and history',
      (tester) async {
    final api = AppointmentsApi(
        [at('p', '2026-06-05T06:00:00Z', '2026-06-05T07:00:00Z')]);
    await pumpHome(tester, api);
    final c = ProviderScope.containerOf(tester.element(find.byType(HomeScreen)));
    c.listen(clientsListProvider, (_, __) {});
    c.listen(clientProvider('c-p'), (_, __) {}, onError: (_, __) {});
    c.listen(clientHistoryProvider('c-p'), (_, __) {}, onError: (_, __) {});
    await tester.pumpAndSettle();
    const paths = ['/v1/clients', '/v1/clients/c-p', '/v1/clients/c-p/appointments'];
    final before = [for (final p in paths) api.fake.count(p)];
    expect(before, everyElement(1));

    await tester.tap(closeOf('p'));
    await tester.pumpAndSettle();
    expect([for (final p in paths) api.fake.count(p)], everyElement(2));
  });

  for (final edit in [false, true]) {
    testWidgets('${edit ? 'editing' : 'creating'} an appointment reloads a loaded range',
        (tester) async {
      final fake = api();
      final c = await pumpAuth(tester, fake,
          size: const Size(390, 1200),
          overrides: [secureCacheProvider.overrideWithValue(_NoCache())],
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showAppointmentForm(context,
                    now: DateTime.utc(2026, 12, 2, 6),
                    appointment: edit
                        ? Appointment.fromApi(models.Appointment.fromJson(appt(
                            id: 'a1',
                            startsAt: '2026-12-03T08:00:00Z',
                            endsAt: '2026-12-03T08:45:00Z')))
                        : null),
                child: const Text('open'),
              ),
            ),
          ));
      await tester.tap(find.text('open'));
      await settle(tester, 8);
      final day = DateTime(2026, 12, 2);
      c.listen(appointmentsProvider(DateRange(day, day)), (_, __) {});
      await tester.pump(const Duration(milliseconds: 100));
      int lists() => fake.requests
          .where((r) => r.method == 'GET' && r.path == '/v1/appointments')
          .length;
      final before = lists();
      expect(before, 1);

      if (edit) {
        await tester.enterText(find.byType(TextField).last, 'Qeyd mətni');
        await tester.pump();
      } else {
        await pickLeyla(tester);
        await tap(tester, find.text('Manikür'));
      }
      await tap(tester, find.text('Saxla'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(lists(), before + 1);
      await drain(tester);
    });
  }
}
