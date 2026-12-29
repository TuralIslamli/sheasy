import 'dart:async';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/app.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/api/mock/mock_adapter.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/providers/locale_provider.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/storage/session_store.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/navigation/sheasy_fab.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/auth/domain/email_format.dart';
import 'package:sheasy/features/auth/presentation/sign_in_screen.dart';
import 'package:hive/hive.dart';
import 'package:pinput/pinput.dart';
import 'package:sheasy/features/auth/domain/sign_in_providers.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/features/home/presentation/widgets/home_header.dart';
import 'package:sheasy/features/onboarding/presentation/name_step.dart';
import 'package:sheasy/features/onboarding/presentation/sector_step.dart';
import 'package:sheasy/features/settings/presentation/settings_screen.dart';
import 'package:sheasy/features/splash/splash_screen.dart';
import 'package:sheasy/features/services/presentation/services_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'awkward_days.dart';
import 'core/api/fake_backend.dart';
import 'features/online_booking/online_booking_harness.dart' show meJson;
import 'test_me.dart';

class _NoDiskCache extends SecureCache {
  bool wiped = false;
  @override
  Future<void> wipe() async => wiped = true;
  @override
  Future<Box<T>> open<T>(String name) async => throw HiveError('no cache');
}

class _BrokenCache extends _NoDiskCache {
  @override
  Future<void> wipe() async => throw StateError('disk');
}

/// With [api]: the real `/v1/me` and the real session expiry, over [api].
Future<ProviderContainer> _pumpApp(WidgetTester tester, _NoDiskCache cache,
    {bool dark = true,
    bool signedIn = true,
    bool keepStorage = false,
    bool firstFrameOnly = false,
    MeResponse? me,
    Map<String, Object> prefs = const {},
    FakeBackend? api}) async {
  SharedPreferences.setMockInitialValues({'sheasy_dark': dark, ...prefs});
  if (!keepStorage) {
    FlutterSecureStorage.setMockInitialValues({
      if (signedIn) SessionStore.accessTokenKey: 'a',
      if (signedIn) SessionStore.refreshTokenKey: 'r',
    });
  }
  final legal = FakeBackend((o) async => (
        200,
        {'termsVersion': '2026-12-01', 'privacyPolicyVersion': '2026-12-01'}
      ));
  await tester.pumpWidget(ProviderScope(
    overrides: [
      if (api == null)
        me == null ? meOverride : meProvider.overrideWith((ref) async => me),
      secureCacheProvider.overrideWithValue(cache),
      apiClientProvider.overrideWith((ref) => buildApiDio(
          store: ref.watch(sessionStoreProvider),
          onSessionExpired: api == null
              ? () async {}
              : () => ref.read(sessionProvider.notifier).expire(),
          onOffline: api == null
              ? null
              : (v) => ref.read(offlineProvider.notifier).state = v,
          adapter: api ?? legal,
          debug: false)),
    ],
    child: const SheasyApp(),
  ));
  if (firstFrameOnly) {
    return ProviderScope.containerOf(tester.element(find.byType(SheasyApp)));
  }
  await tester.pump(const Duration(seconds: 3)); // splash
  await tester.pump(const Duration(seconds: 1));
  return ProviderScope.containerOf(tester.element(find.byType(SheasyApp)));
}

Future<void> _drain(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
}

