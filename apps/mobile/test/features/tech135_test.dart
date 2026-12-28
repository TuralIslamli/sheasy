// TECH-135: small fixes of the second audit. Test names carry the criteria.
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_models.dart' as models;
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/navigation/sheasy_fab.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/providers/launcher_provider.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/auth/domain/sign_in_providers.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/clients/presentation/client_detail_screen.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/home/presentation/widgets/share_booking_banner.dart';
import 'package:sheasy/features/online_booking/domain/slug_input.dart';
import 'package:sheasy/features/online_booking/presentation/online_booking_screen.dart';
import 'package:sheasy/features/online_booking/presentation/widgets/slug_edit_sheet.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/presentation/conflict_list_item.dart';
import 'package:sheasy/features/schedule/presentation/date_range_picker.dart';
import 'package:sheasy/features/schedule/presentation/schedule_screen.dart';
import 'package:sheasy/features/settings/presentation/email_change_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../core/api/fake_backend.dart';
import '../test_me.dart';
import 'appointment_form/appointment_form_test.dart' as form;
import 'auth/auth_harness.dart';
import 'calendar/appointments_harness.dart';
import 'clients/clients_test.dart' as clients;
import 'online_booking/online_booking_harness.dart';
import 'schedule/conflicts_test.dart' show saveDayOff31;
import 'schedule/schedule_harness.dart';

final _az = lookupAppLocalizations(const Locale('az'));
const _langs = ['az', 'ru', 'en'];
AppLocalizations _l(String lang) => lookupAppLocalizations(Locale(lang));

/// 2026-06-05 13:00 Baku.
final _clock = DateTime.utc(2026, 6, 5, 9);

final _noCache = secureCacheProvider.overrideWithValue(NoCache());

models.MeResponse _me(List<String> missing, int bookings) => onboardedMe.copyWith(
    profile: onboardedMe.profile.copyWith(onlineBookingCount: bookings),
    bookingReadiness:
        models.BookingReadiness(ready: missing.isEmpty, missing: missing));

Override _meIs(models.MeResponse Function() me) =>
    meProvider.overrideWith((ref) async => me());

Future<void> _pumpHome(WidgetTester t, List<Override> overrides,
        {AppointmentsApi? api, String lang = 'az'}) =>
    pumpScreen(t,
        api: api ?? AppointmentsApi([]),
        locale: Locale(lang),
        size: const Size(390, 1600),
        overrides: overrides,
        home: HomeScreen(clock: _clock));

void _lifecycle(WidgetTester t) {
  for (final s in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    t.binding.handleAppLifecycleStateChanged(s);
  }
}

// --- item 1 -----------------------------------------------------------------

/// Appointments backend of the wizard; [refuse] answers the save with 500.
class _Shell {
  final items = <Map<String, Object?>>[];
  bool refuse = false;

  late final fake = FakeBackend((o) async {
    final p = o.uri.path;
    if (p == '/v1/services') return (200, {'items': form.services});
    if (p == '/v1/clients') return (200, form.clientPage([form.leyla]));
    if (o.method == 'GET' && p == '/v1/appointments') {
      final s = o.uri.queryParameters['status'];
      return (
        200,
        {'items': [for (final a in items) if (s == null || a['status'] == s) a]}
      );
    }
    if (o.method == 'POST' && p == '/v1/appointments') {
      if (refuse) return (500, err('INTERNAL'));
      final b = o.data as Map;
      final start = DateTime.parse(b['startsAt'] as String);
      items.add(appt(
          id: 'new',
          startsAt: b['startsAt'] as String,
          endsAt: start.add(const Duration(minutes: 45)).toIso8601String(),
          clientName: 'Leyla Məmmədova'));
      return (201, items.last);
    }
    return (404, err('NOT_FOUND'));
  });
}

Future<ProviderContainer> _pumpShell(WidgetTester t, _Shell shell) async {
  final c = await pumpAuth(t, shell.fake,
      size: const Size(390, 1400), overrides: [_noCache], home: const MainShell());
  await settle(t, 8);
  return c;
}

Finder _inCalendar(String text) => find.descendant(
    of: find.byType(CalendarScreen), matching: find.text(text));

Future<void> _wizard(WidgetTester t) async {
  await t.tap(find.byType(SheasyFab));
  await settle(t, 10);
  await t.enterText(find.byType(TextField).first, 'Ley');
  await settle(t, 8);
  await t.tap(find.text('Leyla Məmmədova').last);
  await settle(t, 4);
  await t.tap(find.text('Manikür').last);
  await settle(t, 4);
  await t.tap(find.text('Saxla'));
  await settle(t, 14);
}

Future<void> _filterCompleted(WidgetTester t) async {
  await t.tap(find.byKey(const ValueKey('nav_tab_calendar')));
  await settle(t, 8);
  await t.tap(_inCalendar('Tamamlandı'));
  await settle(t, 4);
}

