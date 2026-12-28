// Batch 9 QA (Idrak): what lies between the tasks — the reload pause with the
// block of Home, unreadable answers on every screen that loads, the end of a
// session in the middle of an action, lost answers, the block and its lock.
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sheasy/app.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/api/api_models.dart' hide Appointment;
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/widgets/message.dart';
import 'package:sheasy/features/onboarding/presentation/hours_step.dart';
import 'package:sheasy/features/onboarding/presentation/name_step.dart';
import 'package:sheasy/features/onboarding/presentation/sector_step.dart';
import 'package:sheasy/features/onboarding/presentation/welcome_screen.dart';
import 'package:sheasy/features/onboarding/presentation/widgets/retry_snack.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/session_store.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/features/auth/domain/sign_in_providers.dart';
import 'package:sheasy/features/auth/presentation/sign_in_screen.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/features/clients/presentation/client_detail_screen.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/home/presentation/unclosed_screen.dart';
import 'package:sheasy/features/clients/presentation/clients_screen.dart';
import 'package:sheasy/features/online_booking/presentation/online_booking_screen.dart';
import 'package:sheasy/features/online_booking/presentation/widgets/buffer_picker.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/presentation/schedule_screen.dart';
import 'package:sheasy/features/services/presentation/service_edit_sheet.dart';
import 'package:sheasy/features/settings/presentation/session_exit.dart';
import 'package:sheasy/features/settings/presentation/account_email_screen.dart';
import 'package:sheasy/features/splash/splash_screen.dart';

import '../core/api/fake_backend.dart';
import '../core/widgets/visual_check.dart';
import '../test_me.dart';
import 'auth/auth_harness.dart';
import 'calendar/appointments_harness.dart' show appt;
import 'clients/clients_test.dart' show client;
import 'home/unclosed_block_test.dart' as home;

import 'schedule/schedule_harness.dart';

/// 22.12.2026, 11:00 in Baku.
final _now = DateTime.utc(2026, 12, 22, 7);

/// The whole server; [bad] answers instead of a path, [offline] = no network.
class _Server {
  bool offline = false;
  final bad = <String, (int, Object)>{};
  MeResponse me = onboardedMe;
  final schedule = ScheduleApi();

  /// Set → the answer of `PATCH /v1/me/profile` waits, then is lost if [lost].
  Completer<void>? patch;
  bool lost = false;
  bool offlineAfterPatch = false;

  /// Answers the list of clients instead of «Aysel».
  Future<(int, Object)> Function()? clients;

  List<Map<String, Object?>> items = [
    home.past('a1', 21, 18, name: 'Aysel'),
    home.past('a2', 22, 9, name: 'Kamala'),
  ];

  late final fake = FakeBackend((o) async {
    Never none() =>
        throw DioException.connectionError(requestOptions: o, reason: 'x');
    if (offline) none();
    final path = o.uri.path;
    if (bad['${o.method} $path'] case final reply?) return reply;
    if (path == '/v1/auth/refresh') return (401, err('INVALID_REFRESH_TOKEN'));
    switch ('${o.method} $path') {
      case 'GET /v1/me':
        return (200, me.toJson());
      case 'PATCH /v1/me/profile':
        await patch?.future;
        if (bad['PATCH $path'] case final reply?) return reply;
        final on = (o.data as Map)['bookingEnabled'] as bool?;
        if (on != null) me = _booking(on);
        if (offlineAfterPatch) offline = true;
        if (lost) none();
        return (200, me.toJson());
      case 'GET /v1/clients':
        if (clients case final own?) {
          return own().catchError((Object _) => none());
        }
        return (
          200,
          {'items': [client('c1', 'Aysel')], 'page': 0, 'size': 20, 'totalItems': 1}
        );
      case 'GET /v1/clients/c1':
        return (200, client('c1', 'Aysel'));
      case 'GET /v1/clients/c1/appointments':
        return (200, {
          'items': [
            appt(
                id: 'h1',
                startsAt: '2026-11-02T06:00:00Z',
                endsAt: '2026-11-02T07:00:00Z',
                serviceName: 'Keçmiş xidmət')
          ],
          'page': 0,
          'size': 100,
          'totalItems': 1
        });
      case 'GET /v1/services':
        return (200, {
          'items': [
            {
              'id': 's1',
              'name': 'Manikür',
              'durationMinutes': 30,
              'priceAmount': '10.00',
              'currency': 'AZN',
              'isActive': true,
              'publicVisible': true,
              'createdAt': '2026-12-01T00:00:00Z',
              'updatedAt': '2026-12-01T00:00:00Z',
            }
          ]
        });
      case 'GET /v1/appointments':
        final status = o.uri.queryParameters['status'];
        return (200, {
          'items': [
            for (final a in items)
              if (status == null || a['status'] == status) a
          ]
        });
    }
    if (path.endsWith('/status')) {
      final a = items.firstWhere((a) => a['id'] == o.uri.pathSegments[2])
        ..addAll((o.data as Map).cast());
      return (200, a);
    }
    return schedule.fake.handler(o);
  });

