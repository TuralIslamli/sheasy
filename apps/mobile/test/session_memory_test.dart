// TECH-154: the data of an account is in the memory of the app only while the
// session lasts. All names, numbers and addresses are made up.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pinput/pinput.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sheasy/app.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/providers/locale_provider.dart';
import 'package:sheasy/core/providers/plan_provider.dart';
import 'package:sheasy/core/providers/theme_provider.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/storage/session_store.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/auth/domain/sign_in_providers.dart';
import 'package:sheasy/features/auth/presentation/email_entry_screen.dart';
import 'package:sheasy/features/auth/presentation/sign_in_screen.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/features/clients/presentation/clients_screen.dart';
import 'package:sheasy/features/online_booking/domain/online_booking_providers.dart';
import 'package:sheasy/features/online_booking/presentation/online_booking_screen.dart';
import 'package:sheasy/features/onboarding/domain/onboarding_providers.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/domain/working_hours_providers.dart';
import 'package:sheasy/features/schedule/presentation/schedule_screen.dart';
import 'package:sheasy/features/services/domain/services_providers.dart';
import 'package:sheasy/features/settings/domain/account_providers.dart';
import 'package:sheasy/features/settings/presentation/delete_account_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import 'core/api/fake_backend.dart';
import 'features/auth/auth_harness.dart' show challenge, legalV1;
import 'features/calendar/appointments_harness.dart' show appt, closedWeek;
import 'features/clients/clients_test.dart' show client;
import 'features/online_booking/online_booking_harness.dart' show meJson;
import 'test_me.dart';

final _l = lookupAppLocalizations(const Locale('az'));

class _NoCache extends SecureCache {
  @override
  Future<Box<T>> open<T>(String name) async => throw HiveError('no cache');
  @override
  Future<void> wipe() async {}
}

/// What may stay in memory without a session: no data of the account.
final _mayStay = <ProviderOrFamily>{
  sessionStoreProvider, secureCacheProvider, sessionProvider,
  sessionOverProvider, offlineProvider, backOnlineProvider, apiClientProvider,
  accountEpochProvider, localeProvider, isDarkModeProvider, themeModeProvider,
  isProProvider, mainTabIndexProvider, appointmentsTickProvider,
  calendarFilterProvider, calendarFocusDayProvider, statusSentProvider,
  legalProvider, authRepositoryProvider, completeSignInProvider,
  emailChangeUncertainProvider, pendingChallengeProvider, // checked for null
  onlineBookingRepositoryProvider, workingHoursRepositoryProvider,
  daysOffRepositoryProvider, clientsRepositoryProvider,
  appointmentsRepositoryProvider, servicesRepositoryProvider,
  accountRepositoryProvider, onboardingRepositoryProvider,
};

/// Two accounts, told apart by the token.
class _Server {
  String nameA = 'Aygün A';
  bool dead = false;
  bool offline = false;

  /// The save of the profile answers with [answer] after [hold].
  Completer<void>? hold;
  (int, Object)? answer;

  /// GET of these paths wait for [slow].
  Set<String> slowPaths = const {};
  final slow = Completer<void>();