void main() {
  setUpAll(initBakuTime);

  group('item 1: filter «Hamısı» after a save', () {
    testWidgets('1.1 the same day', (t) async {
      final shell = _Shell();
      final c = await _pumpShell(t, shell);
      await _filterCompleted(t);
      await _wizard(t);
      expect(c.read(calendarFilterProvider), CalendarFilter.all);
      expect(_inCalendar('Leyla Məmmədova'), findsOneWidget);
      expect(_inCalendar(_az.cal_status_completed), findsOneWidget);
      await drain(t);
    });

    testWidgets('1.2 another day', (t) async {
      final shell = _Shell();
      final c = await _pumpShell(t, shell);
      await _filterCompleted(t);
      // The wizard starts on the day of the Calendar: tomorrow.
      c.read(calendarFocusDayProvider.notifier).state =
          bakuToday().add(const Duration(days: 1));
      await settle(t, 6);
      await _wizard(t);
      expect(c.read(calendarFilterProvider), CalendarFilter.all);
      expect(_inCalendar('Leyla Məmmədova'), findsOneWidget);
      await drain(t);
    });

    testWidgets('1.3 the wizard opened on Home', (t) async {
      final shell = _Shell();
      final c = await _pumpShell(t, shell);
      await _filterCompleted(t);
      await t.tap(find.byKey(const ValueKey('nav_tab_home')));
      await settle(t, 6);
      await _wizard(t);
      expect(c.read(calendarFilterProvider), CalendarFilter.all);
      expect(_inCalendar('Leyla Məmmədova'), findsOneWidget);
      await drain(t);
    });

    testWidgets('1.4 an edit', (t) async {
      final a = Appointment.fromApi(models.Appointment.fromJson(appt(
          id: 'a1',
          startsAt: '2026-12-03T08:00:00Z',
          endsAt: '2026-12-03T08:45:00Z')));
      final c = await form.pumpForm(t, form.api(),
          appointment: a, overrides: [_noCache]);
      c.read(calendarFilterProvider.notifier).state = CalendarFilter.completed;
      await t.enterText(find.byType(EditableText).last, 'yeni qeyd');
      await t.tap(find.text('Saxla'));
      await settle(t, 14);
      expect(find.byType(AppointmentFormSheet), findsNothing);
      expect(c.read(calendarFilterProvider), CalendarFilter.all);
      await drain(t);
    });

    testWidgets('1.5 the server refuses, the form is closed', (t) async {
      final shell = _Shell()..refuse = true;
      final c = await _pumpShell(t, shell);
      await _filterCompleted(t);
      await _wizard(t);
      expect(find.byType(AppointmentFormSheet), findsOneWidget);
      Navigator.of(t.element(find.byType(AppointmentFormSheet))).pop();
      await settle(t, 6);
      expect(c.read(calendarFilterProvider), CalendarFilter.completed);
      await drain(t);
    });

    testWidgets('1.6 the next account starts with «Hamısı»', (t) async {
      final c = await pumpAuth(t, FakeBackend((o) async => (404, err('NOT_FOUND'))),
          home: const SizedBox(), overrides: [_noCache]);
      c.read(calendarFilterProvider.notifier).state = CalendarFilter.completed;
      await t.runAsync(() => c.read(completeSignInProvider)(
          'b@sheasy.az',
          models.AuthSessionResponse.fromJson(session(isNewUser: true))));
      expect(c.read(calendarFilterProvider), CalendarFilter.all);
    });
  });

  group('item 2: one card per list', () {
    final history = [
      appt(id: 'a1', startsAt: '2026-11-26T08:00:00Z', endsAt: '2026-11-26T09:00:00Z', status: 'completed'),
      appt(id: 'a2', startsAt: '2026-11-25T08:00:00Z', endsAt: '2026-11-25T09:00:00Z', status: 'completed'),
    ];
    const first = '26 noyabr, 12:00';
    const second = '25 noyabr, 12:00';

    Finder spinner() => find.byWidgetPredicate((w) =>
        w is CircularProgressIndicator && w.semanticsLabel == _az.a11y_loading);
    Finder row(String when) =>
        find.ancestor(of: find.text(when), matching: find.byType(InkWell)).first;

    late Completer<void> gate;
    late bool offline;
    late int days;

    Future<void> pumpHistory(WidgetTester t) async {
      gate = Completer<void>();
      offline = false;
      days = 0;
      final api = clients.ClientsApi([clients.leyla], history: history);
      final fake = FakeBackend((o) async {
        if (o.uri.path == '/v1/appointments') {
          days++;
          await gate.future;
          if (offline) {
            throw DioException.connectionError(requestOptions: o, reason: 'x');
          }
          return (200, {'items': history});
        }
        return api.fake.handler(o);
      });
      await pumpAuth(t, fake,
          size: const Size(390, 1200),
          overrides: [_noCache],
          home: Builder(
              builder: (c) => Scaffold(
                  body: TextButton(
                      onPressed: () => Navigator.of(c).push(MaterialPageRoute<void>(
                          builder: (_) => const ClientDetailScreen(clientId: 'c1'))),
                      child: const Text('go')))));
      await t.tap(find.text('go'));
      await settle(t, 10);
    }

    testWidgets('2.1 three taps, one request, one card', (t) async {
      await pumpHistory(t);
      for (var i = 0; i < 3; i++) {
        await t.tap(find.text(first));
        await t.pump(const Duration(milliseconds: 700));
      }
      gate.complete();
      await settle(t, 14);
      expect(days, 1);
      expect(find.byType(AppointmentDetailSheet), findsOneWidget);
      await drain(t);
    });

    testWidgets('2.2 two rows: the first one opens', (t) async {
      await pumpHistory(t);
      await t.tap(find.text(first));
      await t.tap(find.text(second));
      await t.pump();
      gate.complete();
      await settle(t, 14);
      expect(days, 1);
      final sheet = t.widget<AppointmentDetailSheet>(find.byType(AppointmentDetailSheet));
      expect(sheet.appointment.id, 'a1');
      await drain(t);
    });

    testWidgets('2.3 the indicator in the tapped row only, same height', (t) async {
      await pumpHistory(t);
      final before = t.getSize(row(first));
      await t.tap(find.text(first));
      await t.pump();
      expect(spinner(), findsOneWidget);
      expect(find.descendant(of: row(first), matching: spinner()), findsOneWidget);
      expect(t.getSize(row(first)), before);
      gate.complete();
      await settle(t, 14);
      expect(spinner(), findsNothing);
      await drain(t);
    });

    testWidgets('2.4 a network error, then a retry', (t) async {
      await pumpHistory(t);
      offline = true;
      await t.tap(find.text(first));
      gate.complete();
      await settle(t, 14);
      expect(spinner(), findsNothing);
      expect(find.text(_az.offline), findsOneWidget);
      offline = false;
      await t.tap(find.text(first));
      await settle(t, 14);
      expect(find.byType(AppointmentDetailSheet), findsOneWidget);
      await drain(t);
    });

    testWidgets('2.5 the screen was left before the answer', (t) async {
      await pumpHistory(t);
      await t.tap(find.text(first));
      await t.pump();
      await t.binding.handlePopRoute();
      await settle(t, 8);
      gate.complete();
      await settle(t, 14);
      expect(find.byType(AppointmentDetailSheet), findsNothing);
      expect(t.takeException(), isNull);
      await drain(t);
    });

    testWidgets('2.6 the conflicts list', (t) async {
      final gate = Completer<void>();
      var days = 0;
      var fail = true;
      final appointments = [
        appt(id: 'a1', startsAt: '2026-12-15T08:00:00Z', endsAt: '2026-12-15T08:45:00Z'),
        appt(id: 'a2', startsAt: '2026-12-15T09:00:00Z', endsAt: '2026-12-15T09:45:00Z'),
      ];
      final api = ScheduleApi(
          conflicts: conflictsBody([conflict('a1'), conflict('a2', name: 'Aysel')]));
      final fake = FakeBackend((o) async {
        if (o.uri.path == '/v1/appointments') {
          days++;
          await gate.future;
          if (fail) {
            throw DioException.connectionError(requestOptions: o, reason: 'x');
          }
          return (200, {'items': appointments});
        }
        return api.fake.handler(o);
      });
      await pumpAuth(t, fake,
          size: const Size(390, 1600),
          overrides: [bakuTodayProvider.overrideWithValue(testToday), _noCache],
          home: const ScheduleScreen());
      await saveDayOff31(t);
      final rows = find.byType(ConflictListItem);
      final height = t.getSize(rows.first).height;
      final one = find.text('12:00 – 12:45 · Səbinə Quliyeva');
      final two = find.text('12:00 – 12:45 · Aysel');
      await t.tap(one);
      await t.tap(one);
      await t.tap(two);
      await settle(t, 2);
      expect(days, 1);
      expect(spinner(), findsOneWidget);
      expect(find.descendant(of: rows.first, matching: spinner()), findsOneWidget);
      expect(t.getSize(rows.first).height, height);
      gate.complete();
      await settle(t, 14);
      expect(spinner(), findsNothing);
      expect(find.text(_az.offline), findsOneWidget);
      fail = false;
      await t.tap(one);
      await t.tap(two);
      await settle(t, 14);
      expect(find.byType(AppointmentDetailSheet), findsOneWidget);
      await drain(t);
    });
  });

  group('item 3: the cancel question', () {
    Future<void> askHome(WidgetTester t, String start, String end) async {
      await _pumpHome(t, [bookedMe], api: AppointmentsApi([appt(id: 'a1', startsAt: start, endsAt: end)]));
      await t.tap(find.byIcon(LucideIcons.ellipsisVertical));
      await t.pumpAndSettle();
      await t.tap(find.text(_az.appt_cancel));
      await t.pumpAndSettle();
    }

    Future<void> askCard(WidgetTester t, DateTime start, DateTime end) async {
      final a = Appointment.fromApi(models.Appointment.fromJson(appt(
          id: 'a1', startsAt: start.toIso8601String(), endsAt: end.toIso8601String())));
      await pumpScreen(t,
          api: AppointmentsApi([
            appt(id: 'a1', startsAt: start.toIso8601String(), endsAt: end.toIso8601String())
          ]),
          home: Builder(
              builder: (c) => TextButton(
                  onPressed: () => showAppointmentDetail(c,
                      appointment: a, range: DateRange(a.day, a.day), clock: _clock),
                  child: const Text('open'))));
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      await t.tap(find.text(_az.appt_cancel));
      await t.pumpAndSettle();
    }

    testWidgets('3.1 yesterday, the «⋯» menu on Home', (t) async {
      await askHome(t, '2026-06-04T06:00:00Z', '2026-06-04T07:00:00Z');
      expect(find.text(_az.appt_cancel_body_past), findsOneWidget);
      expect(find.text(_az.appt_cancel_body), findsNothing);
    });

    for (final (name, start, end, past) in [
      ('3.2 yesterday', -1440, -1380, true),
      ('3.3 tomorrow', 1440, 1500, false),
      ('3.4 going on', -10, 30, false),
      ('3.4 ends now', -45, 0, true),
    ]) {
      testWidgets('$name, the card', (t) async {
        await askCard(t, _clock.add(Duration(minutes: start)),
            _clock.add(Duration(minutes: end)));
        expect(find.text(past ? _az.appt_cancel_body_past : _az.appt_cancel_body),
            findsOneWidget);
      });
    }

    test('3.5 texts', () {
      expect([for (final x in _langs) _l(x).appt_cancel_body], [
        'Vaxt online qeyd üçün dərhal boşalacaq. Ləğv edilmiş qeydi geri qaytarmaq olmur.',
        'Время сразу освободится для онлайн-записи. Вернуть отменённую запись нельзя.',
        "The time becomes free for online booking right away. A cancelled appointment can't be brought back.",
      ]);
      expect([for (final x in _langs) _l(x).appt_cancel_body_past], [
        'Ləğv edilmiş qeydi geri qaytarmaq olmur.',
        'Вернуть отменённую запись нельзя.',
        "A cancelled appointment can't be brought back.",
      ]);
    });
  });

  group('items 4 and 5: the card on Home', () {
    final banner = find.byType(ShareBookingBanner);

    testWidgets('4.1, 4.3 no card until /v1/me answers', (t) async {
      final me = Completer<models.MeResponse>();
      await _pumpHome(t, [meProvider.overrideWith((ref) => me.future)]);
      expect(banner, findsNothing);
      me.complete(onboardedMe);
      await t.pumpAndSettle();
      expect(find.text(_az.home_share_title), findsOneWidget);
    });

    testWidgets('4.2 no card after an error of /v1/me', (t) async {
      await _pumpHome(t, [
        meProvider.overrideWith((ref) async => throw StateError('x')),
      ]);
      expect(banner, findsNothing);
    });

    for (final lang in _langs) {
      for (final (step, count) in [
        ('services', 0),
        ('services', 1),
        ('contact_phone', 1),
        ('display_name', 0),
        ('working_hours', 1),
      ]) {
        testWidgets('5.1 $lang: blocked by $step, $count bookings', (t) async {
          await _pumpHome(t, [_meIs(() => _me([step], count))], lang: lang);
          final l = _l(lang);
          expect(find.text(l.home_blocked_title), findsOneWidget);
          expect(find.text(l.home_blocked_body), findsOneWidget);
          expect(find.text(l.home_blocked_cta), findsOneWidget);
          expect(find.text(l.home_activate_cta), findsNothing);
        });
      }
    }

    for (final (missing, count, title) in [
      (<String>[], 0, 'share'),
      (<String>[], 1, 'none'),
      (['booking_disabled'], 0, 'none'),
      (['booking_disabled'], 1, 'none'),
      (['services', 'booking_disabled'], 0, 'activate'),
      (['services', 'booking_disabled'], 1, 'none'),
    ]) {
      testWidgets('5.2, 5.3 $missing, $count → $title', (t) async {
        await _pumpHome(t, [_meIs(() => _me(missing, count))]);
        expect(banner, title == 'none' ? findsNothing : findsOneWidget);
        if (title == 'share') expect(find.text(_az.home_share_cta), findsOneWidget);
        if (title == 'activate') {
          expect(find.text(_az.ob_readiness_title), findsOneWidget);
          expect(find.text(_az.home_activate_cta), findsOneWidget);
        }
      });
    }

    testWidgets('5.4 fixed on «Online qeyd» with 1 booking: the card leaves',
        (t) async {
      var missing = ['services'];
      var loads = 0;
      await _pumpHome(t, [
        _meIs(() {
          loads++;
          return _me(missing, 1);
        }),
      ]);
      await t.tap(find.text(_az.home_blocked_cta));
      await settle(t, 10);
      expect(find.byType(OnlineBookingScreen), findsOneWidget);
      missing = [];
      final before = loads;
      await t.binding.handlePopRoute();
      await settle(t, 10);
      expect(loads, greaterThan(before));
      expect(banner, findsNothing);
      await drain(t);
    });

    testWidgets('5.5 a service hidden elsewhere: resume shows the card', (t) async {
      var missing = <String>[];
      await _pumpHome(t, [_meIs(() => _me(missing, 1))]);
      expect(banner, findsNothing);
      missing = ['services'];
      _lifecycle(t);
      await t.pumpAndSettle();
      expect(find.text(_az.home_blocked_title), findsOneWidget);
    });

    testWidgets('5.6 «Sonra» hides only its own card', (t) async {
      var missing = <String>[];
      await _pumpHome(t, [_meIs(() => _me(missing, 0))]);
      await t.tap(find.text(_az.later));
      await t.pumpAndSettle();
      expect(banner, findsNothing);
      missing = ['services'];
      _lifecycle(t);
      await t.pumpAndSettle();
      expect(find.text(_az.home_blocked_title), findsOneWidget);
      await t.tap(find.text(_az.later));
      await t.pumpAndSettle();
      expect(banner, findsNothing);
    });
  });

  group('item 6: «Mesaj»', () {
    final start = DateTime.utc(2026, 6, 5, 9);

    Future<String?> message(WidgetTester t,
        {String status = 'scheduled',
        String name = 'Aysel',
        String lang = 'az',
        required DateTime at,
        DateTime? openedAt}) async {
      final urls = <Uri>[];
      var now = openedAt ?? at;
      await withClock(Clock(() => now), () async {
        await pumpScreen(t,
            api: AppointmentsApi([
              appt(
                  id: 'a1',
                  status: status,
                  clientName: name,
                  startsAt: start.toIso8601String(),
                  endsAt: start.add(const Duration(hours: 1)).toIso8601String())
            ]),
            locale: Locale(lang),
            size: const Size(390, 1400),
            overrides: [
              externalLauncherProvider.overrideWithValue((u, m) async {
                urls.add(u);
                return true;
              }),
            ],
            home: CalendarScreen(clock: start));
        now = at;
        await t.tap(find.byKey(const ValueKey('contact_message')));
        await t.pumpAndSettle();
      });
      return urls.single.queryParameters['text'];
    }

    for (final (lang, text) in [
      ('az', 'Salam, Aysel!'),
      ('ru', 'Здравствуйте, Aysel!'),
      ('en', 'Hi Aysel!'),
    ]) {
      testWidgets('6.1 $lang: started yesterday → greeting only', (t) async {
        expect(await message(t, lang: lang, at: start.add(const Duration(days: 1))), text);
      });
    }

    testWidgets('6.2 starts at the tap → greeting', (t) async {
      expect(await message(t, at: start), 'Salam, Aysel!');
    });

    testWidgets('6.2 one minute before → reminder', (t) async {
      expect(await message(t, at: start.subtract(const Duration(minutes: 1))),
          contains('Qeydinizi xatırladıram'));
    });

    testWidgets('6.3 opened before the start, tapped after', (t) async {
      expect(
          await message(t,
              openedAt: start.subtract(const Duration(minutes: 5)),
              at: start.add(const Duration(minutes: 1))),
          'Salam, Aysel!');
    });

    testWidgets('6.4 a name like a link', (t) async {
      expect(await message(t, name: 'sayt.az', at: start), 'Salam!');
    });

    for (final status in ['completed', 'no_show', 'cancelled']) {
      testWidgets('6.5 $status: no text', (t) async {
        expect(await message(t, status: status, at: start), isNull);
      });
    }
  });

  group('item 7: the chosen service tapped again', () {
    String text(WidgetTester t, int i) =>
        t.widget<EditableText>(find.byType(EditableText).at(i)).controller.text;

    testWidgets('7.1, 7.3 typed price and duration stay; another service resets',
        (t) async {
      final fake = form.api();
      await form.pumpForm(t, fake, overrides: [_noCache]);
      await t.enterText(find.byType(TextField).first, 'Ley');
      await settle(t, 8);
      await t.tap(find.text('Leyla Məmmədova').last);
      await settle(t, 4);
      await t.tap(find.text('Manikür'));
      await settle(t, 4);
      final price = find.byType(EditableText).first;
      await t.enterText(price, '25');
      await t.tap(find.text('45 dəq').last);
      await settle(t, 4);
      await t.tap(find.text('1 saat').last);
      await settle(t, 4);
      await t.tap(find.text('Manikür'));
      await settle(t, 4);
      expect(text(t, 0), '25');
      expect(find.text('1 saat'), findsWidgets);
      await t.tap(find.text('Pedikür'));
      await settle(t, 4);
      expect(text(t, 0), '45');
      expect(find.text('1 saat'), findsWidgets); // Pedikür is 60 minutes
      await drain(t);
    });

    testWidgets('7.2 an edit with its own price: no change, no request', (t) async {
      final a = Appointment.fromApi(models.Appointment.fromJson({
        ...appt(
            id: 'a1',
            startsAt: '2026-12-03T08:00:00Z',
            endsAt: '2026-12-03T08:45:00Z',
            priceAmount: '25.00'),
        'serviceId': 's1',
      }));
      final fake = form.api();
      await form.pumpForm(t, fake, appointment: a, overrides: [_noCache]);
      await t.tap(find.text('Manikür'));
      await settle(t, 4);
      await t.tap(find.text('Saxla'));
      await settle(t, 10);
      expect(find.byType(AppointmentFormSheet), findsNothing);
      expect(form.sent(fake, 'PATCH'), isEmpty);
      await drain(t);
    });
  });

  group('item 8: «today» of the day-off editor', () {
    late DateTime now;
    Future<ScheduleApi> pump(WidgetTester t, {ScheduleApi? api}) async {
      now = testToday; // 6 December
      final a = api ?? ScheduleApi();
      await pumpAuth(t, a.fake,
          size: const Size(390, 1600),
          overrides: [bakuTodayProvider.overrideWith((ref) => now), _noCache],
          home: Builder(
              builder: (c) => Scaffold(
                  body: TextButton(
                      onPressed: () => Navigator.of(c).push(MaterialPageRoute<void>(
                          builder: (_) => const ScheduleScreen())),
                      child: const Text('open')))));
      await tapText(t, 'open');
      return a;
    }

    Future<void> add(WidgetTester t) async {
      await t.ensureVisible(find.text('İstirahət günü əlavə et'));
      await tapText(t, 'İstirahət günü əlavə et');
    }

    testWidgets('8.1 the screen opened again the next day', (t) async {
      final api = await pump(t);
      await t.binding.handlePopRoute();
      await settle(t);
      now = DateTime(2026, 12, 7);
      await tapText(t, 'open');
      await add(t);
      await tapText(t, 'Saxla');
      expect((api.lastBody('POST')! as Map)['startDate'], '2026-12-07');
      await drain(t);
    });

    testWidgets('8.2 the screen stayed open over midnight', (t) async {
      final api = await pump(t);
      now = DateTime(2026, 12, 7);
      await add(t);
      expect(
          t.widget<DateRangePicker>(find.byType(DateRangePicker)).today,
          DateTime(2026, 12, 7));
      await t.tap(gridDay(6));
      await settle(t, 3);
      await tapText(t, 'Saxla');
      expect((api.lastBody('POST')! as Map)['startDate'], '2026-12-07');
      await drain(t);
    });

    testWidgets('8.3 «Davam edir» after reopening', (t) async {
      final api = ScheduleApi(daysOff: [dayOff('d1', '2026-12-07', '2026-12-09')]);
      await pump(t, api: api);
      await t.ensureVisible(find.text('İstirahət günü əlavə et'));
      expect(find.text(_az.days_off_ongoing), findsNothing);
      await t.binding.handlePopRoute();
      await settle(t);
      // `isOngoing` is «started before today» (UI-31): the 8th, not the 7th.
      now = DateTime(2026, 12, 8);
      await tapText(t, 'open');
      await t.ensureVisible(find.text('İstirahət günü əlavə et'));
      expect(find.text(_az.days_off_ongoing), findsOneWidget);
      await drain(t);
    });
  });

  group('items 9 and 10: e-mail change, address step', () {
    late List<(int, Object, Headers?)> replies;
    late List<String> sentTo;

    Future<void> pump(WidgetTester t, {String lang = 'az', Duration? retryAfter}) async {
      replies = [];
      sentTo = [];
      final fake = FakeBackend((o) async {
        if (o.path != '/v1/me/email/change') return (404, err('NOT_FOUND'));
        sentTo.add((o.data as Map)['newEmail'] as String);
        final r = replies.removeAt(0);
        if (r.$1 == 429 && retryAfter != null) {
          // FakeBackend has no response headers: throw the answer itself.
          throw DioException(
              requestOptions: o,
              type: DioExceptionType.badResponse,
              response: Response<Object>(
                  requestOptions: o,
                  statusCode: 429,
                  data: r.$2,
                  headers: Headers.fromMap({
                    'retry-after': ['${retryAfter.inSeconds}']
                  })));
        }
        return (r.$1, r.$2);
      });
      await pumpAuth(t, fake, home: const EmailChangeScreen(), locale: Locale(lang));
    }

    (int, Object, Headers?) reply(int status, Object body) => (status, body, null);
    final ok = reply(202, challenge);
    final early = reply(429, err('OTP_RESEND_TOO_EARLY'));

    Future<void> send(WidgetTester t, String email, {String lang = 'az'}) async {
      await t.enterText(find.byType(TextField), email);
      await t.pump();
      await t.tap(find.text(_l(lang).email_send_code));
      await settle(t, 6);
    }

    bool enabled(WidgetTester t) =>
        t.widget<FilledButton>(find.byType(FilledButton)).onPressed != null;
    final countdown = find.textContaining('sonra yenidən göndərmək olar');

    Future<void> back(WidgetTester t) async {
      await t.binding.handlePopRoute();
      await settle(t, 6);
    }

    testWidgets('9.1, 9.3, 9.5 countdown from Retry-After', (t) async {
      await pump(t, retryAfter: const Duration(seconds: 40));
      replies = [ok, early, ok];
      await send(t, 'yeni@salon.az');
      await back(t);
      expect(countdown, findsNothing); // 9.5
      await send(t, 'yeni2@salon.az');
      expect(find.textContaining(RegExp('^(40|39)\u00a0san')), findsOneWidget);
      expect(find.text(_az.err_rate_limited), findsNothing);
      expect(enabled(t), isFalse);
      await send(t, 'yeni3@salon.az');
      expect(sentTo, hasLength(2));
      expect(countdown, findsOneWidget);
      for (var i = 0; i < 41; i++) {
        await t.pump(const Duration(seconds: 1));
      }
      await settle(t, 3);
      expect(countdown, findsNothing);
      expect(sentTo, hasLength(2));
      await t.tap(find.text(_az.email_send_code));
      await settle(t, 6);
      expect(sentTo.last, 'yeni3@salon.az');
      expect(sentTo, hasLength(3));
      await drain(t);
    });

    testWidgets('9.2 no Retry-After: 60 seconds', (t) async {
      await pump(t);
      replies = [early];
      await send(t, 'yeni@salon.az');
      expect(find.textContaining(RegExp('^(60|59)\u00a0san')), findsOneWidget);
      await drain(t);
    });

    // TECH-175 item 3 replaces 9.4: the limit now has its own countdown.
    testWidgets('9.4 RATE_LIMITED: the text and the wait', (t) async {
      await pump(t);
      replies = [reply(429, err('RATE_LIMITED'))];
      await send(t, 'yeni@salon.az');
      expect(find.text(_az.err_rate_limited), findsOneWidget);
      expect(find.text(_az.retry_in('1:00')), findsOneWidget);
      expect(countdown, findsNothing);
      await drain(t);
    });

    Map<String, Object> invalid([String? code]) => {
          ...err('VALIDATION_ERROR'),
          if (code != null)
            'details': {
              'fields': [
                {'field': 'newEmail', 'code': code}
              ]
            },
        };

    for (final lang in _langs) {
      testWidgets('10.1, 10.3 $lang: the current address', (t) async {
        await pump(t, lang: lang);
        replies = [reply(400, invalid('same_as_current'))];
        await send(t, 'ali@sheasy.az', lang: lang);
        final l = _l(lang);
        expect(find.text(l.err_email_same), findsOneWidget);
        expect(find.text(l.err_email_invalid), findsNothing);
        expect(find.text(l.email_new_title), findsOneWidget);
        await t.enterText(find.byType(TextField), 'ali2@sheasy.az');
        await t.pump();
        expect(find.text(l.err_email_same), findsNothing);
        await drain(t);
      });
    }

    for (final code in ['format', null]) {
      testWidgets('10.2 reason $code → err_email_invalid', (t) async {
        await pump(t);
        replies = [reply(400, invalid(code))];
        await send(t, 'yeni@salon.az');
        expect(find.text(_az.err_email_invalid), findsOneWidget);
        await drain(t);
      });
    }
  });

  group('item 11: the link field', () {
    test('11.1 the table of typed text', () {
      for (final (typed, shown) in [
        ('günel məmmədova', 'gunel-memmedova'),
        ('GÜNEL MƏMMƏDOVA', 'gunel-memmedova'),
        ('İLQAR Işıq', 'ilqar-isiq'),
        ('şəbnəm çiçək ağ', 'sebnem-cicek-ag'),
        (' Aynur  &  Nails!', 'aynur-nails'),
        ('aynur - nails', 'aynur-nails'),
        ('ali--m', 'ali--m'),
        ('Гюнель', 'gyunel'),
        ('Айнур Алиева', 'aynur-alieva'),
        ('Щука Ёж', 'shchuka-yozh'),
      ]) {
        expect(foldSlugInput(typed), shown, reason: typed);
      }
    });

    test('a long paste is cut before the replacement', () {
      expect(foldSlugInput('-' * 40000), '-' * 200);
    });

    late int checks;
    late Completer<void>? gate;

    Future<void> open(WidgetTester t, {String lang = 'az'}) async {
      checks = 0;
      gate = null;
      final base = bookingBackend(meInitial: readyMe);
      final fake = FakeBackend((o) async {
        if (o.path.endsWith('slug-availability')) {
          checks++;
          await gate?.future;
        }
        return base.handler(o);
      });
      await pumpAuth(t, fake,
          locale: Locale(lang),
          home: Builder(
              builder: (c) => Scaffold(
                  body: TextButton(
                      onPressed: () => showSlugEditSheet(c, currentSlug: 'ali'),
                      child: const Text('open')))));
      await t.tap(find.text('open'));
      await settle(t, 10);
      await t.pump(const Duration(seconds: 1));
    }

    TextEditingController ctrl(WidgetTester t) =>
        t.widget<TextField>(find.byType(TextField)).controller!;

    Future<void> type(WidgetTester t, String v) async {
      await t.enterText(find.byType(TextField), v);
      await t.pump(const Duration(milliseconds: 600));
      await settle(t, 4);
    }

    void expectUnchanged(WidgetTester t) {
      expect(find.byIcon(LucideIcons.circleCheck), findsNothing);
      expect(find.text(_az.ob_slug_old_works), findsNothing);
      expect(find.text(_az.err_slug_limit), findsOneWidget);
      expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Saxla')).onPressed,
          isNull);
      expect(t.widget<TextField>(find.byType(TextField)).decoration!.suffixIcon, isNull);
    }

    testWidgets('11.1 through the field', (t) async {
      await open(t);
      await type(t, 'günel məmmədova');
      expect(ctrl(t).text, 'gunel-memmedova');
      await drain(t);
    });

    testWidgets('11.2 the cursor stays after the typed letter', (t) async {
      await open(t);
      await type(t, 'gunel');
      await t.showKeyboard(find.byType(TextField));
      t.testTextInput.updateEditingValue(const TextEditingValue(
          text: 'güunel', selection: TextSelection.collapsed(offset: 2)));
      await t.pump();
      expect(ctrl(t).text, 'guunel');
      expect(ctrl(t).selection, const TextSelection.collapsed(offset: 2));

      await type(t, 'gunel');
      await t.showKeyboard(find.byType(TextField));
      t.testTextInput.updateEditingValue(const TextEditingValue(
          text: 'gщunel', selection: TextSelection.collapsed(offset: 2)));
      await t.pump();
      expect(ctrl(t).text, 'gshchunel');
      expect(ctrl(t).selection, const TextSelection.collapsed(offset: 5));
      await drain(t);
    });

    testWidgets('11.7 the length is that of the replaced text', (t) async {
      await open(t);
      await type(t, 'щ' * 8); // 32 characters: the field does not cut
      expect(ctrl(t).text, 'shch' * 8);
      expect(find.text(_az.slug_invalid), findsOneWidget);
      expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Saxla')).onPressed,
          isNull);
      expect(checks, 0);
      await type(t, 'щ' * 7); // 28
      expect(checks, 1);
      await drain(t);
    });

    testWidgets('11.3 the current link is not checked', (t) async {
      await open(t);
      expect(checks, 0);
      expectUnchanged(t);
      await drain(t);
    });

    testWidgets('11.4 typed and typed back', (t) async {
      await open(t);
      await type(t, 'yeni-link');
      expect(find.text(_az.ob_slug_old_works), findsOneWidget);
      expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Saxla')).onPressed,
          isNotNull);
      await type(t, 'ali');
      expectUnchanged(t);
      await t.binding.handlePopRoute();
      await settle(t, 8);
      expect(find.byType(TextField), findsNothing);
      await drain(t);
    });

    testWidgets('11.5 a late answer about another text shows nothing', (t) async {
      await open(t);
      gate = Completer<void>();
      await t.enterText(find.byType(TextField), 'yeni-link');
      await t.pump(const Duration(milliseconds: 600));
      expect(checks, 1);
      await t.enterText(find.byType(TextField), 'ali');
      await t.pump();
      gate!.complete();
      await settle(t, 6);
      expectUnchanged(t);
      await drain(t);
    });

    for (final (lang, hint) in [('az', 'sizin-adiniz'), ('ru', 'vashe-imya'), ('en', 'your-name')]) {
      testWidgets('11.6 $lang: the hint of an empty field', (t) async {
        await open(t, lang: lang);
        await type(t, '');
        expect(find.text(hint), findsOneWidget);
        await drain(t);
      });
    }
  });

  group('item 12: no network names itself', () {
    for (final (offline, name) in [(true, 'offline'), (false, '500')]) {
      testWidgets('12.1 «Ümumi fasilə», $name', (t) async {
        final api = ScheduleApi()
          ..weekDays = weekW()
          ..offline = offline
          ..putStatus = 500;
        await pumpSchedule(t, api);
        await t.ensureVisible(find.text('Ümumi fasilə'));
        await tapText(t, 'Ümumi fasilə');
        await tapText(t, 'Saxla');
        final sheet = find.byType(BottomSheet);
        Finder inSheet(String s) => find.descendant(of: sheet, matching: find.text(s));
        expect(sheet, findsOneWidget);
        expect(inSheet(_az.err_network), offline ? findsOneWidget : findsNothing);
        expect(inSheet(_az.error_generic), offline ? findsNothing : findsOneWidget);
        expect(inSheet('13:00'), findsWidgets);
        await drain(t);
      });

      testWidgets('12.2 «Online qeyd», $name', (t) async {
        await pumpAuth(t, FakeBackend((o) async {
          if (offline) {
            throw DioException.connectionError(requestOptions: o, reason: 'x');
          }
          return (500, err('INTERNAL'));
        }), home: const OnlineBookingScreen(), overrides: [_noCache]);
        expect(find.text(offline ? _az.err_network : _az.cal_error_title), findsOneWidget);
        expect(find.text(_az.retry), findsOneWidget);
        await drain(t);
      });

      testWidgets('12.3 «Təqvim», $name', (t) async {
        final base = AppointmentsApi([])..offline = offline;
        if (offline) {
          await pumpScreen(t, api: base, home: CalendarScreen(clock: _clock));
        } else {
          await pumpAuth(t, FakeBackend((o) async => (500, err('INTERNAL'))),
              home: Scaffold(body: CalendarScreen(clock: _clock)), overrides: [_noCache]);
        }
        expect(find.text(offline ? _az.err_network : _az.cal_error_title), findsOneWidget);
        await drain(t);
      });
    }
  });

  group('items 13–15: texts', () {
    test('13.1 logout everywhere names the code, not Google or Apple', () {
      expect([for (final x in _langs) _l(x).logout_all_body], [
        'Bu telefon daxil olmaqla bütün telefonlarda hesabdan çıxış ediləcək. Yenidən daxil olmaq üçün e\u2011poçtunuza kod göndəriləcək.',
        'Вы выйдете из аккаунта на всех телефонах, включая этот. Чтобы войти снова, понадобится код из письма на e\u2011mail.',
        "You will be logged out on every phone, including this one. To sign in again, you'll need a code sent to your email.",
      ]);
    });

    test('14.1 share text', () {
      const url = 'https://sheasy.az/ali';
      expect([for (final x in _langs) _l(x).ob_share_text(url)], [
        'Mənə online yazılın: $url',
        'Запишитесь ко мне онлайн: $url',
        'Book with me online: $url',
      ]);
    });

    test('15 RU preview address is latin', () {
      expect(_l('ru').onb_preview_url, 'sheasy.az/vashe-imya');
    });
  });
}
