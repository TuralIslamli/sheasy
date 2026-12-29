// TECH-116: an answer that cannot be read is an ordinary ApiError, not a
// success, not «no network» and not an error the screens do not catch.
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/storage/session_store.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/auth/data/auth_repository.dart';
import 'package:sheasy/features/calendar/data/appointments_repository.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/clients/data/clients_repository.dart';
import 'package:sheasy/features/onboarding/data/onboarding_repository.dart';
import 'package:sheasy/features/online_booking/data/online_booking_repository.dart';
import 'package:sheasy/features/online_booking/domain/online_booking_providers.dart';
import 'package:sheasy/features/schedule/data/days_off_repository.dart';
import 'package:sheasy/features/schedule/data/working_hours_repository.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';
import 'package:sheasy/features/services/data/services_repository.dart';
import 'package:sheasy/features/settings/data/account_repository.dart';

import '../../features/calendar/appointments_harness.dart' show appt;
import '../../test_me.dart';
import 'fake_backend.dart';

final _day = DateTime(2026, 12, 24);
const _service = {'name': 'Saç', 'durationMinutes': 30, 'priceAmount': '10.00'};

/// Every method that reads the body.
final _reads = <String, Future<Object?> Function(Dio)>{
  'legal': (d) => AuthRepository(d).legalVersions(),
  'start': (d) => AuthRepository(d).startEmail('a@b.az', 'az'),
  'verify': (d) => AuthRepository(d)
      .verifyEmail(challengeId: 'c', code: '123456', locale: 'az'),
  'email change': (d) => AccountRepository(d).startEmailChange('a@b.az', 'az'),
  'verify current': (d) => AccountRepository(d).verifyCurrent('c', '123456'),
  'resend new': (d) => AccountRepository(d).resendNew('c'),
  'confirm email': (d) => AccountRepository(d)
      .confirmEmailChange(challengeId: 'c', code: '123456', refreshToken: 'r'),
  'deletion code': (d) => AccountRepository(d).requestDeletionCode('az'),
  'onboarding': (d) =>
      OnboardingRepository(d).updateProfile({'onboardingCompleted': true}),
  'booking settings': (d) =>
      OnlineBookingRepository(d).updateBookingSettings(bookingEnabled: true),
  'profile': (d) => OnlineBookingRepository(d).updateProfile(displayName: 'A'),
  'slug check': (d) => OnlineBookingRepository(d).checkSlugAvailability('leyla'),
  'services': (d) => ServicesRepository(d).list(),
  'new service': (d) => ServicesRepository(d).create(_service),
  'service': (d) => ServicesRepository(d).update('s', _service),
  'week': (d) => WorkingHoursRepository(d).get(),
  'days off': (d) => DaysOffRepository(d).list(),
  'new day off': (d) => DaysOffRepository(d).create(_day, _day, null),
  'day off': (d) => DaysOffRepository(d).update('d', {'label': 'A'}),
  'special days': (d) => DaysOffRepository(d).specialDays(),
  'conflicts': (d) => DaysOffRepository(d).conflicts(),
  'clients': (d) => ClientsRepository(d).list(),
  'client by phone': (d) => ClientsRepository(d).findByPhone('501112233'),
  'client': (d) => ClientsRepository(d).get('c'),
  'edit client': (d) => ClientsRepository(d).update('c', {'name': 'A'}),
  'history': (d) => ClientsRepository(d).history('c'),
  'appointments': (d) => _appointments(d).list(_day, _day),
  'appointment': (d) => _appointments(d).get('a'),
  'status': (d) =>
      _appointments(d).changeStatus('a', AppointmentStatus.completed),
  'new appointment': (d) => _appointments(d).create({
        'startsAt': '2026-12-24T10:00:00Z',
        'durationMinutes': 30,
        'serviceName': 'Saç',
        'priceAmount': '10.00',
        'client': {'name': 'A'},
      }),
  'edit appointment': (d) => _appointments(d).update('a', {'notes': 'A'}),
  'client search': (d) => _appointments(d).searchClients('A'),
};