  late final fake = FakeBackend((o) async {
    final path = o.uri.path;
    if (path == '/v1/public/legal') return (200, legalV1);
    if (offline) {
      throw DioException.connectionError(requestOptions: o, reason: 'x');
    }
    if (path == '/v1/auth/email/start') return (202, challenge);
    if (path == '/v1/auth/email/verify') {
      return (200, {...tokens('acc-b', 'ref-b'), 'isNewUser': false});
    }
    if (path == '/v1/auth/refresh') return (401, err('INVALID_REFRESH_TOKEN'));
    final token = o.headers['Authorization'];
    if (token == null || dead && token == 'Bearer acc-a') {
      return (401, err('UNAUTHORIZED'));
    }
    final b = token == 'Bearer acc-b';
    final name = b ? 'Bəhruz B' : nameA;
    final me = meJson(onboardedMe.copyWith(
        id: b ? 'u-b' : 'u-a',
        email: b ? 'b@example.az' : 'a@example.az',
        profile: onboardedMe.profile.copyWith(displayName: name)));
    (me['profile']! as Map)['onboardingCompletedAt'] = '2026-12-01T00:00:00Z';
    if (slowPaths.contains(path)) await slow.future;
    switch ('${o.method} $path') {
      case 'GET /v1/me':
        return (200, me);
      case 'PATCH /v1/me/profile':
        final wait = hold;
        await wait?.future;
        final own = answer;
        if (own?.$1 == 0) {
          throw DioException.connectionError(requestOptions: o, reason: 'x');
        }
        if (own != null) return own;
        nameA = '${(o.data as Map)['displayName']}';
        (me['profile']! as Map)['displayName'] = nameA;
        return (200, me);
      case 'GET /v1/me/working-hours':
        return (200, {'days': closedWeek});
      case 'GET /v1/me/days-off':
      case 'GET /v1/me/special-days':
      case 'GET /v1/services':
        return (200, {'items': <Object>[]});
      case 'GET /v1/me/schedule-conflicts':
        return (200, {'count': 0, 'items': <Object>[]});
      case 'GET /v1/appointments':
        return (
          200,
          {
            'items': [
              appt(
                  id: 'x',
                  startsAt: bakuToUtcIso(bakuToday(), 600),
                  endsAt: bakuToUtcIso(bakuToday(), 660),
                  clientName: b ? 'Client of B' : 'Client of A')
            ]
          }
        );
      case 'GET /v1/clients':
        final q = o.uri.queryParameters['query'] ?? '';
        final all = [client('c', b ? 'Client of B' : 'Client of A')]
            .where((c) => '${c['name']}'.contains(q))
            .toList();
        return (
          200,
          {'items': all, 'page': 0, 'size': 20, 'totalItems': all.length}
        );
      case 'POST /v1/me/deletion-code':
        return (202, challenge);
      case 'POST /v1/auth/logout':
      case 'POST /v1/auth/logout-all':
      case 'DELETE /v1/me':
        return (204, <String, Object>{});
    }
    return (404, err('NOT_FOUND'));
  });

  /// Without the texts of the law: the sign-in reads them, they are nobody's.
  List<String> get asked => [
        for (final r in fake.requests)
          if (r.uri.path != '/v1/public/legal') '${r.method} ${r.uri.path}'
      ];
}

