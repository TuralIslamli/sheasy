// Batch 10 QA, setup and settings: what the tests of TECH-133, TECH-135 and
// TECH-138 leave open. Test names carry the criteria.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/home/presentation/widgets/share_booking_banner.dart';
import 'package:sheasy/features/online_booking/presentation/widgets/slug_edit_sheet.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/services/presentation/services_screen.dart';
import 'package:sheasy/features/settings/presentation/email_change_screen.dart';
import 'package:sheasy/features/settings/presentation/settings_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../core/api/fake_backend.dart';
import '../core/widgets/visual_check.dart';
import '../test_me.dart';
import 'auth/auth_harness.dart';
import 'calendar/appointments_harness.dart' show AppointmentsApi, pumpScreen;
import 'online_booking/online_booking_harness.dart' show bookingBackend, readyMe;
import 'schedule/schedule_harness.dart';

const _langs = ['az', 'ru', 'en'];
AppLocalizations _l(String lang) => lookupAppLocalizations(Locale(lang));

final _noCache = secureCacheProvider.overrideWithValue(NoCache());

MeResponse _me(List<String> missing, int bookings) => onboardedMe.copyWith(
    profile: onboardedMe.profile.copyWith(onlineBookingCount: bookings),
    bookingReadiness:
        BookingReadiness(ready: missing.isEmpty, missing: missing));

/// 320 pt and text ×2 with the real font; nothing on the screen is cut.
Future<void> _smallAndLarge(WidgetTester t) async {
  useTextScale(t, 2);
  t.view.physicalSize = const Size(320, 568);
  await settle(t, 6);
  await loadInter(t);
  expect(t.takeException(), isNull);
}