/// Every write whose body is not read.
final _writes = <String, Future<void> Function(Dio)>{
  'PUT week': (d) => WorkingHoursRepository(d).put(mockWeekState()),
  'PUT week, onboarding': (d) => OnboardingRepository(d).replaceWorkingHours([]),
  'PUT slug': (d) => OnlineBookingRepository(d).updateSlug('leyla'),
  'PATCH locale': (d) => AccountRepository(d).setLocale('az', session: 0),
  'POST logout': (d) => AccountRepository(d).logout('r', 'd'),
  'POST logout-all': (d) => AccountRepository(d).logoutAll(),
  'DELETE account': (d) => AccountRepository(d).deleteAccount('c', '123456'),
  'DELETE service': (d) => ServicesRepository(d).delete('s'),
  'DELETE day off': (d) => DaysOffRepository(d).delete('d'),
  'POST day off, one date': (d) => DaysOffRepository(d).closeDay(_day),
  'PUT special day': (d) =>
      DaysOffRepository(d).putSpecialDay(_day, mockWeekState().first),
  'DELETE special day': (d) => DaysOffRepository(d).deleteSpecialDay(_day),
  'DELETE client': (d) => ClientsRepository(d).delete('c'),
};

AppointmentsRepository _appointments(Dio d) =>
    AppointmentsRepository(d, SecureCache());

final _unknown =
    throwsA(isA<ApiError>().having((e) => e.code, 'code', ApiError.unknown));