void main() {
  setUpAll(initBakuTime);

  Future<void> settle(WidgetTester t, [int n = 12]) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<ProviderContainer> start(WidgetTester t, _Server s) async {
    t.view
      ..physicalSize = const Size(390, 1800)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({'sheasy_dark': true});
    FlutterSecureStorage.setMockInitialValues({
      SessionStore.accessTokenKey: 'acc-a',
      SessionStore.refreshTokenKey: 'ref-a',
      SessionStore.lastEmailKey: 'a@example.az',
    });
    await t.pumpWidget(ProviderScope(
      overrides: [
        secureCacheProvider.overrideWithValue(_NoCache()),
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
    await settle(t);
    expect(find.byType(MainShell), findsOneWidget);
    return ProviderScope.containerOf(t.element(find.byType(SheasyApp)));
  }

  Future<void> drain(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(hours: 2));
  }

  NavigatorState nav(WidgetTester t) =>
      t.state<NavigatorState>(find.byType(Navigator).first);

  Future<void> push(WidgetTester t, Widget screen) async {
    unawaited(nav(t).push(MaterialPageRoute<void>(builder: (_) => screen)));
    await settle(t);
  }

  Future<void> tab(WidgetTester t, String name) async {
    await t.tap(find.byKey(ValueKey('nav_tab_$name')));
    await settle(t, 6);
  }

  /// Every tab, a search, «Profil», «İş qrafiki» and «Onlayn qeyd».
  Future<void> useAll(WidgetTester t) async {
    for (final name in ['calendar', 'clients']) {
      await tab(t, name);
    }
    await t.enterText(find.byType(TextField), 'Client');
    await settle(t, 6);
    await tab(t, 'settings');
    for (final screen in const <Widget>[
      ProfileEditScreen(),
      ScheduleScreen(),
      OnlineBookingScreen(),
    ]) {
      await push(t, screen);
      nav(t).pop();
      await settle(t, 6);
    }
  }

  Future<void> logout(WidgetTester t, String button) async {
    await t.ensureVisible(find.text(button));
    await t.tap(find.text(button));
    await settle(t, 6);
    await t.tap(
        find.descendant(of: find.byType(Dialog), matching: find.text(button)));
  }

  /// Ends the session as a master or the server does; Sign-in comes.
  Future<void> leave(WidgetTester t, _Server s, String how) async {
    final c = ProviderScope.containerOf(t.element(find.byType(SheasyApp)));
    switch (how) {
      case 'logout':
        await logout(t, _l.settings_logout);
      case 'logout offline':
        s.offline = true;
        await logout(t, _l.settings_logout);
      case 'logout all':
        await logout(t, _l.logout_all);
      case 'expired':
        s.dead = true;
        // Any request finds it out; this one is of no screen.
        unawaited(c
            .read(apiClientProvider)
            .get<Object>('/v1/services')
            .then((_) {}, onError: (_) {}));
      case 'deleted':
        await push(t, const DeleteAccountScreen());
        await t.tap(find.text(_l.delete_send_code));
        await settle(t);
        await t.enterText(find.byType(Pinput), '123456');
        await settle(t, 4);
        await t.tap(find.text('Hesabı həmişəlik sil'));
    }
    for (var i = 0; i < 100 && !c.read(sessionOverProvider); i++) {
      await t.pump(const Duration(milliseconds: 10));
    }
    expect(c.read(sessionOverProvider), isTrue);
  }

  void expectNothingLeft(ProviderContainer c) {
    final left = [
      for (final e in c.getAllProviderElements())
        if (!_mayStay.contains(e.origin) && !_mayStay.contains(e.origin.from))
          '${e.origin.runtimeType} ${e.origin}'
    ];
    expect(left, isEmpty);
    expect(c.exists(meProvider), isFalse);
    expect(c.exists(profileNotifierProvider), isFalse);
    expect(c.exists(workingHoursProvider), isFalse);
    expect(c.exists(clientsQueryProvider), isFalse);
    expect(c.exists(clientsListProvider), isFalse);
    expect(c.read(pendingChallengeProvider), isNull);
  }

  Future<void> signInAsB(WidgetTester t) async {
    await t.tap(find.text(_l.auth_continue_email));
    await settle(t);
    await t.enterText(find.byType(TextField), 'b@example.az');
    await t.pump();
    await t.tap(find.text(_l.email_send_code));
    await settle(t);
    await t.enterText(find.byType(Pinput), '111111');
    await settle(t, 20);
    expect(find.byType(MainShell), findsOneWidget);
  }

  for (final how in [
    'logout',
    'logout offline',
    'logout all',
    'expired',
    'deleted'
  ]) {
    testWidgets('154-AC5, AC6, AC7: $how: nothing of the account is left, no '
        'request; the email of the sign-in', (t) async {
      final s = _Server();
      final c = await start(t, s);
      await useAll(t);
      // The test must see what it looks for.
      expect(c.read(clientsQueryProvider), 'Client');
      expect(c.exists(meProvider), isTrue);
      expect(c.exists(profileNotifierProvider), isTrue);
      expect(c.exists(workingHoursProvider), isTrue);

      await leave(t, s, how);
      final asked = s.asked.length;
      await settle(t, 20);
      expect(find.byType(SignInScreen), findsOneWidget);
      expectNothingLeft(c);
      await t.pump(const Duration(minutes: 3));
      expect(s.asked.skip(asked), isEmpty);
      expect(t.takeException(), isNull);

      await t.tap(find.text(_l.auth_continue_email));
      await settle(t);
      expect(
          t
              .widget<TextField>(find.descendant(
                  of: find.byType(EmailEntryScreen),
                  matching: find.byType(TextField)))
              .controller!
              .text,
          how == 'deleted' ? '' : 'a@example.az');
      await drain(t);
    });
  }

  for (final path in ['/v1/me', '/v1/clients', '/v1/me/working-hours']) {
    testWidgets('signed out while $path is loading: the late answer is dropped',
        (t) async {
      final s = _Server();
      final c = await start(t, s);
      await useAll(t);
      s.slowPaths = {path};
      c
        ..invalidate(meProvider)
        ..invalidate(clientsListProvider)
        ..invalidate(workingHoursProvider);
      await settle(t, 3);
      await leave(t, s, 'logout');
      await settle(t, 20);
      final asked = s.asked.length;
      s.slow.complete();
      await settle(t);
      expectNothingLeft(c);
      expect(s.asked.skip(asked), isEmpty);
      expect(t.takeException(), isNull);
      await drain(t);
    });
  }

  testWidgets('154-AC8: after the logout no list of clients; the next master '
      'has an empty search and only his clients', (t) async {
    final s = _Server();
    final c = await start(t, s);
    await useAll(t);
    await leave(t, s, 'logout');
    await settle(t, 20);
    expect(c.exists(clientsListProvider), isFalse);
    await signInAsB(t);
    await tab(t, 'clients');
    expect(c.read(clientsQueryProvider), isEmpty);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    Finder inList(String name) =>
        find.descendant(of: find.byType(ClientsScreen), matching: find.text(name));
    expect(inList('Client of B'), findsOneWidget);
    expect(find.text('Client of A', skipOffstage: false), findsNothing);
    await drain(t);
  });

  final answers = <String, (int, Object)?>{
    '200': null,
    '400': (
      400,
      {
        ...err('VALIDATION_ERROR'),
        'details': {
          'fields': [
            {'field': 'displayName', 'code': 'reserved'}
          ]
        },
      }
    ),
    '500': (500, err('INTERNAL')),
    'no network': (0, ''),
  };

  /// «Profil» with a changed name, «Saxla» pressed.
  Future<void> save(WidgetTester t) async {
    await tab(t, 'settings');
    await push(t, const ProfileEditScreen());
    await t.enterText(find.byType(TextField).first, 'Aygün Yeni');
    await t.pump();
    await t.tap(find.text(_l.save));
    await t.pump(const Duration(milliseconds: 100));
  }

  group('the save of the profile', () {
    for (final MapEntry(key: name, value: answer) in answers.entries) {
      for (final next in [true, false]) {
        testWidgets(
            '154-${next ? name == '200' ? 'AC1' : 'AC2' : 'AC3'}: signed out '
            'before the answer $name, another signed in: $next', (t) async {
          final s = _Server();
          final c = await start(t, s);
          final hold = s.hold = Completer<void>();
          s.answer = answer;
          await save(t);
          expect(s.asked.last, 'PATCH /v1/me/profile');
          // The form is locked while it saves: the session ends by itself.
          await c.read(sessionProvider.notifier).expire();
          await settle(t, 80); // the message of the expiry leaves
          expect(find.byType(SignInScreen), findsOneWidget);
          if (next) await signInAsB(t);
          final asked = s.asked.length;
          hold.complete();
          await settle(t);

          expect(find.byType(SnackBar), findsNothing);
          expect(s.asked.skip(asked), isEmpty);
          expect(t.takeException(), isNull);
          if (next) {
            expect(find.byType(MainShell), findsOneWidget);
            expect(c.read(meProvider).requireValue.email, 'b@example.az');
            expect(find.textContaining('Aygün', skipOffstage: false), findsNothing);
            await tab(t, 'settings');
            expect(find.text('Bəhruz B'), findsWidgets);
          } else {
            expect(find.byType(SignInScreen), findsOneWidget);
            expectNothingLeft(c);
          }
          await drain(t);
        });
      }
    }

    testWidgets('154-AC3: the answer comes while «Profil» is still under the '
        'coming Sign-in', (t) async {
      for (final answer in answers.values) {
        final s = _Server();
        final c = await start(t, s);
        final hold = s.hold = Completer<void>();
        s.answer = answer;
        await save(t);
        // As «Onlayn qeyd» under the form: its state is still on the screen.
        final screen = c.listen(profileNotifierProvider, (_, __) {});
        await settle(t, 2);
        await c.read(sessionProvider.notifier).expire();
        await t.pump();
        final before = screen.read();
        final asked = s.asked.length;
        hold.complete();
        await t.pump();
        expect(find.byType(ProfileEditScreen, skipOffstage: false), findsOneWidget);
        expect(screen.read(), same(before));
        screen.close();
        await settle(t, 20);
        expect(find.byType(SignInScreen), findsOneWidget);
        expect(find.byType(SnackBar), findsOneWidget); // «session expired» only
        expect(find.text(_l.session_expired), findsOneWidget);
        expect(s.asked.skip(asked), isEmpty);
        expectNothingLeft(c);
        await drain(t);
      }
    });

    for (final MapEntry(key: name, value: answer) in answers.entries) {
      testWidgets('154-AC4: the same session, $name', (t) async {
        final s = _Server()..answer = answer;
        await start(t, s);
        int mes() => s.asked.where((r) => r == 'GET /v1/me').length;
        final hold = s.hold = Completer<void>();
        await save(t);
        final before = mes();
        hold.complete();
        await settle(t);
        if (name == '200') {
          expect(find.byType(ProfileEditScreen), findsNothing);
          expect(mes(), before + 1);
          expect(find.text('Aygün Yeni'), findsWidgets);
        } else {
          expect(find.byType(ProfileEditScreen), findsOneWidget);
          expect(mes(), before);
          expect(t.widget<TextField>(find.byType(TextField).first).enabled, isTrue);
          if (name == '400') {
            expect(find.text(_l.err_name_reserved), findsOneWidget);
            expect(find.byType(SnackBar), findsNothing);
          } else {
            expect(
                find.widgetWithText(SnackBar,
                    name == '500' ? _l.error_generic : _l.err_network),
                findsOneWidget);
          }
        }
        await drain(t);
      });
    }
  });
}
