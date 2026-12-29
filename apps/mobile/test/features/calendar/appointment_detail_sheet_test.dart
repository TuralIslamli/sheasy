import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/widgets/confirm_dialog.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/api/fake_backend.dart';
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

  Future<void> complete(WidgetTester tester) async {
    await tester.tap(find.text('Tamamlandı'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tamamla · 30\u00a0₼'));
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

  testWidgets('Tamamlandı posts the status with the price on the button',
      (tester) async {
    final api = AppointmentsApi([
      appt(
        id: 'a1',
        startsAt: '2026-04-23T06:00:00Z',
        endsAt: '2026-04-23T07:00:00Z',
      ),
    ]);
    await pumpScreen(tester, api: api, home: host(range, 'a1'));
    await open(tester);

    await complete(tester);

    expect(api.statusBodies(), [
      {'status': 'completed', 'priceAmount': '30.00'},
    ]);
  });

  testWidgets('409 INVALID_STATUS_TRANSITION says the status changed + reloads',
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
    await complete(tester);

    expect(find.text('Qeydin statusu artıq dəyişib. Yeni statusa baxın'), findsOneWidget);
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

  testWidgets('TECH-103 AC15: «Ləğv et» asks; «Geri» sends nothing',
      (tester) async {
    final api = AppointmentsApi([
      appt(
        id: 'a1',
        startsAt: '2026-04-23T06:00:00Z',
        endsAt: '2026-04-23T07:00:00Z',
      ),
    ]);
    await pumpScreen(tester, api: api, home: host(range, 'a1'));
    await open(tester);
    int writes() => api.fake.requests.where((r) => r.method != 'GET').length;
    await tester.tap(find.text('Ləğv et'));
    await tester.pumpAndSettle();
    expect(find.byType(ConfirmDialog), findsOneWidget);
    expect(writes(), 0);
    await tester.tap(find.text('Geri'));
    await tester.pumpAndSettle();
    expect(find.byType(ConfirmDialog), findsNothing);
    expect(writes(), 0);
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
      await complete(tester);
      expect(find.text('Qeydin statusu artıq dəyişib. Yeni statusa baxın').hitTestable(),
          findsOneWidget);
    });

    testWidgets('no network at all: the sheet stays open with the error',
        (tester) async {
      final api = await openFailing(tester);
      api.offline = true; // the reload after the failure fails too
      await complete(tester);
      expect(find.text('Qeydin statusu artıq dəyişib. Yeni statusa baxın').hitTestable(),
          findsOneWidget);
    });

    testWidgets('the appointment is gone after the reload: the sheet closes, '
        'the page shows the error', (tester) async {
      final api = await openFailing(tester);
      api.items.clear();
      await complete(tester);
      expect(find.byType(AppointmentDetailSheet), findsNothing);
      expect(find.text('Qeydin statusu artıq dəyişib. Yeni statusa baxın').hitTestable(),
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
      expect(find.text('Qeydin statusu artıq dəyişib. Yeni statusa baxın').hitTestable(),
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
      expect(find.text('Qeydin statusu artıq dəyişib. Yeni statusa baxın'), findsNothing);
    });
  });

  group('TECH-73 own texts', () {
    const generic = 'Xəta baş verdi. Yenidən cəhd edin';
    const changed = 'Qeydin statusu artıq dəyişib. Yeni statusa baxın';
    const notEditable = 'Qeydin statusu dəyişib. Onu redaktə etmək olmaz';

    (int, Object) refusal(int status, String code, [String? from]) => (
          status,
          {
            'code': code,
            'message': code,
            'traceId': 't',
            if (from != null) 'details': {'from': from, 'to': 'completed'},
          }
        );

    Future<AppointmentsApi> openCard(WidgetTester tester,
        {String startsAt = '2026-04-23T06:00:00Z',
        String endsAt = '2026-04-23T07:00:00Z'}) async {
      final api =
          AppointmentsApi([appt(id: 'a1', startsAt: startsAt, endsAt: endsAt)]);
      await pumpScreen(tester, api: api, home: host(range, 'a1'));
      await open(tester);
      return api;
    }

    void answer(AppointmentsApi api, (int, Object) reply) =>
        api.fake.write = Completer()..complete(reply);

    Future<void> noShow(WidgetTester tester) async {
      await tester.tap(find.text('Gəlmədi'));
      await tester.pumpAndSettle();
    }

    testWidgets('A-3: the reloaded status and its buttons', (tester) async {
      final api = await openCard(tester);
      // Rule A2: the other screens reload too, here another range.
      final other = DateRange(DateTime(2026, 5, 1), DateTime(2026, 5, 7));
      final sub = ProviderScope.containerOf(
              tester.element(find.byType(AppointmentDetailSheet)))
          .listen(appointmentsProvider(other), (_, __) {});
      addTearDown(sub.close);
      await tester.pumpAndSettle();
      int loads() => api.fake.requests
          .where((r) => '${r.uri.queryParameters['from']}'.startsWith('2026-05-01'))
          .length;
      final before = loads();
      expect(before, greaterThan(0));
      api.items.single['status'] = 'cancelled';
      answer(api, refusal(409, 'INVALID_STATUS_TRANSITION', 'cancelled'));
      await noShow(tester);
      expect(loads(), greaterThan(before));
      expect(find.text(changed), findsOneWidget);
      expect(find.text(generic), findsNothing);
      expect(find.text('Gəlmədi'), findsNothing);
      expect(find.text('Ləğv et'), findsNothing);
    });

    testWidgets('A-4: from «scheduled» → not started yet', (tester) async {
      final api = await openCard(tester);
      answer(api, refusal(409, 'INVALID_STATUS_TRANSITION', 'scheduled'));
      await noShow(tester);
      expect(find.text('Qeydin vaxtı hələ çatmayıb'), findsOneWidget);
    });

    for (final (what, reply) in <(String, (int, Object))>[
      ('500', refusal(500, 'INTERNAL')),
      ('not an ApiError', (200, <String, Object>{})),
    ]) {
      testWidgets('A-8: $what → the common error, not locked', (tester) async {
        final api = await openCard(tester);
        answer(api, reply);
        await noShow(tester);
        expect(find.text(generic), findsOneWidget);
        await noShow(tester);
        expect(api.statusBodies(), hasLength(2));
      });
    }

    testWidgets('A-15: no network → err_network, a second tap sends again',
        (tester) async {
      final api = await openCard(tester);
      api
        ..writeOffline = true
        ..offline = true; // the reload after it fails too
      await noShow(tester);
      expect(find.text('İnternet bağlantısı yoxdur').hitTestable(),
          findsOneWidget);
      expect(find.text(generic), findsNothing);
      expect(find.text('Gəlmədi'), findsOneWidget);
      await noShow(tester);
      expect(
          api.fake.requests.where((r) => r.method == 'POST'), hasLength(2));
    });

    for (final lang in ['az', 'ru', 'en']) {
      testWidgets('L-1: 320 pt, text ×2, $lang: the text fits in the card',
          (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final l = lookupAppLocalizations(Locale(lang));
        final api = AppointmentsApi([
          appt(
              id: 'a1',
              startsAt: '2026-04-23T06:00:00Z',
              endsAt: '2026-04-23T07:00:00Z')
        ]);
        await pumpScreen(tester,
            api: api,
            home: host(range, 'a1'),
            locale: Locale(lang),
            size: const Size(320, 568));
        await open(tester);
        for (final (from, text) in [
          ('scheduled', l.err_appt_not_started),
          ('cancelled', l.err_appt_status_changed),
        ]) {
          answer(api, refusal(409, 'INVALID_STATUS_TRANSITION', from));
          final button = find.text(l.appt_no_show);
          await tester.ensureVisible(button);
          await tester.tap(button);
          await tester.pumpAndSettle();
          expect(find.text(text).hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      });
    }

    testWidgets('A-1, A-2: the edit form stays above the card that lost its '
        'appointment; closing the form closes the card', (tester) async {
      final api = await openCard(tester,
          startsAt: '2026-04-23T19:00:00Z', endsAt: '2026-04-23T19:30:00Z');
      await tester.tap(find.text('Redaktə et'));
      await tester.pumpAndSettle();
      final notes = find.byType(TextField).last;
      await tester.ensureVisible(notes);
      await tester.enterText(notes, 'allergiya');
      await tester.pumpAndSettle();
      answer(api, refusal(409, 'APPOINTMENT_NOT_EDITABLE'));
      api.items.clear();
      final lists = api.getCount;
      await tester.tap(find.text('Saxla'));
      await tester.pumpAndSettle();

      expect(find.text(notEditable), findsOneWidget);
      expect(find.text(generic), findsNothing);
      expect(api.getCount, greaterThan(lists));
      expect(find.byType(AppointmentFormSheet), findsOneWidget);
      expect(find.text('allergiya'), findsOneWidget);
      expect(find.text('Dəyişikliklər saxlanılmasın?'), findsNothing);

      await tester.tap(find.descendant(
          of: find.byType(AppointmentFormSheet),
          matching: find.byType(IconButton).first));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Saxlama'));
      await tester.pumpAndSettle();
      expect(find.byType(AppointmentFormSheet), findsNothing);
      expect(find.byType(AppointmentDetailSheet), findsNothing);
    });
  });

  group('TECH-175 items 6 and 7: the answer comes late or is lost', () {
    final sheet = find.byType(AppointmentDetailSheet);
    final snack = find.byType(SnackBar);
    final az = lookupAppLocalizations(const Locale('az'));

    Future<void> settle(WidgetTester t, [int n = 12]) async {
      for (var i = 0; i < n; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    /// Running now, and four of yesterday that nobody closed.
    AppointmentsApi server(
            {String source = 'manual',
            bool unseen = false,
            String? client = 'Bugün'}) =>
        AppointmentsApi([
          appt(
              id: 't',
              startsAt: '2026-12-23T06:30:00Z',
              endsAt: '2026-12-23T07:30:00Z',
              clientName: client,
              source: source,
              unseen: unseen),
          for (var i = 1; i <= 4; i++)
            appt(
                id: 'd$i',
                startsAt: '2026-12-22T0$i:00:00Z',
                endsAt: '2026-12-22T0$i:45:00Z',
                clientName: 'Dünən $i'),
        ]);

    Future<void> tap(WidgetTester t, Finder f) async {
      await t.ensureVisible(f);
      await t.pump();
      await t.tap(f);
      await settle(t);
    }

    /// The app with the card of an appointment, opened [from].
    Future<void> openFrom(WidgetTester t, AppointmentsApi api, String from,
        {Locale locale = const Locale('az')}) async {
      final l = lookupAppLocalizations(locale);
      await pumpScreen(t,
          api: api,
          home: const MainShell(),
          scaffold: false,
          size: const Size(390, 1600),
          locale: locale);
      if (from == 'Təqvim') {
        await tap(t, find.byKey(const ValueKey('nav_tab_calendar')));
      }
      if (from == 'Hamısı') await tap(t, find.text(l.home_unclosed_all(4)));
      await tap(
          t,
          find
              .textContaining(switch (from) {
                'block' || 'Hamısı' => 'Dünən 4',
                _ => 'Bugün',
              })
              .hitTestable());
      expect(sheet, findsOneWidget);
    }

    Future<void> act(WidgetTester t, String what, AppLocalizations l) async {
      await tap(t, find.descendant(of: sheet, matching: find.text(what)));
      if (what == l.appt_cancel) {
        await tap(
            t,
            find.descendant(
                of: find.byType(ConfirmDialog), matching: find.text(what)));
      }
    }

    void close(WidgetTester t) => Navigator.of(t.element(sheet)).pop();
    int sent(AppointmentsApi api) => api.statusBodies().length;

    for (final lang in ['az', 'ru', 'en']) {
      final l = lookupAppLocalizations(Locale(lang));
      for (final cancel in [false, true]) {
        for (final offline in [false, true]) {
          testWidgets('175-AC31: $lang, ${cancel ? '«Ləğv et»' : '«Gəlmədi»'}, '
              'the card is closed, then ${offline ? 'no network' : '500'}: one '
              'message at the bottom', (t) async {
            final api = server();
            await openFrom(t, api, 'Təqvim', locale: Locale(lang));
            final hold = api.fake.write = Completer();
            await act(t, cancel ? l.appt_cancel : l.appt_no_show, l);
            close(t);
            await settle(t);
            expect(sheet, findsNothing);
            expect(snack, findsNothing);
            api.writeOffline = api.offline = offline;
            hold.complete(offline ? null : (500, err('INTERNAL')));
            await settle(t);
            expect(find.descendant(of: snack, matching: find.text(
                    offline ? l.err_network : l.error_generic)),
                findsOneWidget);
            expect(snack, findsOneWidget);
            expect(api.items.first['status'], 'scheduled');
            expect(sent(api), 1);
            await t.pump(const Duration(seconds: 4));
            await settle(t);
            expect(snack, findsNothing);
          });
        }
      }
    }

    for (final from in ['Home', 'block', 'Hamısı', 'Təqvim']) {
      testWidgets('175-AC32, AC33: opened from $from, closed before the answer: '
          'an error is told, a success is not', (t) async {
        final api = server();
        await openFrom(t, api, from);
        final id = from == 'Home' || from == 'Təqvim' ? 't' : 'd4';
        String status() =>
            '${api.items.firstWhere((a) => a['id'] == id)['status']}';
        var hold = api.fake.write = Completer();
        await act(t, az.appt_no_show, az);
        close(t);
        await t.pump(const Duration(milliseconds: 50)); // still on its way down
        hold.complete((500, err('INTERNAL')));
        await settle(t);
        expect(find.descendant(of: snack, matching: find.text(az.error_generic)),
            findsOneWidget);
        expect(status(), 'scheduled');
        await t.pump(const Duration(seconds: 4));
        await settle(t);

        await tap(t, find.textContaining(id == 't' ? 'Bugün' : 'Dünən 4').hitTestable());
        hold = api.fake.write = Completer();
        await act(t, az.appt_no_show, az);
        close(t);
        await settle(t);
        hold.complete(null);
        await settle(t);
        expect(status(), 'no_show');
        expect(snack, findsNothing);
        expect(t.takeException(), isNull);
        if (from == 'Təqvim') {
          expect(find.text(az.cal_status_no_show).hitTestable(), findsWidgets);
        } else {
          expect(find.textContaining(id == 't' ? 'Bugün' : 'Dünən 4'), findsNothing);
        }
      });
    }

    testWidgets('175-AC34: the card is open: the error is in it only', (t) async {
      final api = server();
      await openFrom(t, api, 'Təqvim');
      api.fake.write = Completer()..complete((500, err('INTERNAL')));
      await act(t, az.appt_no_show, az);
      expect(find.descendant(of: sheet, matching: find.text(az.error_generic)),
          findsOneWidget);
      expect(snack, findsNothing);
    });

    testWidgets('175-AC38, AC44: saved, the answer lost: no error, one request, '
        'the other lists are read again', (t) async {
      final api = server();
      await openFrom(t, api, 'Təqvim');
      api.loseAnswer = true;
      int unclosed() => api.fake.requests
          .where((r) => r.uri.queryParameters['status'] != null)
          .length;
      for (final (action, status, label) in [
        (az.appt_no_show, 'no_show', az.cal_status_no_show),
        (az.appt_back_to_scheduled, 'scheduled', az.cal_status_scheduled),
      ]) {
        final before = (sent(api), unclosed());
        await act(t, action, az);
        expect(api.items.first['status'], status);
        expect(find.descendant(of: sheet, matching: find.text(label)),
            findsWidgets);
        // Not the button with the same text.
        expect(find.text(az.appt_back_to_scheduled),
            findsNWidgets(status == 'no_show' ? 1 : 0));
        expect(find.text(az.err_network), findsNothing);
        expect(snack, findsNothing);
        expect(sent(api), before.$1 + 1);
        expect(unclosed(), greaterThan(before.$2));
      }
    });

    for (final saved in [true, false]) {
      testWidgets('TECH-182: ${saved ? 'saved, the answer lost' : 'not saved'}, '
          'the mark «seen» is answered before the list: '
          '${saved ? 'no error' : 'the error, the old status'}', (t) async {
        final api = server(source: 'online', unseen: true)
          ..holdSeen = Completer();
        await openFrom(t, api, 'Təqvim');
        saved ? api.loseAnswer = true : api.writeOffline = true;
        final lists = api.hold = Completer();
        await act(t, az.appt_no_show, az);
        api.holdSeen!.complete();
        await settle(t);
        api.hold = null;
        lists.complete();
        await settle(t);
        expect(api.items.first['unseen'], isFalse);
        expect(
            find.descendant(
                of: sheet,
                matching: find.text(
                    saved ? az.cal_status_no_show : az.cal_status_scheduled)),
            findsOneWidget);
        expect(find.descendant(of: sheet, matching: find.text(az.err_network)),
            saved ? findsNothing : findsOneWidget);
        expect(snack, findsNothing);
      });
    }

    for (final signedOut in [false, true]) {
      testWidgets('TECH-182: every list is out of date'
          '${signedOut ? ', the session is over: it is not read again' : ': three reads, then the error'}',
          (t) async {
        final api = server()..loseAnswer = true;
        await openFrom(t, api, 'Təqvim');
        final c = ProviderScope.containerOf(t.element(sheet));
        final before = api.getCount;
        api.hold = Completer();
        await act(t, az.appt_no_show, az);
        if (signedOut) await c.read(sessionStoreProvider).clearSession();
        for (var i = 0; i < 6; i++) {
          // As the answer to a mark does: the list on its way is out of date.
          await c.read(appointmentsRepositoryProvider).clearCache();
          final lists = api.hold!;
          api.hold = Completer();
          lists.complete();
          await settle(t);
        }
        expect(api.getCount - before, signedOut ? 1 : 3);
        final range = t.widget<AppointmentDetailSheet>(sheet).range;
        expect(c.read(appointmentsProvider(range)).hasError, isFalse);
        expect(find.descendant(of: sheet, matching: find.text(az.err_network)),
            signedOut ? findsNothing : findsOneWidget);
      });
    }

    for (final lang in ['az', 'ru', 'en']) {
      final l = lookupAppLocalizations(Locale(lang));
      testWidgets('175-AC39: $lang, an online one is cancelled, the answer lost: '
          'the hint to tell the client, no error', (t) async {
        final api = server(source: 'online')..loseAnswer = true;
        await openFrom(t, api, 'Təqvim', locale: Locale(lang));
        await act(t, l.appt_cancel, l);
        expect(find.text(l.appt_cancel_online_hint), findsOneWidget);
        expect(find.descendant(of: sheet, matching: find.text(l.cal_status_cancelled)),
            findsOneWidget);
        expect(find.text(l.err_network), findsNothing);
      });
    }

    testWidgets('175-AC40: not an online one: neither the hint nor an error',
        (t) async {
      final api = server()..loseAnswer = true;
      await openFrom(t, api, 'Təqvim');
      await act(t, az.appt_cancel, az);
      expect(api.items.first['status'], 'cancelled');
      expect(find.text(az.appt_cancel_online_hint), findsNothing);
      expect(find.text(az.err_network), findsNothing);
    });

    for (final saved in [true, false]) {
      testWidgets('175-AC41: ${saved ? 'saved, but it cannot be read again' : 'not saved'}'
          ': the error, the old status, no hint', (t) async {
        final api = server(source: 'online');
        await openFrom(t, api, 'Təqvim');
        saved ? api.loseAnswer = api.offline = true : api.writeOffline = true;
        await act(t, az.appt_cancel, az);
        expect(find.descendant(of: sheet, matching: find.text(az.err_network)),
            findsOneWidget);
        expect(find.descendant(of: sheet, matching: find.text(az.cal_status_scheduled)),
            findsOneWidget);
        expect(find.text(az.appt_cancel_online_hint), findsNothing);
      });
    }

    testWidgets('175-AC42: closed, saved, the answer lost: no message', (t) async {
      final api = server()..loseAnswer = true;
      await openFrom(t, api, 'Təqvim');
      final hold = api.fake.write = Completer();
      await act(t, az.appt_no_show, az);
      close(t);
      await settle(t);
      hold.complete(null);
      await settle(t);
      expect(api.items.first['status'], 'no_show');
      expect(snack, findsNothing);
    });

    for (final (elsewhere, told) in [('no_show', false), ('cancelled', true)]) {
      testWidgets('175-AC43: 409, on another phone it became $elsewhere: '
          'told: $told', (t) async {
        final api = server();
        await openFrom(t, api, 'Təqvim');
        api
          ..statusError = true
          ..items.first['status'] = elsewhere;
        await act(t, az.appt_no_show, az);
        expect(find.text(az.err_appt_status_changed),
            told ? findsOneWidget : findsNothing);
        expect(
            find.descendant(
                of: sheet,
                matching:
                    find.text(told ? az.cal_status_cancelled : az.cal_status_no_show)),
            findsWidgets);
      });
    }
  });
}