  List<String> asked(String path) => [
        for (final r in fake.requests)
          if (r.method == 'GET' && r.uri.path == path) '${r.uri}'
      ];
}

MeResponse _booking(bool on) => onboardedMe.copyWith(
    profile: onboardedMe.profile.copyWith(bookingEnabled: on),
    bookingReadiness: on
        ? const BookingReadiness(ready: true, missing: [])
        : const BookingReadiness(ready: false, missing: ['booking_disabled']));

void _test(String name, Future<void> Function(WidgetTester t) body) =>
    testWidgets(name, (t) => withClock(Clock.fixed(_now), () => body(t)));

/// One screen with the offline flag of the app.
Future<ProviderContainer> _screen(WidgetTester t, _Server s, Widget screen,
        {Size size = const Size(390, 1600)}) =>
    pumpAuth(t, s.fake, home: screen, size: size, overrides: [
      bakuTodayProvider.overrideWithValue(DateTime(2026, 12, 22)),
      secureCacheProvider.overrideWithValue(NoCache()),
      telLauncherProvider.overrideWithValue((_) async => true),
      meProvider.overrideWith((ref) async {
        final r = await ref
            .watch(apiClientProvider)
            .get<Map<String, dynamic>>('/v1/me');
        return MeResponse.fromJson(r.data!);
      }),
      apiClientProvider.overrideWith((ref) => buildApiDio(
            store: ref.watch(sessionStoreProvider),
            onSessionExpired: () async {},
            onOffline: (v) => ref.read(offlineProvider.notifier).state = v,
            adapter: s.fake,
            debug: false,
          )),
    ]);

/// The app itself, signed in, with the real end of a session.
Future<void> _app(WidgetTester t, _Server s) async {
  t.view
    ..physicalSize = const Size(390, 1600)
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({
    SessionStore.accessTokenKey: 'a',
    SessionStore.refreshTokenKey: 'r',
  });
  await t.pumpWidget(ProviderScope(
    overrides: [
      secureCacheProvider.overrideWithValue(NoCache()),
      apiClientProvider.overrideWith((ref) => buildApiDio(
            store: ref.watch(sessionStoreProvider),
            onSessionExpired: () => ref.read(sessionProvider.notifier).expire(),
            onOffline: (v) => ref.read(offlineProvider.notifier).state = v,
            adapter: s.fake,
            debug: false,
          )),
    ],
    child: const SheasyApp(),
  ));
  await t.pump(const Duration(seconds: 3)); // splash
  await settle(t, 15);
}

Future<void> _tap(WidgetTester t, String text) async {
  await t.ensureVisible(find.text(text).last);
  await t.pump();
  await t.tap(find.text(text).last);
  await settle(t);
}

bool _on(WidgetTester t) => t.widget<Switch>(find.byType(Switch)).value;

