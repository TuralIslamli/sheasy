// TECH-64 M-9 (D-185): once the «no connection» strip goes out, what is in an
// error state loads again, once; what has loaded is not asked for again.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/features/clients/presentation/client_detail_screen.dart';
import 'package:sheasy/features/online_booking/presentation/online_booking_screen.dart';
import 'package:sheasy/features/schedule/presentation/schedule_screen.dart';
import 'package:sheasy/features/settings/presentation/account_email_screen.dart';

import 'core/api/fake_backend.dart';
import 'features/auth/auth_harness.dart';
import 'features/online_booking/online_booking_harness.dart';

/// Serves [ok] except the paths in [down] (500, or no answer when [offline]) and counts GETs.
class _Api {
  _Api(this.ok, this.down, {this.offline = false});

  final Object Function(String path) ok;
  final Set<String> down;

  /// The [down] paths get no answer at all instead of the 500.
  final bool offline;

  late final fake = FakeBackend((o) async {
    if (!down.contains(o.uri.path)) return (200, ok(o.uri.path));
    if (offline) {
      throw DioException.connectionError(requestOptions: o, reason: 'offline');
    }
    return (500, err('INTERNAL'));
  });

  int gets(String path) => fake.requests
      .where((RequestOptions r) => r.method == 'GET' && r.uri.path == path)
      .length;
}

Future<void> _backOnline(WidgetTester t, Type screen) async {
  final c = ProviderScope.containerOf(t.element(find.byType(screen)));
  c.read(offlineProvider.notifier).state = true;
  await t.pump();
  c.read(offlineProvider.notifier).state = false;
  await settle(t, 8);
}

/// The strip goes out: exactly one more GET of each failed path, none of the
/// others; a second time, with everything loaded, nothing is asked.
Future<void> _check(WidgetTester t, _Api api, Type screen,
    {required List<String> failed, List<String> loaded = const []}) async {
  final before = {for (final p in [...failed, ...loaded]) p: api.gets(p)};
  api.down.clear();
  await _backOnline(t, screen);
  for (final p in failed) {
    expect(api.gets(p), before[p]! + 1, reason: p);
  }
  for (final p in loaded) {
    expect(api.gets(p), before[p], reason: p);
  }
  await _backOnline(t, screen);
  for (final p in failed) {
    expect(api.gets(p), before[p]! + 1, reason: p);
  }
  await drain(t);
}

const _client = '/v1/clients/c1';
const _history = '/v1/clients/c1/appointments';
const _hours = '/v1/me/working-hours';
const _daysOff = '/v1/me/days-off';
const _specialDays = '/v1/me/special-days';
const _conflicts = '/v1/me/schedule-conflicts';

Object _schedule(String path) => switch (path) {
      _hours => {
          'days': [
            for (var wd = 1; wd <= 7; wd++)
              {'weekday': wd, 'isWorking': false, 'start': null, 'end': null, 'breaks': <Object>[]}
          ]
        },
      _conflicts => {'items': <Object>[], 'total': 0},
      _ => {'items': <Object>[]},
    };

Object _clientBody(String path) => path == _history
    ? {'items': <Object>[], 'page': 0, 'size': 100, 'totalItems': 0}
    : {
        'id': 'c1',
        'name': 'Aysel',
        'phoneNumber': null,
        'notes': null,
        'visitsCount': 0,
        'lastVisitAt': null,
        'nextAppointmentAt': null,
        'totalSpentAmount': '0.00',
        'currency': 'AZN',
        'createdAt': '2026-11-01T08:00:00Z',
        'updatedAt': '2026-11-01T08:00:00Z',
      };

void main() {
  for (final (kind, offline) in [('500', false), ('no answer', true)]) {
    for (final (name, down, loaded) in [
      ('client and history', [_client, _history], <String>[]),
      ('history only', [_history], [_client]),
    ]) {
      testWidgets('client card: $name ($kind)', (t) async {
        final api = _Api(_clientBody, {...down}, offline: offline);
        await pumpAuth(t, api.fake, home: const ClientDetailScreen(clientId: 'c1'));
        await _check(t, api, ClientDetailScreen, failed: down, loaded: loaded);
      });
    }

    for (final (name, down, loaded) in [
      ('working hours', [_hours], <String>[]),
      ('days off, special days and conflicts', [_daysOff, _specialDays, _conflicts], [_hours]),
    ]) {
      testWidgets('«İş qrafiki»: $name ($kind)', (t) async {
        final api = _Api(_schedule, {...down}, offline: offline);
        await pumpAuth(t, api.fake,
            home: const ScheduleScreen(), size: const Size(390, 1600));
        await _check(t, api, ScheduleScreen, failed: down, loaded: loaded);
      });
    }

    testWidgets('«Online qeyd»: profile ($kind)', (t) async {
      final api = _Api((_) => meJson(readyMe), {'/v1/me'}, offline: offline);
      await pumpAuth(t, api.fake, home: const OnlineBookingScreen());
      await _check(t, api, OnlineBookingScreen, failed: ['/v1/me']);
    });

    testWidgets('account e-mail: /v1/me ($kind)', (t) async {
      final api = _Api((_) => meJson(readyMe), {'/v1/me'}, offline: offline);
      await pumpAuth(t, api.fake, home: const AccountEmailScreen(), overrides: [
        meProvider.overrideWith((ref) async {
          final r = await ref.watch(apiClientProvider).get<Map<String, dynamic>>('/v1/me');
          return MeResponse.fromJson(r.data!);
        }),
      ]);
      await _check(t, api, AccountEmailScreen, failed: ['/v1/me']);
    });
  }
}