void main() {
  setUpAll(initBakuTime);

  testWidgets('cold start without tokens → Sign-in without session_expired '
      '(Idrak, UI-20)', (tester) async {
    await _pumpApp(tester, _NoDiskCache(), signedIn: false);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text('Sessiyanın vaxtı bitib. Yenidən daxil olun'), findsNothing);
    await _drain(tester);
  });

  testWidgets('FB-16 AC3: the theme button on Home changes «+» at once',
      (tester) async {
    await _pumpApp(tester, _NoDiskCache(), dark: false);
    Gradient ring() => (tester
            .widget<DecoratedBox>(find
                .descendant(
                    of: find.byType(SheasyFab),
                    matching: find.byType(DecoratedBox))
                .first)
            .decoration as BoxDecoration)
        .gradient!;
    expect(ring().colors, const [Color(0xFFFFFFFF), Color(0xFFAEB7C6)]);
    for (final (icon, colors) in const [
      (LucideIcons.moon, [Color(0xFF030712), Color(0xFF030712)]),
      (LucideIcons.sun, [Color(0xFFFFFFFF), Color(0xFFAEB7C6)]),
    ]) {
      await tester.tap(find.byIcon(icon));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(ring().colors, colors);
    }
    await _drain(tester);
  });

  testWidgets('TECH-119 AC9: a master signed in with the example address stays '
      'signed in', (tester) async {
    await _pumpApp(tester, _NoDiskCache(),
        me: onboardedMe.copyWith(email: exampleEmail));
    expect(find.byType(MainShell), findsOneWidget);
    expect(find.byType(SignInScreen), findsNothing);
    await _drain(tester);
  });

  for (final gap in [50, 150]) {
    testWidgets('TECH-114: a second tap on «+» after $gap ms leaves the form '
        'open', (tester) async {
      await _pumpApp(tester, _NoDiskCache());
      final at = tester.getCenter(find.byType(SheasyFab));
      await tester.tapAt(at);
      await tester.pump(Duration(milliseconds: gap));
      await tester.tapAt(at);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(AppointmentFormSheet), findsOneWidget);
      await _drain(tester);
    });
  }

  testWidgets('session expired → Sign-in opens with session_expired, '
      'tokens and cache are wiped', (tester) async {
    final cache = _NoDiskCache();
    final container = await _pumpApp(tester, cache);
    expect(find.byType(SignInScreen), findsNothing);

    await tester.runAsync(() => container.read(sessionProvider.notifier).expire());
    expect(container.read(sessionProvider), SessionStatus.expired);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text('Sessiyanın vaxtı bitib. Yenidən daxil olun'), findsOneWidget);
    expect(cache.wiped, isTrue);
    expect(await container.read(sessionStoreProvider).refreshToken(), isNull);
    await _drain(tester);
  });

  for (final dark in [true, false]) {
    testWidgets('offline banner shows and hides (dark: $dark)', (tester) async {
      final container = await _pumpApp(tester, _NoDiskCache(), dark: dark);
      const text = 'İnternet bağlantısı yoxdur';
      expect(find.text(text), findsNothing);

      container.read(offlineProvider.notifier).state = true;
      await tester.pump();
      expect(find.text(text), findsOneWidget);

      container.read(offlineProvider.notifier).state = false;
      await tester.pump();
      expect(find.text(text), findsNothing);
      await _drain(tester);
    });
  }

  testWidgets('Settings «Çıxış» clears the session locally; the next cold '
      'start opens Sign-in (Leyla, UI-30)', (tester) async {
    final cache = _NoDiskCache();
    final container = await _pumpApp(tester, cache);
    expect(find.byType(MainShell), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('nav_tab_settings')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(SettingsScreen), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Çıxış'), 200);
    await tester.tap(find.text('Çıxış'));
    await tester.pump(); // the dialog starts to come in
    await tester.pump(const Duration(milliseconds: 500));
    // UI-30: the exit asks for confirmation first.
    await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text('Çıxış')));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.byType(SignInScreen), findsOneWidget);
    expect(cache.wiped, isTrue);
    expect(container.read(sessionProvider), SessionStatus.active);
    expect(find.text('Sessiyanın vaxtı bitib. Yenidən daxil olun'), findsNothing);
    expect(await container.read(sessionStoreProvider).refreshToken(), isNull);
    await _drain(tester);

    // Cold start: a new app with the same device storage.
    await tester.pumpWidget(const SizedBox());
    await _pumpApp(tester, _NoDiskCache(), keepStorage: true);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.byType(MainShell), findsNothing);
    await _drain(tester);
  });

  // Nigar, PR #202: leaving refetched /v1/me without a token while Home was
  // still under Sign-in → 401 → «Sessiyanın vaxtı bitib» after a normal exit.
  for (final (exit, toast) in [
    ('Çıxış', null),
    ('Bütün cihazlardan çıx', 'Bütün cihazlardan çıxış edildi'),
  ]) {
    testWidgets('«$exit»: no /v1/me without a token, no session_expired',
        (tester) async {
      final me = meJson(onboardedMe);
      (me['profile']! as Map)['onboardingCompletedAt'] = '2026-12-01T00:00:00Z';
      final api = FakeBackend((o) async {
        if (o.path.startsWith('/v1/public/')) {
          return (200, {'termsVersion': '2026-12-01', 'privacyPolicyVersion': '2026-12-01'});
        }
        if (o.headers['Authorization'] == null) return (401, err('UNAUTHORIZED'));
        return o.path == '/v1/me' ? (200, me) : (200, <String, Object>{});
      });
      final container = await _pumpApp(tester, _NoDiskCache(), api: api);
      expect(find.byType(MainShell), findsOneWidget);
      expect(api.count('/v1/me'), greaterThan(0));

      await tester.tap(find.byKey(const ValueKey('nav_tab_settings')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.scrollUntilVisible(find.text(exit), 200);
      await tester.ensureVisible(find.text(exit)); // above the tab bar
      await tester.pump();
      await tester.tap(find.text(exit));
      await tester.pump(); // the dialog starts to come in
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text(exit)));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(
          api.requests.where(
              (r) => r.path == '/v1/me' && r.headers['Authorization'] == null),
          isEmpty);
      expect(container.read(sessionProvider), SessionStatus.active);
      expect(find.text('Sessiyanın vaxtı bitib. Yenidən daxil olun'), findsNothing);
      expect(find.byType(SignInScreen), findsOneWidget);
      if (toast != null) expect(find.text(toast), findsOneWidget);
      await _drain(tester);
    });
  }

  testWidgets('audit №8: cold start without a language saved on the phone → '
      'the account locale from /v1/me', (tester) async {
    final me = meJson(onboardedMe.copyWith(locale: 'ru'));
    (me['profile']! as Map)['onboardingCompletedAt'] = '2026-12-01T00:00:00Z';
    final container = await _pumpApp(tester, _NoDiskCache(),
        api: FakeBackend((o) async =>
            (200, o.path == '/v1/me' ? me : {'items': <Object>[]})));
    expect(find.byType(MainShell), findsOneWidget);
    expect(container.read(localeProvider).languageCode, 'ru');
    await _drain(tester);
  });

  testWidgets('restart mid-onboarding → resumes at Sector (UI-22 rule 4)',
      (tester) async {
    await _pumpApp(tester, _NoDiskCache(), me: testMe); // onboardingCompletedAt null
    expect(find.byType(SectorStep), findsOneWidget);
    expect(find.byType(MainShell), findsNothing);
    await _drain(tester);
  });

  testWidgets('mock code 111111: empty profile in onboarding; restart '
      'mid-onboarding → Sector again', (tester) async {
    SharedPreferences.setMockInitialValues({'sheasy_dark': true});
    FlutterSecureStorage.setMockInitialValues({});
    final mock = MockAdapter(); // one backend for both app starts

    Future<void> startApp() async {
      await tester.pumpWidget(ProviderScope(
        overrides: [
          secureCacheProvider.overrideWithValue(_NoDiskCache()),
          apiClientProvider.overrideWith((ref) => buildApiDio(
              store: ref.watch(sessionStoreProvider),
              onSessionExpired: () async {},
              adapter: mock,
              debug: false)),
        ],
        child: const SheasyApp(),
      ));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100)); // splash + /me
      }
    }

    Future<void> wait() async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await startApp();
    await tester.tap(find.text('E\u2011poçt ilə davam et'));
    await wait();
    await tester.enterText(find.byType(TextField), 'new@salon.az');
    await tester.pump();
    await tester.tap(find.text('Kodu göndər'));
    await wait();
    await tester.enterText(find.byType(Pinput), '111111');
    await wait();
    await wait();

    expect(find.byType(SectorStep), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Ən azı birini seçin'))
            .onPressed,
        isNull,
        reason: 'no sector pre-selected');
    await tester.tap(find.text('Keç'));
    await wait();
    final fields = find.descendant(
        of: find.byType(NameStep), matching: find.byType(TextField));
    expect(tester.widget<TextField>(fields.at(0)).controller!.text, isEmpty);
    expect(tester.widget<TextField>(fields.at(1)).controller!.text, isEmpty);

    // Restart before Welcome: same device storage, same backend.
    await tester.pumpWidget(const SizedBox());
    await startApp();
    expect(find.byType(SectorStep), findsOneWidget);
    expect(find.byType(MainShell), findsNothing);
    await _drain(tester);
  });

  group('TECH-60: the server does not answer at the start', () {
    /// `/v1/me` answers through [me]; everything else fails without a network
    /// until [online] turns true.
    var online = false;
    setUp(() => online = false);
    FakeBackend server(Future<(int, Object)> Function(RequestOptions o) me) =>
        FakeBackend((o) async {
          if (o.path == '/v1/me') return me(o);
          if (!online) {
            throw DioException.connectionError(requestOptions: o, reason: 'offline');
          }
          return (200, {'items': <Object>[]});
        });
    Map<String, Object> account({bool onboarded = true}) {
      final me = meJson(onboardedMe);
      (me['profile']! as Map)['onboardingCompletedAt'] =
          onboarded ? '2026-12-01T00:00:00Z' : null;
      return me;
    }

    Finder header(String text) =>
        find.descendant(of: find.byType(HomeHeader), matching: find.textContaining(text));

    testWidgets('/v1/me hangs: the splash from the first frame until Home, '
        'Home in 5 s, then the late profile', (tester) async {
      final wire = Completer<void>();
      await _pumpApp(tester, _NoDiskCache(), firstFrameOnly: true,
          api: server((_) async {
            await wire.future;
            return (200, account());
          }));
      for (var ms = 0; ms < 3900; ms += 100) {
        expect(find.byType(SplashScreen), findsOneWidget, reason: '$ms ms');
        await tester.pump(const Duration(milliseconds: 100));
      }
      for (var i = 0; i < 11; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(MainShell), findsOneWidget);
      expect(find.byType(SplashScreen), findsNothing);
      expect(header('Əli'), findsNothing);

      wire.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(header('Əli'), findsOneWidget);
      await _drain(tester);
      await tester.pump(const Duration(milliseconds: 500)); // the last answer
    });

    testWidgets('the first /v1/me fails, the next one succeeds: the header '
        'updates by itself, then no more requests', (tester) async {
      var up = false;
      final api = server((o) async {
        if (!up) {
          throw DioException.connectionError(requestOptions: o, reason: 'offline');
        }
        return (200, account());
      });
      final container = await _pumpApp(tester, _NoDiskCache(), api: api);
      expect(find.byType(MainShell), findsOneWidget);
      expect(header('Əli'), findsNothing);
      expect(container.read(offlineProvider), isTrue);

      up = online = true;
      await _drain(tester);
      expect(header('Əli'), findsOneWidget);
      expect(container.read(offlineProvider), isFalse);

      final asked = api.count('/v1/me');
      await _drain(tester);
      await _drain(tester);
      expect(api.count('/v1/me'), asked);
    });

    testWidgets('TECH-111 AC6: one check of the profile at a time; after a '
        'failure the next one on schedule, then one load', (tester) async {
      online = true; // no back-online reload in between
      var hang = false, up = false;
      var wire = Completer<void>();
      final api = server((o) async {
        if (hang) await wire.future;
        return up ? (200, account()) : (500, err('INTERNAL'));
      });
      await _pumpApp(tester, _NoDiskCache(), api: api);
      final asked = api.count('/v1/me');
      hang = true;
      while (api.count('/v1/me') == asked) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      for (final _ in [10, 20, 30]) {
        await _drain(tester);
        expect(api.count('/v1/me'), asked + 1);
      }
      wire.complete();
      wire = Completer();
      await tester.pump(const Duration(seconds: 5));
      expect(api.count('/v1/me'), asked + 1);
      await tester.pump(const Duration(seconds: 5));
      expect(api.count('/v1/me'), asked + 2);

      up = true;
      hang = false;
      wire.complete();
      await _drain(tester);
      expect(header('Əli'), findsOneWidget);
      expect(api.count('/v1/me'), asked + 3); // the check, then the load
      await _drain(tester);
    });

    testWidgets('TECH-111: the check gets through within the pause → the '
        'profile loads at the end of the pause', (tester) async {
      var up = false;
      final api = server((o) async {
        if (!up) {
          throw DioException.connectionError(requestOptions: o, reason: 'offline');
        }
        return (200, account());
      });
      final container = await _pumpApp(tester, _NoDiskCache(), api: api);
      var asked = api.count('/v1/me');
      while (api.count('/v1/me') == asked) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      await tester.pump(const Duration(seconds: 6));
      // Back for one request only: the first reload, the profile fails again.
      online = true;
      unawaited(container.read(apiClientProvider).get<Object>('/v1/services'));
      await tester.pump(const Duration(milliseconds: 500));
      online = false;
      container.read(apiClientProvider).get<Object>('/v1/services').ignore();
      await tester.pump(const Duration(milliseconds: 500));
      expect(container.read(offlineProvider), isTrue);
      up = online = true;
      asked = api.count('/v1/me');
      await tester.pump(const Duration(seconds: 4)); // the check, on schedule
      await tester.pump(const Duration(seconds: 1));
      expect(container.read(offlineProvider), isFalse);
      expect(api.count('/v1/me'), asked + 1);
      expect(header('Əli'), findsNothing);
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(header('Əli'), findsOneWidget);
      expect(api.count('/v1/me'), asked + 2);
      await _drain(tester);
    });

    testWidgets('in the background it does not ask', (tester) async {
      final api = server((_) async => (500, err('INTERNAL')));
      await _pumpApp(tester, _NoDiskCache(), api: api);
      const leaving = [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ];
      leaving.forEach(tester.binding.handleAppLifecycleStateChanged);
      final asked = api.count('/v1/me');
      await _drain(tester);
      await _drain(tester);
      expect(api.count('/v1/me'), asked);
      [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]
          .forEach(tester.binding.handleAppLifecycleStateChanged);
      await _drain(tester);
      await _drain(tester);
      expect(api.count('/v1/me'), greaterThan(asked + 1), reason: 'asks again');
      await tester.pump(const Duration(milliseconds: 500)); // the last answer
    });

    testWidgets('another request gets through → the profile loads at once',
        (tester) async {
      final api = server((o) async {
        if (!online) {
          throw DioException.connectionError(requestOptions: o, reason: 'offline');
        }
        return (200, account());
      });
      final container = await _pumpApp(tester, _NoDiskCache(), api: api);
      expect(container.read(offlineProvider), isTrue);

      online = true;
      unawaited(container.read(apiClientProvider).get<Object>('/v1/services'));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(header('Əli'), findsOneWidget);
      await _drain(tester);
    });

    testWidgets('onboarding not finished: Home first, onboarding once /v1/me '
        'answers (UI-22 rule 4)', (tester) async {
      final wire = Completer<void>();
      final container = await _pumpApp(tester, _NoDiskCache(),
          api: server((_) async {
            await wire.future;
            return (200, {...account(onboarded: false), 'locale': 'ru'});
          }));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(MainShell), findsOneWidget);

      wire.complete();
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(SectorStep), findsOneWidget);
      expect(find.byType(MainShell), findsNothing);
      expect(container.read(localeProvider).languageCode, 'ru');
      await _drain(tester);
    });

    for (final now in awkwardDays) {
      for (final tab in ['home', 'calendar', 'clients', 'services']) {
        testWidgets('back online → «$tab» reloads by itself, with the profile '
            'loaded long ago, $now', (tester) => withClock(Clock.fixed(now), () async {
          online = true;
          final api = server((o) async {
            if (!online) {
              throw DioException.connectionError(requestOptions: o, reason: 'offline');
            }
            return (200, account());
          });
          final container = await _pumpApp(tester, _NoDiskCache(), api: api);
          online = false;
          // The connection drops, then the tab reloads and fails.
          container.invalidate(appointmentsProvider);
          container.invalidate(clientsListProvider);
          if (tab == 'services') {
            unawaited(Navigator.of(tester.element(find.byType(MainShell))).push(
                MaterialPageRoute<void>(builder: (_) => const ServicesScreen())));
          } else {
            container.read(mainTabIndexProvider.notifier).state =
                ['home', 'calendar', 'clients'].indexOf(tab);
          }
          for (var i = 0; i < 8; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          final path = switch (tab) {
            'clients' => '/v1/clients',
            'services' => '/v1/services',
            _ => '/v1/appointments',
          };
          // Home and Calendar ask for ranges of their own. On a Monday both
          // start today, so `from` alone does not tell them apart.
          // «Bağlanmamış qeydlər» (with a status) reloads in its own way.
          Iterable<Object?> asked() => api.requests
              .where((r) =>
                  r.path == path && r.queryParameters['status'] == null)
              .map((r) => '${r.queryParameters}');
          final range = tab == 'home' ? asked().first : asked().last;
          final failed = asked().where((r) => r == range).length;
          expect(container.read(offlineProvider), isTrue);

          online = true;
          await _drain(tester);
          await tester.pump(const Duration(milliseconds: 500));
          expect(container.read(offlineProvider), isFalse);
          expect(asked().where((r) => r == range).length, failed + 1);
          final total = api.requests.length;
          await _drain(tester);
          await _drain(tester);
          expect(api.requests, hasLength(total), reason: 'no polling once online');
        }));
      }
    }

    testWidgets('/v1/me hangs after the code: Home within 5 s, then onboarding '
        'by the next answer', (tester) async {
      online = true;
      var up = false;
      final api = server((o) async {
        if (up) return (200, account(onboarded: false));
        await Future<void>.delayed(const Duration(seconds: 6));
        throw DioException.receiveTimeout(
            timeout: const Duration(seconds: 6), requestOptions: o);
      });
      final container =
          await _pumpApp(tester, _NoDiskCache(), api: api, signedIn: false);
      expect(find.byType(SignInScreen), findsOneWidget);
      bool? onboarding;
      unawaited(container.read(completeSignInProvider)('b@sheasy.az',
          AuthSessionResponse.fromJson({...tokens('b', 'rb'), 'isNewUser': false}))
          .then((v) => onboarding = v));
      for (var i = 0; i < 45; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(onboarding, isFalse);
      unawaited(Navigator.of(tester.element(find.byType(SignInScreen)))
          .pushAndRemoveUntil(
              MaterialPageRoute<void>(builder: (_) => const MainShell()),
              (_) => false));
      await tester.pump(const Duration(seconds: 3)); // that /v1/me fails
      expect(find.byType(SectorStep), findsNothing);

      up = true;
      await _drain(tester);
      await _drain(tester); // the 10 s retry counts from Home, not from here
      expect(find.byType(SectorStep), findsOneWidget);
      expect(find.byType(MainShell), findsNothing);
      await _drain(tester);
    });

    testWidgets('the session expired and the cache wipe fails: the request '
        'ends, Sign-in opens', (tester) async {
      var dead = false;
      online = true;
      final container = await _pumpApp(tester, _BrokenCache(),
          api: FakeBackend((o) async => dead
              ? (401, err('INVALID_REFRESH_TOKEN'))
              : o.path == '/v1/me'
                  ? (200, account())
                  : (200, {'items': <Object>[]})));
      expect(find.byType(MainShell), findsOneWidget);

      dead = true;
      Object? failure;
      unawaited(container
          .read(apiClientProvider)
          .get<Object>('/v1/services')
          .then((_) {}, onError: (Object e) => failure = e));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(failure, isA<DioException>());
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.text('Sessiyanın vaxtı bitib. Yenidən daxil olun'), findsOneWidget);
      await _drain(tester);
    });

    testWidgets('TECH-64 M-10: one request always times out waiting for the '
        'answer: 60 s without a banner, its screen shows its own error',
        (tester) async {
      final api = FakeBackend((o) async => switch (o.path) {
            '/v1/me' => (200, account()),
            '/v1/services' => throw DioException.receiveTimeout(
                timeout: const Duration(seconds: 20), requestOptions: o),
            _ => (200, {'items': <Object>[]}),
          });
      final container = await _pumpApp(tester, _NoDiskCache(), api: api);
      final flags = <bool>[];
      container.listen(offlineProvider, (_, v) => flags.add(v));
      unawaited(Navigator.of(tester.element(find.byType(MainShell))).push(
          MaterialPageRoute<void>(builder: (_) => const ServicesScreen())));
      for (var i = 0; i < 6; i++) {
        await _drain(tester); // 10 s
        expect(find.text('Yenidən cəhd et'), findsOneWidget);
        await tester.tap(find.text('Yenidən cəhd et'));
        container.invalidate(appointmentsProvider); // answered as usual
      }
      await _drain(tester);
      expect(flags, isEmpty);
      expect(api.count('/v1/services'), 7);
    });

    group('TECH-64 M-13: onboarding by a late /v1/me waits for', () {
      Future<Completer<void>> homeWithoutMe(WidgetTester tester) async {
        online = true;
        final wire = Completer<void>();
        await _pumpApp(tester, _NoDiskCache(),
            api: server((_) async {
              await wire.future;
              return (200, account(onboarded: false));
            }));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(MainShell), findsOneWidget);
        return wire;
      }

      Future<void> wait(WidgetTester tester) async {
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      testWidgets('the appointment form with typed data', (tester) async {
        final wire = await homeWithoutMe(tester);
        openAddAppointmentSheet(tester.element(find.byType(MainShell)));
        await wait(tester);
        final field = find
            .descendant(
                of: find.byType(AppointmentFormSheet), matching: find.byType(TextField))
            .first;
        await tester.enterText(field, 'Aysel');
        await wait(tester);

        wire.complete();
        await wait(tester);
        await _drain(tester);
        expect(find.byType(AppointmentFormSheet), findsOneWidget);
        expect(find.text('Aysel'), findsWidgets);
        expect(find.byType(SectorStep), findsNothing);

        Navigator.of(tester.element(find.byType(AppointmentFormSheet))).pop();
        await wait(tester);
        expect(find.byType(SectorStep), findsOneWidget);
        expect(find.byType(MainShell), findsNothing);
        await _drain(tester);
      });

      testWidgets('a screen opened from Settings', (tester) async {
        final wire = await homeWithoutMe(tester);
        await tester.tap(find.byKey(const ValueKey('nav_tab_settings')));
        await wait(tester);
        await tester.tap(find.text('Xidmətlər'));
        await wait(tester);
        expect(find.byType(ServicesScreen), findsOneWidget);

        wire.complete();
        await wait(tester);
        expect(find.byType(ServicesScreen), findsOneWidget);
        expect(find.byType(SectorStep), findsNothing);

        // Two screens deep: closing the upper one is not enough.
        unawaited(Navigator.of(tester.element(find.byType(ServicesScreen)))
            .push(MaterialPageRoute<void>(builder: (_) => const Text('upper'))));
        await wait(tester);
        Navigator.of(tester.element(find.text('upper'))).pop();
        await wait(tester);
        expect(find.byType(ServicesScreen), findsOneWidget);
        expect(find.byType(SectorStep), findsNothing);

        Navigator.of(tester.element(find.byType(ServicesScreen))).pop();
        await wait(tester);
        expect(find.byType(SectorStep), findsOneWidget);
        expect(find.byType(MainShell), findsNothing);
        await _drain(tester);
      });
    });

    testWidgets('TECH-64 M-13: a late /v1/me of an onboarded master closes '
        'nothing and applies the account language', (tester) async {
      online = true;
      final wire = Completer<void>();
      final container = await _pumpApp(tester, _NoDiskCache(),
          api: server((_) async {
            await wire.future;
            return (200, {...account(), 'locale': 'ru'});
          }));
      await tester.pump(const Duration(milliseconds: 500));
      final nav = Navigator.of(tester.element(find.byType(MainShell)));
      unawaited(nav.push(
          MaterialPageRoute<void>(builder: (_) => const ServicesScreen())));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      wire.complete();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(ServicesScreen), findsOneWidget);
      expect(container.read(localeProvider).languageCode, 'ru');
      nav.pop();
      await _drain(tester);
      expect(find.byType(MainShell), findsOneWidget);
      expect(find.byType(SectorStep), findsNothing);
    });

    testWidgets('TECH-178: a language taken from the account: the next start '
        'and Sign-in open in it', (tester) async {
      final container = await _pumpApp(tester, _NoDiskCache(),
          signedIn: false,
          firstFrameOnly: true,
          prefs: {'sheasy_account_locale': 'ru'});
      await tester.idle(); // before the next frame
      expect(container.read(localeProvider).languageCode, 'ru');
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(seconds: 1));
      final screen = tester.element(find.byType(SignInScreen));
      expect(Localizations.localeOf(screen).languageCode, 'ru');
      await _drain(tester);
    });

    testWidgets('TECH-178: nothing picked on the phone → back online does not '
        'load the profile again', (tester) async {
      online = true;
      final api = server((_) async => (200, {...account(), 'locale': 'ru'}));
      final container = await _pumpApp(tester, _NoDiskCache(), api: api);
      expect(container.read(localeProvider).languageCode, 'ru');
      final asked = api.count('/v1/me');
      container.read(offlineProvider.notifier).state = true;
      await tester.pump();
      final back = container.read(backOnlineProvider);
      container.read(offlineProvider.notifier).state = false;
      await _drain(tester);
      expect(container.read(backOnlineProvider), back + 1);
      expect(api.count('/v1/me'), asked);
      expect(api.requests.where((r) => r.method == 'PATCH'), isEmpty);
    });

    testWidgets('TECH-178: a language picked offline goes out once when the '
        'connection is back; a refusal shows nothing and is not repeated',
        (tester) async {
      online = true;
      final api = server((o) async {
        if (!online) {
          throw DioException.connectionError(requestOptions: o, reason: 'offline');
        }
        return o.method == 'PATCH' ? (500, err('INTERNAL')) : (200, account());
      });
      final container = await _pumpApp(tester, _NoDiskCache(), api: api);
      List<Object?> sent() =>
          [for (final r in api.requests) if (r.method == 'PATCH') r.data];
      online = false;
      await tester.tap(find.byKey(const ValueKey('nav_tab_settings')));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Dil'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Русский'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(container.read(offlineProvider), isTrue);
      expect(sent(), [{'locale': 'ru'}]);

      online = true;
      await _drain(tester);
      await _drain(tester);
      await _drain(tester);
      expect(container.read(offlineProvider), isFalse);
      expect(sent(), [{'locale': 'ru'}, {'locale': 'ru'}]);
      expect(find.byType(SnackBar), findsNothing);
      expect(container.read(localeProvider).languageCode, 'ru');
    });

    testWidgets('sign-in with isNewUser: onboarding at once, /v1/me is not '
        'awaited', (tester) async {
      final container = await _pumpApp(tester, _NoDiskCache(),
          signedIn: false, api: server((_) => Completer<(int, Object)>().future));
      bool? onboarding;
      unawaited(container
          .read(completeSignInProvider)('b@sheasy.az',
              AuthSessionResponse.fromJson({...tokens('b', 'rb'), 'isNewUser': true}))
          .then((v) => onboarding = v));
      await tester.pump(const Duration(milliseconds: 100));
      expect(onboarding, isTrue);
      await _drain(tester);
    });
  });
}
