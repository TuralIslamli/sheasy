// TECH-163 table Б: next to a retry button the text names what failed, never
// «try again».
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/clients/presentation/client_detail_screen.dart';
import 'package:sheasy/features/clients/presentation/clients_screen.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/onboarding/presentation/hours_step.dart';
import 'package:sheasy/features/onboarding/presentation/name_step.dart';
import 'package:sheasy/features/onboarding/presentation/sector_step.dart';
import 'package:sheasy/features/onboarding/presentation/welcome_screen.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/presentation/schedule_conflicts_sheet.dart';
import 'package:sheasy/features/schedule/presentation/schedule_screen.dart';
import 'package:sheasy/features/services/presentation/services_screen.dart';
import 'package:sheasy/features/settings/presentation/account_email_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../core/api/fake_backend.dart';
import '../test_me.dart';
import 'auth/auth_harness.dart';
import 'clients/clients_test.dart' show client;
import 'online_booking/online_booking_harness.dart' show meJson;
import 'schedule/schedule_harness.dart';

(int, Object) _fail(String how, RequestOptions o) => switch (how) {
      'unreadable' => (200, 'not json'),
      '429' => (429, err('RATE_LIMITED')),
      'offline' =>
        throw DioException.connectionError(requestOptions: o, reason: 'x'),
      _ => (500, err('INTERNAL')),
    };

ApiError _hoursError(String how) => ApiError(switch (how) {
      'unreadable' => ApiError.unknown,
      '429' => 'RATE_LIMITED',
      'offline' => ApiError.network,
      _ => 'INTERNAL',
    });

/// Requests of [path] (with [method]) fail; the rest of the app answers.
FakeBackend _api(String how, String method, String path) {
  final schedule = ScheduleApi();
  return FakeBackend((o) async {
    if (o.method == method && o.uri.path == path) return _fail(how, o);
    return switch (o.uri.path) {
      '/v1/me' || '/v1/me/profile' => (200, meJson(onboardedMe)),
      '/v1/clients/c1' => (200, client('c1', 'Leyla')),
      '/v1/clients/c1/appointments' => (
          200,
          {'items': <Object>[], 'page': 0, 'size': 100, 'totalItems': 0}
        ),
      '/v1/services' => (200, {'items': <Object>[]}),
      _ => schedule.fake.handler(o),
    };
  });
}

/// What is shown, the request that fails, what to do to get there and what the
/// text says did not happen (true: a save).
final _places = <String, (Widget, String, String, Future<void> Function(WidgetTester, AppLocalizations)?, bool)>{
  '1 clients': (const Scaffold(body: ClientsScreen()), 'GET', '/v1/clients', null, false),
  '2 client card': (const ClientDetailScreen(clientId: 'c1'), 'GET', '/v1/clients/c1', null, false),
  '3 client history': (const ClientDetailScreen(clientId: 'c1'), 'GET', '/v1/clients/c1/appointments', null, false),
  '4 services': (const ServicesScreen(), 'GET', '/v1/services', null, false),
  '5 working week': (const ScheduleScreen(), 'GET', '/v1/me/working-hours', null, false),
  '6 days off': (const ScheduleScreen(), 'GET', '/v1/me/days-off', null, false),
  '7 conflicts sheet': (
    Builder(
        builder: (context) => Scaffold(
            body: ElevatedButton(
                onPressed: () => showScheduleConflictsSheet(context,
                    initial: ScheduleConflicts.fromJson(
                        conflictsBody([conflict('a')]))),
                child: const Text('open')))),
    'GET',
    '/v1/me/schedule-conflicts',
    (t, l) async {
      await t.tap(find.text('open'));
      await settle(t);
      // A row that is gone makes the sheet reload, which fails.
      await t.tap(find.textContaining('Səbinə'));
      await settle(t, 20);
    },
    false
  ),
  '8 profile': (const ProfileEditScreen(), 'GET', '/v1/me', null, false),
  '9 account e-mail': (const AccountEmailScreen(), 'GET', '/v1/me', null, false),
  // The flow loads the week and hands the step its error: see [_hoursError].
  '10 saved hours': (const SizedBox(), 'GET', '/v1/me/working-hours', null, false),
  '11 Home': (const Scaffold(body: HomeScreen()), 'GET', '/v1/appointments', null, false),
  '12 sectors': (
    SectorStep(onDone: () {}),
    'PATCH',
    '/v1/me/profile',
    (t, l) async {
      await t.tap(find.text(l.sector_barber));
      await settle(t, 2);
      await t.tap(find.byType(FilledButton));
      await settle(t);
    },
    true
  ),
  '12 name': (
    NameStep(onDone: (_) {}, onBack: () {}, initialName: 'Aynur'),
    'PATCH',
    '/v1/me/profile',
    (t, l) async {
      await t.tap(find.byType(FilledButton));
      await settle(t);
    },
    true
  ),
  '12 hours': (
    HoursStep(onDone: () {}, onBack: () {}),
    'PUT',
    '/v1/me/working-hours',
    (t, l) async {
      await t.tap(find.byType(FilledButton));
      await settle(t);
    },
    true
  ),
  '12 welcome': (
    const WelcomeScreen(),
    'PATCH',
    '/v1/me/profile',
    (t, l) async {
      await t.tap(find.text(l.welcome_cta));
      await settle(t);
    },
    true
  ),
};

void main() {
  setUpAll(initBakuTime);

  for (final MapEntry(key: name, value: (home, method, path, act, save))
      in _places.entries) {
    for (final lang in ['az', 'ru', 'en']) {
      for (final how in ['500', 'unreadable', '429', 'offline']) {
        // The save of the week does not read the body of a 200.
        if (name == '12 hours' && how == 'unreadable') continue;
        testWidgets('163-AC3 AC4: $name, $how, $lang', (t) async {
          final l = lookupAppLocalizations(Locale(lang));
          await pumpAuth(t, _api(how, method, path),
              home: name == '10 saved hours'
                  ? HoursStep(
                      onDone: () {},
                      onBack: () {},
                      saved: null,
                      loadError: _hoursError(how))
                  : home,
              locale: Locale(lang),
              size: const Size(390, 2000),
              overrides: [
                secureCacheProvider.overrideWithValue(NoCache()),
                bakuTodayProvider.overrideWithValue(testToday),
                // The real one: the screens of the account load it.
                meProvider.overrideWith((ref) => apiCall(() async {
                      final r = await ref
                          .watch(apiClientProvider)
                          .get<Map<String, dynamic>>('/v1/me');
                      return MeResponse.fromJson(r.data!);
                    })),
              ]);
          await act?.call(t, l);
          final expected = switch (how) {
            '429' => l.err_rate_limited_wait,
            'offline' => l.err_network,
            _ => save ? l.save_failed : l.cal_error_title,
          };
          expect(find.text(expected), findsOneWidget);
          expect(find.text(name == '11 Home' ? l.cal_retry : l.retry),
              findsOneWidget);
          // In the sheet the row that failed to open keeps its own line: it
          // has no button (spec, edge cases of Б-7).
          if (name != '7 conflicts sheet') {
            expect(find.text(l.error_generic), findsNothing);
          }
          await drain(t);
        });
      }
    }
  }
}