void main() {
  setUpAll(() async {
    initBakuTime();
    await (FontLoader('Roboto')
          ..addFont(rootBundle.load('assets/google_fonts/Inter-Regular.ttf')))
        .load();
  });

  group('TECH-111 with the block of Home', () {
    _test('after the pause Home asks once for each of its two blocks',
        (t) async {
      final s = _Server();
      final c = await _screen(t, s, Scaffold(body: HomeScreen(clock: _now)));
      Future<void> net(bool up) async {
        s.offline = !up;
        c.read(apiClientProvider).get<Object>('/v1/services').ignore();
        await settle(t, 2);
      }

      s.fake.requests.clear();
      await net(false);
      await net(true); // the first return: at once
      expect(s.asked('/v1/appointments').where((u) => u.contains('status')),
          hasLength(2));
      s.fake.requests.clear();
      for (var i = 0; i < 4; i++) {
        await net(false);
        await net(true);
      }
      expect(s.asked('/v1/appointments'), isEmpty);
      await settle(t, 110);
      expect(s.asked('/v1/appointments').where((u) => u.contains('status')),
          hasLength(2));
      expect(s.asked('/v1/appointments').where((u) => !u.contains('status')),
          isEmpty); // the day has not failed
      await drain(t);
    });

    _test('AC4: pull to refresh does not wait for the pause', (t) async {
      final s = _Server()..offline = true;
      final c = await _screen(t, s, Scaffold(body: HomeScreen(clock: _now)));
      Future<void> net(bool up) async {
        s.offline = !up;
        c.read(apiClientProvider).get<Object>('/v1/services').ignore();
        await settle(t, 2);
      }

      await net(true);
      await net(false);
      await net(true); // in the pause now
      s.fake.requests.clear();
      await t.fling(find.byType(CustomScrollView).first, const Offset(0, 400), 1200);
      await settle(t, 12);
      expect(s.asked('/v1/appointments'), hasLength(3));
      expect(find.text('Aysel'), findsOneWidget);
      await drain(t);
    });
  });

  // AC4 of the task has the clients, the services and Home.
  group('TECH-116: every other screen that loads', () {
    for (final body in ['{}', 'HTML', 'a JSON list']) {
      for (final (name, path, screen, item) in <(String, String, Widget, String)>[
        (
          'calendar',
          '/v1/appointments',
          Scaffold(body: CalendarScreen(clock: _now)),
          'Kamala'
        ),
        ('client card', '/v1/clients/c1', const ClientDetailScreen(clientId: 'c1'), 'Aysel'),
        (
          'history',
          '/v1/clients/c1/appointments',
          const ClientDetailScreen(clientId: 'c1'),
          'Keçmiş xidmət'
        ),
        ('working week', '/v1/me/working-hours', const ScheduleScreen(), 'Bazar ertəsi'),
        ('days off', '/v1/me/days-off', const ScheduleScreen(), 'İstirahət günü əlavə et'),
        ('online booking', '/v1/me', const OnlineBookingScreen(), 'Online qeyd qəbulu'),
        ('e-mail', '/v1/me', const AccountEmailScreen(), 'ali@sheasy.az'),
      ]) {
        _test('$name, $body: the error and retry, not the offline strip, '
            'no endless spinner; retry → the data', (t) async {
          final s = _Server()..bad['GET $path'] = (200, offContract[body]!);
          final c = await _screen(t, s, screen);
          await settle(t, 10);
          expect(t.takeException(), isNull);
          expect(find.byType(CircularProgressIndicator), findsNothing);
          expect(c.read(offlineProvider), isFalse);
          expect(find.textContaining('İnternet bağlantısı yoxdur'), findsNothing);
          final retry = find.text('Yenidən cəhd et');
          expect(retry, findsWidgets);
          s.bad.clear();
          await t.ensureVisible(retry.first);
          await t.tap(retry.first);
          await settle(t, 12);
          expect(retry, findsNothing);
          expect(find.textContaining(item), findsWidgets);
          await drain(t);
        });
      }

      _test('the block of Home, $body: its own error, the day stays', (t) async {
        final s = _Server();
        final day = s.fake.handler;
        final fake = FakeBackend((o) async =>
            o.uri.queryParameters['status'] != null &&
                    // The new online bookings load: only one list is missing.
                    o.uri.queryParameters['unseen'] == null &&
                    s.bad.isNotEmpty
                ? s.bad.values.first
                : await day(o));
        s.bad['x'] = (200, offContract[body]!);
        await pumpAuth(t, fake,
            home: Scaffold(body: HomeScreen(clock: _now)),
            size: const Size(390, 1600),
            overrides: [secureCacheProvider.overrideWithValue(NoCache()), bookedMe]);
        expect(find.text('Bağlanmamış qeydləri yükləmək alınmadı'), findsOneWidget);
        expect(find.text('Bu gün'), findsWidgets);
        s.bad.clear();
        await _tap(t, 'Yenidən cəhd et');
        expect(find.text('Aysel'), findsOneWidget);
        await drain(t);
      });
    }
  });

  group('TECH-102: a lost answer', () {
    /// Settings → «Online qeyd» as routes of one navigator.
    Widget start() => Builder(
        builder: (context) => Scaffold(
              body: TextButton(
                  onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => const OnlineBookingScreen())),
                  child: const Text('open')),
            ));

    _test('the switch follows the server when the re-read answers', (t) async {
      final s = _Server();
      await _screen(t, s, start());
      await _tap(t, 'open');
      s.lost = true;
      await t.tap(find.byType(Switch));
      await settle(t);
      expect(_on(t), isFalse);
      expect(find.byType(SnackBar), findsOneWidget);
      await drain(t);
    });

    for (final leave in [false, true]) {
      _test('no network for the re-read; the screen is opened again: $leave; '
          'network back → the switch as the server holds it', (t) async {
        final s = _Server()..patch = Completer();
        final c = await _screen(t, s, start());
        await _tap(t, 'open');
        await t.tap(find.byType(Switch));
        await settle(t, 2);
        s
          ..lost = true
          // The PATCH is saved; from here nothing connects.
          ..offlineAfterPatch = true
          ..patch!.complete();
        await settle(t);
        expect(_on(t), isTrue); // the re-read has failed
        expect(find.byType(SnackBar), findsOneWidget);
        if (leave) {
          await t.tap(find.byType(BackButton));
          await settle(t);
        }
        s
          ..offline = false
          ..offlineAfterPatch = false
          ..lost = false;
        c.read(apiClientProvider).get<Object>('/v1/services').ignore();
        await settle(t);
        if (leave) await _tap(t, 'open');
        await settle(t, 110);
        expect(s.me.profile.bookingEnabled, isFalse);
        expect(_on(t), isFalse);
        await drain(t);
      });
    }

    _test('TECH-130: opened again without a network, then with it; after a good '
        'load it is opened without a request', (t) async {
      final s = _Server();
      final c = await _screen(t, s, start());
      Future<void> reopen() async {
        await t.tap(find.byType(BackButton));
        await settle(t);
        await _tap(t, 'open');
      }

      await _tap(t, 'open');
      s
        ..lost = true
        ..offlineAfterPatch = true;
      await t.tap(find.byType(Switch));
      await settle(t);
      await reopen();
      expect(_on(t), isTrue);
      s
        ..lost = false
        ..offlineAfterPatch = false
        ..offline = false;
      c.read(apiClientProvider).get<Object>('/v1/services').ignore();
      await settle(t, 110);
      expect(_on(t), isFalse);
      s.fake.requests.clear();
      await reopen();
      expect(_on(t), isFalse);
      expect(s.fake.requests, isEmpty);
      await drain(t);
    });
  });

  group('the session ends in the middle of an action', () {
    Future<void> gone(WidgetTester t) async {
      expect(t.takeException(), isNull);
      expect(find.byType(SignInScreen).hitTestable(), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
      expect(
          find.descendant(
              of: find.byType(SnackBar),
              matching: find.textContaining('Sessiya')),
          findsOneWidget);
      await drain(t);
    }

    Future<void> push(WidgetTester t, Widget screen) async {
      unawaited(Navigator.of(t.element(find.byType(MainShell)))
          .push(MaterialPageRoute<void>(builder: (_) => screen)));
      await settle(t);
    }

    const over = (401, <String, Object>{
      'code': 'UNAUTHORIZED',
      'message': 'x',
      'traceId': 't'
    });

    _test('the booking switch', (t) async {
      final s = _Server();
      await _app(t, s);
      await push(t, const OnlineBookingScreen());
      s.bad['PATCH /v1/me/profile'] = over;
      await t.tap(find.byType(Switch));
      await settle(t, 15);
      await gone(t);
    });

    for (final (name, tap) in [
      ('switch', () => find.byType(Switch)),
      ('break', () => find.text('10 dəq')),
    ]) {
      for (final lost in [true, false]) {
        for (final next in [false, true]) {
          _test('TECH-130: signed out before the booking $name fails (no answer: '
              '$lost), the next account is in: $next: no message, no request',
              (t) async {
            final s = _Server()
              ..me = _booking(true)
              ..patch = Completer()
              ..lost = lost;
            await _app(t, s);
            final context = t.element(find.byType(MainShell));
            final c = ProviderScope.containerOf(context);
            await push(t, const OnlineBookingScreen());
            await t.tap(tap());
            await settle(t, 2);
            if (!lost) s.bad['PATCH /v1/me/profile'] = (500, err('INTERNAL'));
            await c.read(sessionProvider.notifier).signOutLocally();
            openSignIn(t.element(find.byType(OnlineBookingScreen)));
            if (next) {
              await settle(t);
              unawaited(c.read(completeSignInProvider)(
                  'b@sheasy.az',
                  const AuthSessionResponse(
                      accessToken: 'b',
                      refreshToken: 'b',
                      tokenType: 'Bearer',
                      expiresInSeconds: 900,
                      refreshExpiresInSeconds: 9000,
                      isNewUser: false)));
              await settle(t);
            }
            await t.pump();
            s.fake.requests.clear();
            s.patch!.complete();
            await settle(t, 15);
            expect(t.takeException(), isNull);
            expect(find.byType(SnackBar), findsNothing);
            expect(find.byType(SignInScreen), findsOneWidget);
            expect(s.asked('/v1/me'), isEmpty);
            await drain(t);
          });
        }
      }
    }

    // TECH-143, D-300: rows stay after a failed reload, but never the rows of
    // the account before.
    for (final onTheWay in [false, true]) {
      for (final lost in [true, false]) {
        _test('TECH-143: the next account on this phone cannot load its clients '
            '(no answer: $lost): the error screen, no client of the last one; '
            'its reload was on the way: $onTheWay', (t) async {
          final s = _Server();
          await _app(t, s);
          final c =
              ProviderScope.containerOf(t.element(find.byType(MainShell)));
          Future<void> openClients() async {
            c.read(mainTabIndexProvider.notifier).state = clientsTabIndex;
            await settle(t);
          }

          await openClients();
          expect(find.text('Aysel').hitTestable(), findsOneWidget);
          final old = Completer<(int, Object)>();
          if (onTheWay) {
            s.clients = () => old.future;
            await t.drag(find.byType(CustomScrollView).hitTestable(),
                const Offset(0, 500));
            await settle(t, 5);
          }
          await c.read(sessionProvider.notifier).signOutLocally();
          openSignIn(t.element(find.byType(MainShell)));
          await settle(t);
          s
            ..items = []
            ..clients = () async =>
                lost ? throw Exception('no network') : (500, err('INTERNAL'));
          unawaited(c.read(completeSignInProvider)(
              'b@sheasy.az',
              const AuthSessionResponse(
                  accessToken: 'b',
                  refreshToken: 'b',
                  tokenType: 'Bearer',
                  expiresInSeconds: 900,
                  refreshExpiresInSeconds: 9000,
                  isNewUser: false)));
          await settle(t);
          unawaited(Navigator.of(t.element(find.byType(SignInScreen)))
              .pushAndRemoveUntil(
                  MaterialPageRoute<void>(builder: (_) => const MainShell()),
                  (_) => false));
          await settle(t);
          final asked = s.asked('/v1/clients').length;
          await openClients();
          expect(s.asked('/v1/clients').length, greaterThan(asked));

          void look() {
            expect(find.byType(StateMessage).hitTestable(), findsOneWidget);
            expect(find.byType(StaleNotice), findsNothing);
            expect(find.text('Aysel', skipOffstage: false), findsNothing);
            expect(t.takeException(), isNull);
          }

          look();
          if (onTheWay) {
            old.complete((
              200,
              {
                'items': [client('c1', 'Aysel')],
                'page': 0,
                'size': 20,
                'totalItems': 1
              }
            ));
            await settle(t);
            look();
          }
          await drain(t);
        });
      }
    }

    _test('a special day is saved', (t) async {
      final s = _Server();
      s.schedule.daysOff.add(dayOff('d1', '2026-12-31', '2026-12-31'));
      await _app(t, s);
      await push(t, const ScheduleScreen());
      s.bad['PATCH /v1/me/days-off/d1'] = over;
      await _tap(t, '31 dekabr');
      await t.enterText(find.byType(TextField).last, 'Bayram');
      await settle(t, 2);
      await _tap(t, 'Saxla');
      await settle(t, 10);
      await gone(t);
    });

    _test('the delete dialog', (t) async {
      final s = _Server();
      s.schedule.daysOff.add(dayOff('d1', '2026-12-31', '2026-12-31'));
      await _app(t, s);
      await push(t, const ScheduleScreen());
      s.bad['DELETE /v1/me/days-off/d1'] = over;
      await _tap(t, '31 dekabr');
      await _tap(t, 'Sil');
      await t.tap(
          find.descendant(of: find.byType(Dialog), matching: find.text('Sil')));
      await settle(t, 15);
      await gone(t);
    });

    _test('«Tamamlandı» on «Hamısı»', (t) async {
      final s = _Server()
        ..items = [for (var i = 0; i < 4; i++) home.past('m$i', 21, 10 + i)];
      await _app(t, s);
      await _tap(t, 'Hamısı (4)');
      s.bad['POST /v1/appointments/m3/status'] = over;
      await t.tap(find
          .descendant(
              of: find.byType(UnclosedScreen), matching: find.byType(FilledButton))
          .first);
      await settle(t, 15);
      await gone(t);
    });
  });

  group('FB-13b: the lock and the last row', () {
    Finder close(String id) => find.descendant(
        of: find.byKey(ValueKey(id)).last, matching: find.byType(FilledButton));

    _test('a tap right after the price sheet has closed a row goes nowhere',
        (t) async {
      final s = _Server();
      await _app(t, s);
      await t.tap(find.descendant(
          of: find.byKey(const ValueKey('a2')),
          matching: find.byIcon(LucideIcons.ellipsisVertical)));
      await settle(t, 6);
      await _tap(t, 'Qiyməti dəyiş və tamamla');
      s.fake.requests.clear();
      await t.tap(find.byType(FilledButton).last);
      // Until the sheet starts to leave, then at once on the row under it.
      for (var i = 0; i < 40 && find.byKey(const ValueKey('a2')).evaluate().isNotEmpty; i++) {
        await t.pump(const Duration(milliseconds: 20));
      }
      expect(find.byKey(const ValueKey('a2')), findsNothing);
      await t.tapAt(t.getCenter(close('a1')));
      await settle(t, 3);
      expect([
        for (final r in s.fake.requests)
          if (r.method != 'GET') r.uri.path
      ], ['/v1/appointments/a2/status']);
      await drain(t);
    });

    _test('a double tap on the last row of «Hamısı» does not press Home under it',
        (t) async {
      final s = _Server()
        ..items = [for (var i = 0; i < 4; i++) home.past('m$i', 21, 10 + i)];
      await _app(t, s);
      await _tap(t, 'Hamısı (4)');
      for (final a in s.items.skip(1)) {
        await t.tap(close('${a['id']}'));
        await settle(t, 12);
      }
      s.fake.requests.clear();
      final at = t.getCenter(close('m0'));
      await t.tapAt(at);
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 40));
        await t.tapAt(at);
      }
      await settle(t, 15);
      expect(find.byType(UnclosedScreen), findsNothing);
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
      expect([
        for (final r in s.fake.requests)
          if (r.method != 'GET') r.uri.path
      ], ['/v1/appointments/m0/status']);
      await drain(t);
    });
  });

  // The developer's check of 320 is 693 high; the small iPhone SE is 568.
  group('TECH-106 at 320 × 568: the message is whole and above the buttons', () {
    for (final (name, screen) in <(String, Widget)>[
      ('sectors', SectorStep(onDone: () {})),
      ('name', NameStep(onDone: (_) {}, onBack: () {}, initialName: 'Leyla')),
      ('hours', HoursStep(onDone: () {}, onBack: () {})),
      ('welcome', const WelcomeScreen()),
      ('profile', const ProfileEditScreen()),
    ]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        for (final keyboard in [
          0.0,
          if (name == 'name' || name == 'profile') 253.0,
        ]) {
          _test('$name, ×$scale, keyboard $keyboard', (t) async {
            useTextScale(t, scale);
            await _screen(t, _Server(), screen, size: const Size(320, 568));
            await loadInter(t);
            if (keyboard > 0) {
              await t.showKeyboard(find.byType(TextField).first);
              t.view.viewInsets = FakeViewPadding(bottom: keyboard);
            }
            await settle(t, 4);
            var pressed = 0;
            showRetrySnack(t.element(find.byType(PinnedBlock)),
                const ApiError(ApiError.unknown), () => pressed++);
            await settle(t, 6);
            expect(t.takeException(), isNull);
            final box = messageBox(t);
            expect(box.top, greaterThanOrEqualTo(0));
            expect(box.bottom,
                lessThanOrEqualTo(t.getRect(find.byType(PinnedBlock)).top - 7.9));
            await t.tap(find.byType(SnackBarAction));
            expect(pressed, 1);
            await drain(t);
          });
        }
      }
    }
  });

  for (final locale in ['az', 'ru', 'en']) {
    _test('«Hamısı» at 320 pt and text ×2, $locale: nothing is cut', (t) async {
      final s = _Server()
        ..items = [
          for (var i = 0; i < 12; i++)
            home.past('m$i', 21 - i ~/ 9, 18 - i % 9,
                name: 'Səbinə Quliyeva-Məmmədzadə')
        ];
      useTextScale(t, 2);
      await pumpAuth(t, s.fake,
          locale: Locale(locale),
          size: const Size(320, 700),
          home: UnclosedScreen(
              range: ValueNotifier(unclosedRange(DateTime(2026, 12, 22))), now: () => _now),
          overrides: [secureCacheProvider.overrideWithValue(NoCache())]);
      await loadInter(t);
      await settle(t, 4);
      expect(t.takeException(), isNull);
      expectNotCut(t, find.byType(UnclosedScreen));
      await drain(t);
    });
  }

  // TECH-124: what batch9_look_test and booking_switch_test do not cover.
  group('TECH-124', () {
    List<double> opacity(WidgetTester t) => [
          for (final w in t.widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity)))
            w.opacity
        ];

    for (final lost in [true, false]) {
      _test('«Online qeyd»: a slow save fails (no answer: $lost) → pale, then '
          'back as before, and the next tap is taken', (t) async {
        final s = _Server()
          ..me = _booking(true)
          ..patch = Completer();
        await _screen(t, s, const OnlineBookingScreen());
        if (!lost) s.bad['PATCH /v1/me/profile'] = (500, err('INTERNAL'));
        await t.tap(find.byType(Switch));
        if (lost) {
          await settle(t);
          expect(opacity(t), [0.5, 0.5]);
          s
            ..offline = true
            ..lost = true
            ..patch!.complete();
        }
        await settle(t);
        expect(find.byType(SnackBar), findsOneWidget);
        expect(opacity(t), [1, 1]);
        s
          ..offline = false
          ..lost = false
          ..patch = null
          ..bad.clear();
        final was = _on(t);
        await t.tap(find.byType(Switch));
        await settle(t);
        expect(_on(t), !was);
        await drain(t);
      });
    }

    _test('«Online qeyd» is left before 300 ms: no error', (t) async {
      final s = _Server()
        ..me = _booking(true)
        ..patch = Completer();
      await _screen(
          t,
          s,
          Builder(
              builder: (context) => Scaffold(
                  body: TextButton(
                      onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                              builder: (_) => const OnlineBookingScreen())),
                      child: const Text('open')))));
      await _tap(t, 'open');
      await t.tap(find.byType(Switch));
      await t.pump(const Duration(milliseconds: 100));
      await t.tap(find.byType(BackButton));
      await settle(t);
      expect(find.byType(OnlineBookingScreen), findsNothing);
      s.patch!.complete();
      await settle(t);
      expect(t.takeException(), isNull);
      expect(find.byType(SnackBar), findsNothing);
      await drain(t);
    });

    for (final locale in ['az', 'ru', 'en']) {
      for (final scale in [1.3, 2.0]) {
        _test('320 pt, ×$scale, $locale: the break and the switch are whole',
            (t) async {
          useTextScale(t, scale);
          await pumpAuth(t, (_Server()..me = _booking(false)).fake,
              locale: Locale(locale),
              size: const Size(320, 2600),
              home: const OnlineBookingScreen());
          await loadInter(t);
          expect(t.takeException(), isNull);
          expectNotCut(t, find.byType(BufferPicker));
          final chips = find.descendant(
              of: find.byType(BufferPicker),
              matching: find.byType(AnimatedContainer));
          expect(chips, findsNWidgets(6));
          for (var i = 0; i < 6; i++) {
            final r = t.getRect(chips.at(i));
            expect(r.left, greaterThanOrEqualTo(0));
            expect(r.right, lessThanOrEqualTo(320));
            expect(r.height, greaterThanOrEqualTo(44));
          }
          await drain(t);
        });
      }
    }

    for (final (name, screen) in <(String, Widget)>[
      ('welcome', const WelcomeScreen()),
      ('sign-in', const SignInScreen()),
      ('sectors', SectorStep(onDone: () {})),
      ('name', NameStep(onDone: (_) {}, onBack: () {}, initialName: 'Leyla')),
      ('hours', HoursStep(onDone: () {}, onBack: () {})),
      ('profile', const ProfileEditScreen()),
      ('calendar', Scaffold(body: CalendarScreen(clock: _now))),
      ('client', const ClientDetailScreen(clientId: 'c1')),
      ('schedule', const ScheduleScreen()),
      ('online booking', const OnlineBookingScreen()),
      ('e-mail', const AccountEmailScreen()),
    ]) {
      _test('every text is in Inter: $name', (t) async {
        await _screen(t, _Server()..me = _booking(true), screen);
        await settle(t, 10);
        final other = <String>{};
        var seen = 0;
        void visit(InlineSpan span, TextStyle? parent) {
          if (span is! TextSpan) return;
          final style = parent?.merge(span.style) ?? span.style;
          final text = span.text ?? '';
          // Icons are glyphs of the private use area.
          if (text.trim().isNotEmpty &&
              !text.runes.every((r) => r >= 0xE000 && r <= 0xF8FF)) {
            seen++;
            if (!(style?.fontFamily ?? '').startsWith('Inter_')) other.add(text);
          }
          span.children?.forEach((c) => visit(c, style));
        }

        for (final p in t.renderObjectList<RenderParagraph>(find.byType(RichText))) {
          visit(p.text, null);
        }
        expect(seen, greaterThan(2));
        // The wordmark on sign-in has its own font.
        expect(other.difference({'sheasy'}), isEmpty);
        await drain(t);
      });
    }
  });

  // TECH-132: what batch9_look_test does not cover.
  group('TECH-132', () {
    for (final locale in ['az', 'ru', 'en']) {
      for (final width in [320.0, 393.0]) {
        for (final scale in [1.0, 2.0]) {
          _test('«Başqa…» in the edit mode, $locale, $width, ×$scale: whole, '
              'a quick value takes over', (t) async {
            useTextScale(t, scale);
            await pumpAuth(t, _Server().fake,
                locale: Locale(locale),
                size: Size(width, 2000),
                home: Scaffold(
                    body: ServiceEditSheet(
                        service: Service(
                            id: 's1',
                            name: 'Manikür',
                            durationMinutes: 75,
                            priceAmount: '10.00',
                            currency: 'AZN',
                            isActive: true,
                            publicVisible: true,
                            createdAt: _now,
                            updatedAt: _now))));
            await loadInter(t);
            await settle(t, 4);
            expect(t.takeException(), isNull);
            final wrap = find.byType(Wrap).first;
            expectNotCut(t, wrap);
            final chips = find.descendant(of: wrap, matching: find.byType(InkWell));
            expect(chips, findsNWidgets(6));
            for (var i = 0; i < 6; i++) {
              final r = t.getRect(chips.at(i));
              expect(r.left, greaterThanOrEqualTo(20));
              expect(r.right, lessThanOrEqualTo(width - 20));
              expect(r.height, greaterThanOrEqualTo(44));
            }
            Color? fill(int i) => (t
                    .widget<Container>(find.descendant(
                        of: chips.at(i), matching: find.byType(Container)))
                    .decoration! as BoxDecoration)
                .color;
            final on = fill(5);
            expect(fill(0), isNot(on));
            await t.tap(chips.first);
            await settle(t, 4);
            expect(fill(0), on);
            expect(fill(5), isNot(on));
            await drain(t);
          });
        }
      }

      _test('the splash at 320 × 568 and text ×2, $locale: nothing overflows',
          (t) async {
        useTextScale(t, 2);
        await pumpAuth(t, _Server().fake,
            locale: Locale(locale),
            size: const Size(320, 568),
            home: SplashScreen(onComplete: () {}));
        await loadInter(t);
        await settle(t, 10);
        expect(t.takeException(), isNull);
        final word = t.getRect(find.text('sheasy'));
        expect(word.left, greaterThanOrEqualTo(0));
        expect(word.right, lessThanOrEqualTo(320));
        expectNotCut(t, find.byType(SplashScreen));
        await drain(t);
      });
    }
  });
}
