// TECH-154: the data of an account is in the memory of the app only while the
// session lasts. All names, numbers and addresses are made up.
import 'dart:async';

import 'package:clock/clock.dart';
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
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/auth/presentation/email_entry_screen.dart';
import 'package:sheasy/features/auth/presentation/sign_in_screen.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/domain/new_bookings.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/features/clients/presentation/client_detail_screen.dart';
import 'package:sheasy/features/clients/presentation/client_edit_sheet.dart';
import 'package:sheasy/features/clients/presentation/clients_screen.dart';
import 'package:sheasy/features/home/presentation/new_bookings_screen.dart';
import 'package:sheasy/features/home/presentation/unclosed_screen.dart';
import 'package:sheasy/features/home/presentation/widgets/new_bookings_block.dart';
import 'package:sheasy/features/home/presentation/widgets/unclosed_block.dart';
import 'package:sheasy/features/online_booking/domain/online_booking_providers.dart';
import 'package:sheasy/features/online_booking/presentation/online_booking_screen.dart';
import 'package:sheasy/features/onboarding/domain/onboarding_providers.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/domain/working_hours_providers.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/features/schedule/presentation/day_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/day_off_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/schedule_conflicts_sheet.dart';
import 'package:sheasy/features/schedule/presentation/schedule_screen.dart';
import 'package:sheasy/features/services/domain/services_providers.dart';
import 'package:sheasy/features/services/presentation/service_edit_sheet.dart';
import 'package:sheasy/features/services/presentation/services_screen.dart';
import 'package:sheasy/features/settings/domain/account_providers.dart';
import 'package:sheasy/features/settings/presentation/account_email_screen.dart';
import 'package:sheasy/features/settings/presentation/delete_account_screen.dart';
import 'package:sheasy/features/settings/presentation/email_change_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import 'core/api/fake_backend.dart';
import 'features/auth/auth_harness.dart' show challenge, legalV1;
import 'features/calendar/appointments_harness.dart' show appt, closedWeek;
import 'features/clients/clients_test.dart' show client;
import 'features/online_booking/online_booking_harness.dart' show meJson;
import 'features/schedule/schedule_harness.dart'
    show conflict, conflictsBody, dayOff, specialDay;
import 'test_me.dart';

final _l = lookupAppLocalizations(const Locale('az'));

class _NoCache extends SecureCache {
  @override
  Future<Box<T>> open<T>(String name) async => throw HiveError('no cache');
  @override
  Future<void> wipe() async {}
}

/// The saved days, in memory: the test looks at what the end of the session
/// leaves of them.
class _DaysCache extends SecureCache {
  final days = <dynamic, Object?>{};
  @override
  Future<Box<T>> open<T>(String name) async => _DaysBox<T>(days);
  @override
  Future<void> wipe() async => days.clear();
}

class _DaysBox<T> implements Box<T> {
  _DaysBox(this._days);
  final Map<dynamic, Object?> _days;
  @override
  Iterable<dynamic> get keys => _days.keys;
  @override
  T? get(dynamic key, {T? defaultValue}) => _days[key] as T? ?? defaultValue;
  @override
  Future<void> putAll(Map<dynamic, T> entries) async => _days.addAll(entries);
  @override
  Future<void> deleteAll(Iterable<dynamic> keys) async =>
      keys.toList().forEach(_days.remove);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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

Map<String, Object?> _appt(String clientName, DateTime day,
        [String status = 'scheduled']) =>
    appt(
        id: 'x',
        startsAt: bakuToUtcIso(day, 600),
        endsAt: bakuToUtcIso(day, 660),
        clientName: clientName,
        status: status);

Map<String, Object?> _service(String name) => {
      'id': 's',
      'name': name,
      'durationMinutes': 60,
      'priceAmount': '20.00',
      'currency': 'AZN',
      'isActive': true,
      'publicVisible': true,
      'createdAt': '2026-12-01T00:00:00Z',
      'updatedAt': '2026-12-01T00:00:00Z',
    };

/// Two accounts, told apart by the token.
class _Server {
  String nameA = 'Aygün A';
  bool dead = false;
  bool offline = false;

  /// The change of the profile or of an appointment answers with [answer] after
  /// [hold].
  Completer<void>? hold;
  (int, Object)? answer;