void main() {
  late List<bool> offline;
  late List<String> logs;

  setUp(() {
    initBakuTime();
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    offline = [];
    logs = [];
    final old = debugPrint;
    debugPrint = (m, {wrapWidth}) => logs.add(m ?? '');
    addTearDown(() => debugPrint = old);
  });

  /// As in a debug build: with the log (AC8).
  Dio dio(Handler answer) => buildApiDio(
      store: SessionStore(),
      onSessionExpired: () async {},
      onOffline: offline.add,
      adapter: FakeBackend(answer),
      debug: true);

  void expectSilent() {
    expect(logs, isNotEmpty);
    for (final part in ['Leyla', '50111', 'salon', '123456', 'a@b']) {
      expect(logs.join('\n'), isNot(contains(part)));
    }
  }

  for (final MapEntry(key: what, value: body) in offContract.entries) {
    group('200 with $what', () {
      for (final MapEntry(key: name, value: read) in _reads.entries) {
        test('AC1, AC2, AC8: $name → UNKNOWN, not «no network»', () async {
          await expectLater(read(dio((_) async => (200, body))), _unknown);
          expect(offline, everyElement(isFalse));
          expectSilent();
        });
      }

      final fails = what == 'HTML' || what == 'broken JSON';
      for (final MapEntry(key: name, value: write) in _writes.entries) {
        test('AC6: $name → ${fails ? 'a refusal' : 'a success'}', () async {
          final done = write(dio((_) async => (200, body)));
          await expectLater(done, fails ? _unknown : completes);
          expect(offline, everyElement(isFalse));
          expectSilent();
        });
      }

      test('/v1/me → UNKNOWN from both providers', () async {
        final c = ProviderContainer(overrides: [
          apiClientProvider.overrideWithValue(dio((_) async => (200, body))),
        ]);
        addTearDown(c.dispose);
        await expectLater(c.read(meProvider.future), _unknown);
        c.read(profileNotifierProvider);
        await pumpEventQueue();
        final profile = c.read(profileNotifierProvider);
        expect(profile.isLoading, isFalse);
        expect(profile.errorCode, ApiError.unknown);
      });

      test('AC7: a profile saved with it does not stay loading', () async {
        Object answer = body;
        final c = ProviderContainer(overrides: [
          apiClientProvider.overrideWithValue(dio((_) async => (200, answer))),
        ]);
        addTearDown(c.dispose);
        final notifier = c.read(profileNotifierProvider.notifier);
        await pumpEventQueue();
        await expectLater(notifier.updateProfile(displayName: 'A'), _unknown);
        expect(c.read(profileNotifierProvider).isLoading, isFalse);
        // The switch and the break in «Online qeyd» react (TECH-102).
        answer = onboardedMe.toJson();
        await notifier.updateBookingSettings(bookingEnabled: true);
        expect(c.read(profileNotifierProvider).me, onboardedMe);
      });
    });
  }

  for (final MapEntry(key: name, value: write) in _writes.entries) {
    test('AC6: $name, 204 without a body → a success', () async {
      await write(dio((_) async => (204, const RawBody('', ''))));
    });
  }

  test('AC9: no connection → NETWORK, the strip', () async {
    final d = dio((o) async => throw DioException.connectionError(
        requestOptions: o, reason: 'offline'));
    await expectLater(ServicesRepository(d).list(),
        throwsA(isA<ApiError>().having((e) => e.isOffline, 'offline', isTrue)));
    expect(offline, [true]);
  });

  test('rule 9: an error status with a page → UNKNOWN with the status',
      () async {
    final d = dio((_) async => (502, offContract['HTML']!));
    await expectLater(
        ServicesRepository(d).list(),
        throwsA(isA<ApiError>()
            .having((e) => e.code, 'code', ApiError.unknown)
            .having((e) => e.status, 'status', 502)
            // The server refused: nothing to load again.
            .having((e) => e.isUnreadable, 'unreadable', isFalse)));
  });

  for (final body in ['HTML', 'broken JSON']) {
    test('rule 6: the refresh gets $body → still signed in', () async {
      FlutterSecureStorage.setMockInitialValues({
        SessionStore.accessTokenKey: 'a',
        SessionStore.refreshTokenKey: 'r',
      });
      var expired = 0;
      final store = SessionStore();
      final d = buildApiDio(
          store: store,
          onSessionExpired: () async => expired++,
          adapter: FakeBackend((o) async => o.path.endsWith('refresh')
              ? (200, offContract[body]!)
              : (401, err('UNAUTHORIZED'))),
          debug: false);
      await expectLater(ServicesRepository(d).list(), throwsA(isA<ApiError>()));
      expect(expired, 0);
      expect(await store.refreshToken(), 'r');
    });
  }

  test('AC8: a parsing error that quotes the answer is not quoted in the log',
      () async {
    final d = dio((_) async => (
          200,
          appt(id: 'a1', startsAt: leaked, endsAt: '2026-12-02T07:00:00Z')
        ));
    await expectLater(
        AppointmentsRepository(d, SecureCache()).get('a1'), _unknown);
    expect(logs.join('\n'), contains('unreadable answer'));
    expect(logs.join('\n'), isNot(contains(leaked)));
  });

  group('rule 8: the week', () {
    List<Map<String, Object?>> days() => [
          for (var wd = 1; wd <= 7; wd++)
            {
              'weekday': wd,
              'isWorking': wd < 7,
              'start': wd < 7 ? '10:00' : null,
              'end': wd < 7 ? '19:00' : null,
              'breaks': <Object>[],
            }
        ];

    test('all fields → read', () => expect(parseWeekFromApi(days()), hasLength(7)));

    for (final (what, spoil) in <(String, void Function(List<Map<String, Object?>>))>[
      ('no days', (d) => d.clear()),
      ('six days', (d) => d.removeLast()),
      ('no isWorking', (d) => d[0].remove('isWorking')),
      ('no breaks', (d) => d[0].remove('breaks')),
      ('a working day without its start', (d) => d[0].remove('start')),
      ('a working day without its end', (d) => d[0]['end'] = null),
      ('a break without its end', (d) => d[0]['breaks'] = [{'start': '13:00'}]),
    ]) {
      test('$what → UNKNOWN', () async {
        final week = days();
        spoil(week);
        await expectLater(
            WorkingHoursRepository(dio((_) async => (200, {'days': week}))).get(),
            _unknown);
      });
    }
  });
}
