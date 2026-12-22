import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';

import 'appointments_harness.dart';

void main() {
  setUpAll(initBakuTime);

  // 23 Apr 2026, 20:00 Baku — both a started and a future item exist.
  // As an instant (the CI runner is in UTC, not Asia/Baku).
  final clock = DateTime.utc(2026, 4, 23, 16);
  final range =
      DateRange(DateTime(2026, 4, 20), DateTime(2026, 4, 26));

  // A tiny host that loads [r] (so the sheet reads live data) and opens the
  // detail for [id] on tap. The appointment passed is only used for its id.
  Widget host(DateRange r, String id) => Consumer(
        builder: (context, ref, _) {
          // Watching the provider triggers the range load.
          ref.watch(appointmentsProvider(r));
          return ElevatedButton(
            key: const ValueKey('open'),
            onPressed: () => showAppointmentDetail(
              context,
              appointment: Appointment(
                id: id,
                clientId: 'c',
                clientName: 'x',
                clientPhone: null,
                serviceId: null,
                serviceName: 's',
                durationMinutes: 30,
                priceAmount: '0.00',
                currency: 'AZN',
                startsAt: DateTime.utc(2026, 4, 23),
                endsAt: DateTime.utc(2026, 4, 23),
                status: AppointmentStatus.scheduled,
                source: AppointmentSource.manual,
                bookedName: null,
                notes: null,
              ),
              range: r,
              clock: clock,
            ),
            child: const Text('open'),
          );
        },
      );

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pumpAndSettle();
  }

  testWidgets('scheduled & started shows Tamamlandı + Gəlmədi + Ləğv et',
      (tester) async {
    final api = AppointmentsApi([
      appt(
        id: 'a1',
        // 06:00Z = 10:00 Baku → already started by 20:00.
        startsAt: '2026-04-23T06:00:00Z',
        endsAt: '2026-04-23T07:00:00Z',
      ),
    ]);
    await pumpScreen(tester, api: api, home: host(range, 'a1'));
    await open(tester);

    expect(find.text('Tamamlandı'), findsOneWidget);
    expect(find.text('Gəlmədi'), findsOneWidget);
    expect(find.text('Redaktə et'), findsOneWidget);
    expect(find.text('Ləğv et'), findsOneWidget);
  });

  testWidgets('scheduled & not started hides Tamamlandı', (tester) async {
    final api = AppointmentsApi([
      appt(
        id: 'a1',
        // 19:00Z = 23:00 Baku → not started at 20:00 Baku.
        startsAt: '2026-04-23T19:00:00Z',
        endsAt: '2026-04-23T19:30:00Z',
      ),
    ]);
    await pumpScreen(tester, api: api, home: host(range, 'a1'));
    await open(tester);

    expect(find.text('Tamamlandı'), findsNothing);
    expect(find.text('Redaktə et'), findsOneWidget);
    expect(find.text('Ləğv et'), findsOneWidget);
  });

  testWidgets('M-1: the note row is «Şərh»',
      (tester) async {
    final api = AppointmentsApi([
      {
        ...appt(
          id: 'a1',
          startsAt: '2026-04-23T06:00:00Z',
          endsAt: '2026-04-23T07:00:00Z',
        ),
        'notes': 'açıq çalarlar',
      },
    ]);
    await pumpScreen(tester, api: api, home: host(range, 'a1'));
    await open(tester);

    expect(find.text('Şərh'), findsOneWidget);
    expect(find.text('Qeyd'), findsNothing);
  });

  testWidgets('completed shows back-to-scheduled + no-show', (tester) async {
    final api = AppointmentsApi([
      appt(
        id: 'a1',
        startsAt: '2026-04-23T06:00:00Z',
        endsAt: '2026-04-23T07:00:00Z',
        status: 'completed',
      ),
    ]);
    await pumpScreen(tester, api: api, home: host(range, 'a1'));
    await open(tester);

    // completed → «Gözlənilir et» + «Gəlmədi» (no «Tamamlandı» button; the
    // «Tamamlandı» text that is present is the status pill label).
    expect(find.text('Gözlənilir et'), findsOneWidget);
    expect(find.text('Gəlmədi'), findsOneWidget);
    expect(find.text('Redaktə et'), findsNothing);
    expect(find.text('Ləğv et'), findsNothing);
  });

  testWidgets('cancelled shows no actions', (tester) async {
    final api = AppointmentsApi([
      appt(
        id: 'a1',
        startsAt: '2026-04-23T06:00:00Z',
        endsAt: '2026-04-23T07:00:00Z',
        status: 'cancelled',
      ),
    ]);
    await pumpScreen(tester, api: api, home: host(range, 'a1'));
    await open(tester);

    expect(find.text('Gözlənilir et'), findsNothing);
    expect(find.text('Ləğv et'), findsNothing);
    expect(find.text('Tamamlandı'), findsNothing);
  });

  testWidgets('online appointment shows the online name line', (tester) async {
    final api = AppointmentsApi([
      appt(
        id: 'a1',
        startsAt: '2026-04-23T06:00:00Z',
        endsAt: '2026-04-23T07:00:00Z',
        source: 'online',
        bookedName: 'Leyla M.',
      ),
    ]);
    await pumpScreen(tester, api: api, home: host(range, 'a1'));
    await open(tester);

    expect(find.text('Online adı: Leyla M.'), findsOneWidget);
  });

  testWidgets('tapping Tamamlandı posts the status change', (tester) async {
    final api = AppointmentsApi([
      appt(
        id: 'a1',
        startsAt: '2026-04-23T06:00:00Z',
        endsAt: '2026-04-23T07:00:00Z',
      ),
    ]);
    await pumpScreen(tester, api: api, home: host(range, 'a1'));
    await open(tester);

    await tester.tap(find.text('Tamamlandı'));
    await tester.pumpAndSettle();

    expect(api.statusBodies(), [
      {'status': 'completed'},
    ]);
  });

  testWidgets('409 INVALID_STATUS_TRANSITION shows error_generic + reloads',
      (tester) async {
    final api = AppointmentsApi(
      [
        appt(
          id: 'a1',
          startsAt: '2026-04-23T06:00:00Z',
          endsAt: '2026-04-23T07:00:00Z',
        ),
      ],
      statusError: true,
    );
    await pumpScreen(tester, api: api, home: host(range, 'a1'));
    await open(tester);

    final listsBefore = api.getCount;
    await tester.tap(find.text('Tamamlandı'));
    await tester.pumpAndSettle();

    expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsOneWidget);
    // Reloaded the range after the conflict.
    expect(api.getCount, greaterThan(listsBefore));
  });

  testWidgets('scheduled: «Redaktə et» opens the edit form (UI-26)',
      (tester) async {
    final api = AppointmentsApi([
      appt(id: 'a1', startsAt: '2026-04-23T19:00:00Z', endsAt: '2026-04-23T19:30:00Z'),
    ]);
    await pumpScreen(tester, api: api, home: host(range, 'a1'));
    await open(tester);
    await tester.tap(find.text('Redaktə et'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(AppointmentFormSheet), findsOneWidget);
    expect(find.text('Qeydi redaktə et'), findsOneWidget);
  });

  group('QA 22.12: a failed status change', () {
    Future<AppointmentsApi> openFailing(WidgetTester tester) async {
      final api = AppointmentsApi([
        appt(
          id: 'a1',
          startsAt: '2026-04-23T06:00:00Z',
          endsAt: '2026-04-23T07:00:00Z',
          source: 'online',
        ),
      ], statusError: true);
      await pumpScreen(tester, api: api, home: host(range, 'a1'));
      await open(tester);
      return api;
    }

    testWidgets('the error is visible, not under the sheet', (tester) async {
      await openFailing(tester);
      await tester.tap(find.text('Tamamlandı'));
      await tester.pumpAndSettle();
      expect(find.text('Xəta baş verdi. Yenidən cəhd edin').hitTestable(),
          findsOneWidget);
    });

    testWidgets('no network at all: the sheet stays open with the error',
        (tester) async {
      final api = await openFailing(tester);
      api.offline = true; // the reload after the failure fails too
      await tester.tap(find.text('Tamamlandı'));
      await tester.pumpAndSettle();
      expect(find.text('Xəta baş verdi. Yenidən cəhd edin').hitTestable(),
          findsOneWidget);
    });

    testWidgets('the appointment is gone after the reload: the sheet closes, '
        'the page shows the error', (tester) async {
      final api = await openFailing(tester);
      api.items.clear();
      await tester.tap(find.text('Tamamlandı'));
      await tester.pumpAndSettle();
      expect(find.byType(AppointmentDetailSheet), findsNothing);
      expect(find.text('Xəta baş verdi. Yenidən cəhd edin').hitTestable(),
          findsOneWidget);
    });

    testWidgets('a failed cancel does not say «tell the client»',
        (tester) async {
      await openFailing(tester);
      await tester.tap(find.text('Ləğv et'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ləğv et').last); // the dialog button
      await tester.pumpAndSettle();
      expect(find.textContaining('Müştəriyə xəbər verin'), findsNothing);
      expect(find.text('Xəta baş verdi. Yenidən cəhd edin').hitTestable(),
          findsOneWidget);
    });

    testWidgets('a retry that succeeds clears the error and shows the hint',
        (tester) async {
      final api = await openFailing(tester);
      Future<void> cancel() async {
        await tester.tap(find.text('Ləğv et'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Ləğv et').last);
        await tester.pumpAndSettle();
      }

      await cancel();
      api.statusError = false;
      await cancel();
      expect(find.textContaining('Müştəriyə xəbər verin'), findsOneWidget);
      expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsNothing);
    });
  });
}