  /// New online bookings of each master (BOOK-04): how many days from today by
  /// id. The ids may be the same: what the phone keeps of one master would then
  /// hide the bookings of the next.
  Map<String, int> newA = const {}, newB = const {};

  /// How many each master has in «Bağlanmamış qeydlər».
  int unclosed = 1;

  /// The status of the answer to `POST …/seen`, after [holdSeen].
  int seenStatus = 204;
  Completer<void>? holdSeen;

  /// Set → the refresh of the token waits for it and succeeds.
  Completer<void>? holdRefresh;

  /// Every `POST …/seen` that went out: the token and the path.
  List<String> get marks => [
        for (final r in fake.requests)
          if (r.uri.path.endsWith('/seen'))
            '${r.headers['Authorization']} ${r.uri.path}'
      ];

  Future<(int, Object)?> _held(RequestOptions o) async {
    final own = answer;
    await hold?.future;
    if (own?.$1 == 0) {
      throw DioException.connectionError(requestOptions: o, reason: 'x');
    }
    return own;
  }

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
    if (path == '/v1/auth/refresh') {
      if (holdRefresh case final hold?) {
        await hold.future;
        return (200, tokens('acc-a2', 'ref-a2'));
      }
      return (401, err('INVALID_REFRESH_TOKEN'));
    }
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
    if (path.endsWith('/seen')) {
      final status = seenStatus;
      await holdSeen?.future;
      return status == 204
          ? (204, <String, Object>{})
          : (status, err(status == 401 ? 'UNAUTHORIZED' : 'INTERNAL'));
    }
    switch ('${o.method} $path') {
      case 'GET /v1/me':
        return (200, me);
      case 'PATCH /v1/me/profile':
        final own = await _held(o);
        if (own != null) return own;
        nameA = '${(o.data as Map)['displayName']}';
        (me['profile']! as Map)['displayName'] = nameA;
        return (200, me);
      case 'GET /v1/me/working-hours':
        return (200, {'days': closedWeek});
      case 'GET /v1/me/days-off':
        final day = formatYmd(addDays(bakuToday(), 1));
        return (200, {'items': [dayOff('d', day, day, label: 'Day of $name')]});
      case 'GET /v1/me/special-days':
        return (200, {'items': [specialDay(formatYmd(addDays(bakuToday(), 2)))]});
      case 'GET /v1/services':
        return (200, {'items': [_service('Service of $name')]});
      case 'GET /v1/me/schedule-conflicts':
        return (200, conflictsBody([conflict('x', name: 'Client of A')]));
      case 'GET /v1/clients/c':
        return (200, client('c', b ? 'Client of B' : 'Client of A'));
      case 'GET /v1/clients/c/appointments':
        final items = [_appt('Client of A', bakuToday())];
        return (200, {'items': items, 'page': 0, 'size': 100, 'totalItems': 1});
      case 'GET /v1/appointments':
        // «Bağlanmamış qeydlər» has one of yesterday.
        final q = o.uri.queryParameters;
        final unclosed = q['status'] != null;
        return (
          200,
          {
            'items': [
              if (q['unseen'] != 'true')
                for (var i = 0; i < (unclosed ? this.unclosed : 1); i++)
                  {
                    ..._appt(b ? 'Client of B' : 'Client of A',
                        addDays(bakuToday(), unclosed ? -1 - i : 0)),
                    if (i > 0) 'id': 'x$i',
                  },
              for (final MapEntry(key: id, value: days)
                  in (b ? newB : newA).entries)
                if (addDays(bakuToday(), days) case final day
                    when formatYmd(day).compareTo(q['from']!) >= 0 &&
                        formatYmd(day).compareTo(q['to']!) <= 0)
                  {
                    ..._appt('New of ${b ? 'B' : 'A'}', day),
                    'id': id,
                    'source': 'online',
                    'unseen': true,
                  }
            ]
          }
        );
      case 'POST /v1/appointments/x/status':
        return await _held(o) ??
            (200, _appt('Client of A', addDays(bakuToday(), -1), 'completed'));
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

  Future<ProviderContainer> start(WidgetTester t, _Server s,
      [SecureCache? cache]) async {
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
        secureCacheProvider.overrideWithValue(cache ?? _NoCache()),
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

  /// Opens the sheet of [tap], checks it and closes it.
  Future<void> sheet(WidgetTester t, Finder tap, Type type,
      [Future<void> Function()? inside]) async {
    await t.ensureVisible(tap);
    await t.tap(tap);
    await settle(t);
    expect(find.byType(type), findsOneWidget);
    await inside?.call();
    Navigator.of(t.element(find.byType(type))).pop();
    await settle(t, 6);
    expect(find.byType(type), findsNothing);
  }

  /// Every tab, a search, and every screen and sheet with data of the account.
  /// Returns the providers that were alive on the way.
  Future<Set<ProviderOrFamily>> useAll(WidgetTester t) async {
    final c = ProviderScope.containerOf(t.element(find.byType(SheasyApp)));
    final seen = <ProviderOrFamily>{};
    void look() => seen.addAll([
          for (final e in c.getAllProviderElements()) e.origin.from ?? e.origin
        ]);
    Finder text(String s) => find.textContaining(s).last;

    await tab(t, 'calendar');
    await sheet(t, find.byType(AppointmentCard), AppointmentDetailSheet);
    look();
    unawaited(showAppointmentForm(t.element(find.byType(MainShell))));
    await settle(t);
    expect(find.text('Service of Aygün A'), findsOneWidget);
    look();
    Navigator.of(t.element(find.byType(AppointmentFormSheet))).pop();
    await settle(t, 6);
    await tab(t, 'clients');
    await t.enterText(find.byType(TextField), 'Client');
    await settle(t, 6);
    await tab(t, 'settings');
    for (final (screen, open) in <(Widget, Future<void> Function()?)>[
      (const ProfileEditScreen(), null),
      (
        const ScheduleScreen(),
        () async {
          await sheet(t, text('Day of Aygün A'), DayOffEditorSheet);
          await sheet(t, text('10:00'), DayEditorSheet);
          await sheet(t, text(_l.conflicts_banner(1)), ScheduleConflictsSheet);
        }
      ),
      (const OnlineBookingScreen(), null),
      (
        const ClientDetailScreen(clientId: 'c'),
        () => sheet(t, find.byTooltip(_l.edit), ClientEditSheet)
      ),
      (
        const ServicesScreen(),
        () => sheet(t, text('Service of Aygün A'), ServiceEditSheet)
      ),
      (const AccountEmailScreen(), null),
      (const EmailChangeScreen(), null),
    ]) {
      await push(t, screen);
      await open?.call();
      look();
      nav(t).pop();
      await settle(t, 6);
    }
    return seen;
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
      final seen = await useAll(t);
      // The test must see what it looks for.
      expect(
          seen,
          containsAll(<ProviderOrFamily>[
            meProvider, currentMeProvider, profileNotifierProvider,
            appointmentsProvider, clientsListProvider,
            clientsQueryProvider, clientProvider, clientHistoryProvider,
            servicesProvider, workingHoursProvider, daysOffProvider,
            specialDaysProvider, dateScheduleProvider, scheduleConflictsProvider,
          ]));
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

  // «Tamamlandı» is pressed on Home, its answer comes after the end of the
  // session.
  for (final how in ['logout', 'expired']) {
    for (final MapEntry(key: name, value: answer) in answers.entries) {
      if (name == '400') continue;
      for (final gone in [true, false]) {
        testWidgets('154-AC10, AC11: $how before the answer $name to the change '
            'of an appointment, the screens have left: $gone', (t) async {
          final s = _Server()
            ..answer = answer
            ..hold = Completer<void>();
          final c = await start(t, s);
          await t.tap(find.descendant(
              of: find.byType(UnclosedCard), matching: find.byType(FilledButton)));
          await t.pump(const Duration(milliseconds: 100));
          expect(s.asked.last, 'POST /v1/appointments/x/status');
          await tab(t, 'settings');
          await leave(t, s, how);
          final asked = s.asked.length;
          final sessions = c.read(sessionStoreProvider).session;
          if (gone) {
            await settle(t, 80); // also the message of the expiry
            // The master has begun to sign in.
            await t.tap(find.text(_l.auth_continue_email));
            await settle(t);
            await t.enterText(find.byType(TextField), 'b@exam');
          }
          s.hold!.complete();
          await settle(t, 20);

          expect(s.asked.skip(asked), isEmpty);
          expect(c.read(sessionStoreProvider).session, sessions);
          expect(find.text(_l.session_expired),
              how == 'expired' && !gone ? findsOneWidget : findsNothing);
          expect(t.takeException(), isNull);
          expectNothingLeft(c);
          if (gone) {
            expect(find.byType(EmailEntryScreen), findsOneWidget);
            expect(find.text('b@exam'), findsOneWidget);
            nav(t).pop();
            await settle(t);
          } else {
            expect(find.byType(SnackBar),
                how == 'expired' ? findsOneWidget : findsNothing);
            await settle(t, 80);
          }

          await signInAsB(t);
          expect(s.asked.skip(asked).take(3), [
            'POST /v1/auth/email/start',
            'POST /v1/auth/email/verify',
            'GET /v1/me',
          ]);
          expect(find.text('Client of B'), findsWidgets);
          expect(find.text('Client of A', skipOffstage: false), findsNothing);
          await drain(t);
        });
      }
    }
  }

  group('new online bookings (BOOK-04 rule 29)', () {
    final block = find.byType(NewBookingsBlock);
    final screen = find.byType(NewBookingsScreen);
    final detail = find.byType(AppointmentDetailSheet);

    /// «A» on Home with new bookings, and his days saved on the phone.
    Future<(ProviderContainer, _DaysCache)> startWithNew(
        WidgetTester t, _Server s, Map<String, int> bookings) async {
      s.newA = bookings;
      final cache = _DaysCache();
      final c = await start(t, s, cache);
      expect(block, findsOneWidget);
      expect('${cache.days}', contains('Client of A'));
      return (c, cache);
    }

    void expectNothingKept(ProviderContainer c, _DaysCache cache) {
      expectNothingLeft(c);
      expect(c.exists(seenBookingsProvider), isFalse);
      expect(c.exists(hadNewBookingProvider), isFalse);
      expect(c.exists(openDetailsProvider), isFalse);
      expect(cache.days, isEmpty);
      expect(find.textContaining('of A', skipOffstage: false), findsNothing);
    }

    /// The next master, with a new booking of the same id, starts clean: it is
    /// new, and only his own tap marks it.
    Future<void> expectCleanStart(
        WidgetTester t, _Server s, ProviderContainer c, _DaysCache cache,
        {void Function()? signedIn}) async {
      s
        ..newB = {'n': 1}
        ..seenStatus = 204
        ..holdSeen = null;
      final marks = s.marks.length;
      await signInAsB(t);
      signedIn?.call();
      // Every occasion to send a mark that waits (rule 27).
      await settle(t);
      c.read(backOnlineProvider.notifier).state++;
      t.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump(const Duration(minutes: 1));
      await settle(t);
      expect(s.marks.skip(marks), isEmpty);
      expect(c.read(seenBookingsProvider), isEmpty);
      expect(c.read(openDetailsProvider), 0);
      expect(find.byType(MainShell), findsOneWidget);
      expect(c.read(sessionOverProvider), isFalse);
      expect(await c.read(sessionStoreProvider).accessToken(), 'acc-b');
      expect(screen, findsNothing);
      expect(find.descendant(of: block, matching: find.textContaining('New of B')),
          findsOneWidget);
      expect(find.textContaining('of A', skipOffstage: false), findsNothing);
      expect('${cache.days}', isNot(contains('of A')));

      await t.tap(block);
      await settle(t);
      expect(detail, findsOneWidget);
      expect(s.marks.skip(marks), ['Bearer acc-b /v1/appointments/n/seen']);
      expect(t.takeException(), isNull);
    }

    for (final how in [
      'logout',
      'logout offline',
      'logout all',
      'expired',
      'deleted'
    ]) {
      testWidgets('$how while a mark waits to be sent: it is dropped, the next '
          'master starts clean', (t) async {
        final s = _Server()..seenStatus = 503;
        final (c, cache) = await startWithNew(t, s, {'n': 1, 'm': 2});
        await t.tap(block);
        await settle(t);
        await t.tap(find.byType(NewBookingRow).first);
        await settle(t);
        expect(detail, findsOneWidget);
        nav(t).pop();
        await settle(t);
        nav(t).pop();
        await settle(t);
        expect(block, findsOneWidget, reason: 'the other one');
        await t.pump(const Duration(minutes: 1));
        await settle(t);
        expect(s.marks, List.filled(2, 'Bearer acc-a /v1/appointments/n/seen'),
            reason: 'it waits and is tried again');

        if (how != 'expired') await tab(t, 'settings');
        await leave(t, s, how);
        final asked = s.asked.length;
        await settle(t, 80); // also the message of the expiry
        await t.pump(const Duration(minutes: 3));
        expect(s.asked.skip(asked), isEmpty);
        expectNothingKept(c, cache);
        s.offline = false;
        await expectCleanStart(t, s, c, cache);
        await drain(t);
      });
    }

    // Only the server can end the session under this screen.
    for (final card in [false, true]) {
      testWidgets('the session ends with the screen of all new bookings open'
          '${card ? ' and a card over it' : ''}: both leave, the next master '
          'starts clean', (t) async {
        final s = _Server();
        final (c, cache) = await startWithNew(t, s, {'n': 1, 'm': 2});
        await t.tap(block);
        await settle(t);
        expect(find.byType(NewBookingRow), findsNWidgets(2));

        if (card) {
          await t.tap(find.byType(NewBookingRow).first);
          await settle(t);
          expect(detail, findsOneWidget);
          await leave(t, s, 'expired');
        } else {
          s.dead = true;
          await t.drag(find.descendant(of: screen, matching: find.byType(ListView)),
              const Offset(0, 600));
          await settle(t, 20);
        }
        expect(c.read(sessionOverProvider), isTrue);
        await settle(t, 80);
        final asked = s.asked.length;
        await t.pump(const Duration(minutes: 3));
        expect(s.asked.skip(asked), isEmpty);
        expect(find.byType(SignInScreen), findsOneWidget);
        expect(screen, findsNothing);
        expect(detail, findsNothing);
        expect(s.marks, hasLength(card ? 1 : 0));
        expectNothingKept(c, cache);
        await expectCleanStart(t, s, c, cache);
        await drain(t);
      });
    }

    // Midnight keeps the lists of the day before in memory (rule 35).
    for (final (how, where) in [
      ('logout', 'Home'),
      ('logout offline', 'Home'),
      ('logout all', 'Home'),
      ('deleted', 'Home'),
      ('expired', 'Home'),
      ('expired', 'the screen of all new bookings'),
      ('expired', '«Hamısı»'),
      ('expired at midnight', 'Home'),
    ]) {
      testWidgets('midnight has carried the lists over, $where is open, then '
          '$how: nothing of them is left for the next master', (t) {
        final from = t.binding.clock.now();
        // 23:50 in Baku.
        final evening = DateTime.utc(2026, 12, 23, 19, 50);
        return withClock(
            Clock(() => evening.add(t.binding.clock.now().difference(from))),
            () async {
          final hamisi = find.byType(UnclosedScreen);
          final s = _Server()..unclosed = 4;
          final (c, cache) = await startWithNew(t, s, {'n': 1, 'm': 2});
          if (where.contains('new')) await t.tap(block);
          if (where == '«Hamısı»') {
            await t.tap(find.text(_l.home_unclosed_all(4)));
          }
          await settle(t);
          expect(screen, findsNWidgets(where.contains('new') ? 1 : 0));
          expect(hamisi, findsNWidgets(where == '«Hamısı»' ? 1 : 0));

          await t.pump(untilBakuMidnight() - const Duration(milliseconds: 100));
          // The answers for the new day do not come before the end.
          how == 'logout offline'
              ? s.offline = true
              : s.slowPaths = {'/v1/appointments'};
          if (how == 'expired at midnight') {
            // Home is still there, under the coming Sign-in.
            await c.read(sessionProvider.notifier).expire();
            for (var i = 0; i < 15; i++) {
              await t.pump(const Duration(milliseconds: 10));
            }
            expect(find.byType(MainShell, skipOffstage: false), findsOneWidget);
          } else {
            await settle(t);
            expect(
                find.descendant(
                    of: where.contains('new')
                        ? screen
                        : where == 'Home' ? block : hamisi,
                    matching: find.textContaining('of A')),
                findsWidgets,
                reason: 'carried over');
            if (how != 'expired') await tab(t, 'settings');
            await leave(t, s, how);
          }
          expect(bakuToday(), DateTime(2026, 12, 24));
          await settle(t, 80); // also the message of the expiry
          expect(screen, findsNothing);
          expect(hamisi, findsNothing);
          expectNothingKept(c, cache);

          s
            ..offline = false
            ..slowPaths = {'/v1/appointments'};
          await expectCleanStart(t, s, c, cache, signedIn: () {
            // Before his own lists come there is nothing in their place.
            expect(find.byType(MainShell), findsOneWidget);
            expect(find.textContaining('of A', skipOffstage: false), findsNothing);
            expect(block, findsNothing);
            // With them come the late answers to the first master.
            s.slow.complete();
          });
          nav(t).pop();
          s.newB = {'k': 2, 'm': 3};
          await settle(t);
          await t.pump(const Duration(minutes: 1));
          await settle(t);
          for (final (open, all, rows) in [
            (block, screen, 2),
            (find.text(_l.home_unclosed_all(4)), hamisi, 4),
          ]) {
            await t.tap(open);
            await settle(t);
            Finder of(String who) => find.descendant(
                of: all, matching: find.textContaining('of $who'));
            expect(of('B'), findsNWidgets(rows));
            expect(of('A'), findsNothing);
            nav(t).pop();
            await settle(t);
          }
          expect(find.textContaining('of A', skipOffstage: false), findsNothing);
          expect('${cache.days}', isNot(contains('of A')));
          expect(t.takeException(), isNull);
          await drain(t);
        });
      });
    }

    for (final refreshing in [false, true]) {
      testWidgets('401 to a mark, another master signs in before '
          '${refreshing ? 'the token is refreshed' : 'the answer'}: his session '
          'and his token stay, the mark is not sent again', (t) async {
        final hold = Completer<void>();
        final s = _Server()..seenStatus = 401;
        refreshing ? s.holdRefresh = hold : s.holdSeen = hold;
        final (c, cache) = await startWithNew(t, s, {'n': 1});
        await t.tap(block);
        await settle(t);
        expect(detail, findsOneWidget);
        nav(t).pop();
        await settle(t);
        const refresh = 'POST /v1/auth/refresh';
        expect(s.marks, ['Bearer acc-a /v1/appointments/n/seen']);
        expect(s.asked.where((r) => r == refresh), hasLength(refreshing ? 1 : 0));
        // Not «Çıxış»: its request waits for the refresh too.
        await c.read(sessionProvider.notifier).expire();
        await settle(t, 80);
        expectNothingKept(c, cache);

        await expectCleanStart(t, s, c, cache, signedIn: hold.complete);
        expect(s.asked.where((r) => r == refresh), hasLength(refreshing ? 1 : 0));
        expect(await c.read(sessionStoreProvider).refreshToken(), 'ref-b');
        expect(find.text(_l.session_expired), findsNothing);
        await drain(t);
      });
    }

    testWidgets('a mark made after the end of the session, while Home is still '
        'under the coming Sign-in: not sent, not kept', (t) async {
      final s = _Server();
      final (c, cache) = await startWithNew(t, s, {'n': 1});
      final a = t.widget<NewBookingsBlock>(block).items.single;
      await c.read(sessionProvider.notifier).expire();
      await t.pump();
      c.read(seenBookingsProvider.notifier).mark(a);
      expect(c.read(seenBookingsProvider), {'n'}, reason: 'it was made');
      await settle(t, 80);
      await t.pump(const Duration(minutes: 3));
      expect(s.marks, isEmpty);
      expectNothingKept(c, cache);
      await expectCleanStart(t, s, c, cache);
      await drain(t);
    });
  });

  // The card was closed before the answer; the list of its day is held for it.
  for (final how in ['logout', 'expired', 'deleted']) {
    for (final next in [false, true]) {
      testWidgets('175-AC35: $how after the card was closed, then 500'
          '${next ? ', the next master is in' : ''}: no message, nothing is left',
          (t) async {
        final s = _Server()
          ..answer = (500, err('INTERNAL'))
          ..hold = Completer<void>();
        final c = await start(t, s);
        await t.tap(find.descendant(
            of: find.byType(UnclosedCard),
            matching: find.textContaining('Client of A')));
        await settle(t);
        final card = find.byType(AppointmentDetailSheet);
        await t.tap(find.descendant(
            of: card, matching: find.text(_l.appt_no_show)));
        await settle(t, 3);
        expect(s.asked.last, 'POST /v1/appointments/x/status');
        nav(t).pop();
        await settle(t);
        expect(card, findsNothing);
        if (how != 'expired') await tab(t, 'settings');
        await leave(t, s, how);
        await settle(t, 80); // also the message of the expiry
        expectNothingLeft(c);
        if (next) await signInAsB(t);
        final asked = s.asked.length;
        s.hold!.complete();
        for (var i = 0; i < 20; i++) {
          await t.pump(const Duration(milliseconds: 100));
          expect(find.byType(SnackBar), findsNothing);
          expect(find.text(_l.error_generic), findsNothing);
          expect(find.textContaining('of A', skipOffstage: false), findsNothing);
        }
        // As before: with a session the day is read again after the error, as the
        // new master, for nobody.
        expect(s.asked.skip(asked), next ? ['GET /v1/appointments'] : isEmpty);
        expect(s.fake.requests.last.headers['Authorization'],
            next ? 'Bearer acc-b' : anything);
        if (!next) expectNothingLeft(c);
        expect(t.takeException(), isNull);
        await drain(t);
      });
    }
  }

  /// «Profil» with a changed name, «Saxla» pressed.
  Future<void> save(WidgetTester t) async {
    await tab(t, 'settings');
    await push(t, const ProfileEditScreen());
    await t.enterText(find.byType(TextField).first, 'Aygün Yeni');
    await t.pump();
    await t.tap(find.text(_l.save));
    await t.pump(const Duration(milliseconds: 100));
  }

  // Midnight keeps the list of the day before in memory (TECH-175 item 8).
  for (final (how, where) in [
    ('logout', 'Home'),
    ('logout offline', 'Home'),
    ('logout all', 'Home'),
    ('deleted', 'Home'),
    ('expired', 'Home'),
    ('expired', '«Hamısı»'),
    ('expired at midnight', 'Home'),
  ]) {
    testWidgets('175-AC52: midnight has carried the list over, $where is open, '
        'then $how: nothing of it is left for the next master', (t) {
      final from = t.binding.clock.now();
      // 23:50 in Baku.
      final evening = DateTime.utc(2026, 12, 23, 19, 50);
      return withClock(
          Clock(() => evening.add(t.binding.clock.now().difference(from))),
          () async {
        final block = find.byType(UnclosedBlock);
        final hamisi = find.byType(UnclosedScreen);
        final s = _Server()..unclosed = 4;
        final cache = _DaysCache();
        final c = await start(t, s, cache);
        expect('${cache.days}', contains('Client of A'));
        if (where == '«Hamısı»') {
          await t.tap(find.text(_l.home_unclosed_all(4)));
          await settle(t);
          expect(hamisi, findsOneWidget);
        }

        await t.pump(untilBakuMidnight() - const Duration(milliseconds: 100));
        // The answers for the new day do not come before the end.
        how == 'logout offline'
            ? s.offline = true
            : s.slowPaths = {'/v1/appointments'};
        if (how == 'expired at midnight') {
          // Home is still there, under the coming Sign-in.
          await c.read(sessionProvider.notifier).expire();
          for (var i = 0; i < 15; i++) {
            await t.pump(const Duration(milliseconds: 10));
          }
          expect(find.byType(MainShell, skipOffstage: false), findsOneWidget);
        } else {
          await settle(t);
          expect(
              find.descendant(
                  of: where == 'Home' ? block : hamisi,
                  matching: find.textContaining('of A')),
              findsWidgets,
              reason: 'carried over');
          if (how != 'expired') await tab(t, 'settings');
          await leave(t, s, how);
        }
        expect(bakuToday(), DateTime(2026, 12, 24));
        await settle(t, 80); // also the message of the expiry
        expect(hamisi, findsNothing);
        expectNothingLeft(c);
        expect(cache.days, isEmpty);
        expect(find.textContaining('of A', skipOffstage: false), findsNothing);

        s
          ..offline = false
          ..slowPaths = {'/v1/appointments'};
        await signInAsB(t);
        // Before his own lists come there is nothing in their place.
        expect(find.textContaining('of A', skipOffstage: false), findsNothing);
        expect(block, findsNothing);
        // With them come the late answers to the first master.
        s.slow.complete();
        for (var i = 0; i < 24; i++) {
          await t.pump(const Duration(milliseconds: 50));
          expect(find.textContaining('of A', skipOffstage: false), findsNothing);
        }
        await t.tap(find.text(_l.home_unclosed_all(4)));
        await settle(t);
        expect(
            find.descendant(
                of: hamisi, matching: find.textContaining('of B')),
            findsNWidgets(4));
        expect(find.textContaining('of A', skipOffstage: false), findsNothing);
        expect('${cache.days}', isNot(contains('of A')));
        expect(t.takeException(), isNull);
        await drain(t);
      });
    });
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