void main() {
  setUpAll(initBakuTime);

  for (final (day, label) in [(7, false), (8, true), (9, true)]) {
    testWidgets('TECH-135 8.3: day off 7–9 December on the $day: '
        '${label ? 'ongoing' : 'not ongoing yet'}', (t) async {
      final api = ScheduleApi(
          daysOff: [dayOff('d1', '2026-12-07', '2026-12-09')]);
      await pumpSchedule(t, api, overrides: [
        bakuTodayProvider.overrideWithValue(DateTime(2026, 12, day)),
      ]);
      expect(find.text(_l('az').days_off_ongoing),
          label ? findsOneWidget : findsNothing);
      await drain(t);
    });
  }

  for (final lang in _langs) {
    testWidgets('TECH-135 9, 10: 320 pt, text ×2, $lang: the countdown and '
        '«this is your address» fit', (t) async {
      var answer = (429, err('OTP_RESEND_TOO_EARLY') as Object);
      await pumpAuth(t, FakeBackend((o) async => answer),
          home: const EmailChangeScreen(), locale: Locale(lang));
      final l = _l(lang);
      Future<void> send() async {
        await t.enterText(find.byType(TextField), 'aynur.memmedova@example.az');
        await t.pump();
        await t.ensureVisible(find.text(l.email_send_code));
        await t.tap(find.text(l.email_send_code));
        await settle(t, 6);
      }

      await _smallAndLarge(t);
      await send();
      expect(find.text(l.err_rate_limited), findsNothing);
      expectNotCut(t, find.byType(ListView));
      answer = (
        400,
        {
          ...err('VALIDATION_ERROR'),
          'details': {
            'fields': [
              {'field': 'newEmail', 'code': 'same_as_current'}
            ]
          },
        }
      );
      for (var i = 0; i < 62; i++) {
        await t.pump(const Duration(seconds: 1));
      }
      await send();
      expect(find.text(l.err_email_same), findsOneWidget);
      expectNotCut(t, find.byType(ListView));
      expect(t.takeException(), isNull);
      await drain(t);
    });

    testWidgets('TECH-135 11: 320 pt, text ×2, $lang: the link sheet empty '
        'and with a new link', (t) async {
      await pumpAuth(t, bookingBackend(meInitial: readyMe),
          locale: Locale(lang),
          home: Builder(
              builder: (c) => Scaffold(
                  body: TextButton(
                      onPressed: () => showSlugEditSheet(c, currentSlug: 'ali'),
                      child: const Text('open')))));
      await t.tap(find.text('open'));
      await settle(t);
      await _smallAndLarge(t);
      for (final typed in ['', 'günel məmmədova']) {
        await t.enterText(find.byType(TextField), typed);
        await settle(t);
        expect(t.takeException(), isNull);
        expectNotCut(t, find.byType(BottomSheet));
      }
      final save = find.widgetWithText(FilledButton, _l(lang).save);
      await t.ensureVisible(save);
      await settle(t, 3);
      expect(save.hitTestable(), findsOneWidget);
      expect(t.widget<FilledButton>(save).onPressed, isNotNull);
      await drain(t);
    });
  }

  for (final step in ['services', 'contact_phone', 'display_name', 'working_hours']) {
    testWidgets('TECH-135 5.1: blocked by $step, 0 and 1 bookings', (t) async {
      for (final count in [0, 1]) {
        await t.pumpWidget(const SizedBox());
        await pumpScreen(t,
            api: AppointmentsApi([]),
            home: HomeScreen(clock: DateTime.utc(2026, 6, 5, 9)),
            overrides: [meProvider.overrideWith((ref) async => _me([step], count))]);
        expect(find.text(_l('az').home_blocked_title), findsOneWidget,
            reason: '$count');
      }
    });
  }

  testWidgets('TECH-135 rule 4: `/v1/me` fails on the return: the card stays',
      (t) async {
    var fails = false;
    await pumpScreen(t,
        api: AppointmentsApi([]),
        home: HomeScreen(clock: DateTime.utc(2026, 6, 5, 9)),
        overrides: [
          meProvider.overrideWith((ref) async =>
              fails ? throw StateError('x') : _me(['services'], 1)),
        ]);
    expect(find.byType(ShareBookingBanner), findsOneWidget);
    fails = true;
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await t.pumpAndSettle();
    expect(find.byType(ShareBookingBanner), findsOneWidget);
  });

  testWidgets('TECH-135 5.8: the last service is hidden in Ayarlar, 1 online '
      'booking: the card comes; shown again: it leaves',
      (t) async {
    final service = <String, Object?>{
      'id': 's1', 'name': 'Manikür', 'durationMinutes': 45,
      'priceAmount': '30.00', 'currency': 'AZN', 'isActive': true,
      'publicVisible': true, 'sortOrder': 0,
      'createdAt': '2026-12-01T08:00:00Z', 'updatedAt': '2026-12-01T08:00:00Z',
    };
    MeResponse me() =>
        _me([if (service['publicVisible'] != true) 'services'], 1);
    final fake = FakeBackend((o) async {
      final p = o.uri.path;
      if (p == '/v1/services') return (200, {'items': [service]});
      if (p.startsWith('/v1/services/') && o.method == 'PATCH') {
        return (200, service..addAll(Map<String, Object?>.from(o.data as Map)));
      }
      if (p == '/v1/appointments') return (200, {'items': <Object>[]});
      return (404, err('NOT_FOUND'));
    });
    await pumpAuth(t, fake,
        size: const Size(390, 1800),
        overrides: [_noCache, meProvider.overrideWith((ref) async => me())],
        home: const MainShell());
    await settle(t, 8);
    final l = _l('az');

    Future<void> toggle() async {
      await tapText(t, 'Manikür');
      await t.tap(find.text(l.service_visible).last);
      await settle(t, 3);
      await tapText(t, l.save);
      await t.binding.handlePopRoute();
      await settle(t);
    }

    expect(find.byType(ShareBookingBanner), findsNothing);
    for (final shown in [false, true]) {
      await t.tap(find.byKey(const ValueKey('nav_tab_settings')));
      await settle(t);
      await t.tap(find.descendant(
          of: find.byType(SettingsScreen),
          matching: find.text(l.services_title)));
      await settle(t);
      expect(find.byType(ServicesScreen), findsOneWidget);
      await toggle();
      expect(service['publicVisible'], shown);
      await t.tap(find.byKey(const ValueKey('nav_tab_home')));
      await settle(t);
      expect(find.text(l.home_blocked_title),
          shown ? findsNothing : findsOneWidget);
    }
    await drain(t);
  });
}
