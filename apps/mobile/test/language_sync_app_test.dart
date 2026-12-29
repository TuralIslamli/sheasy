// TECH-178, QA: the language and the server in the whole app, what the master
// sees meanwhile. The rule itself: language_sync_test.dart.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sheasy/app.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/providers/locale_provider.dart';
import 'package:sheasy/core/storage/session_store.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/features/auth/domain/sign_in_providers.dart';
import 'package:sheasy/features/auth/presentation/sign_in_screen.dart';
import 'package:sheasy/features/home/presentation/widgets/home_header.dart';
import 'package:sheasy/features/onboarding/presentation/onboarding_flow.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';
import 'package:sheasy/features/settings/presentation/account_email_screen.dart';
import 'package:sheasy/features/settings/presentation/settings_screen.dart';
import 'package:sheasy/features/splash/splash_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import 'core/api/fake_backend.dart';
import 'features/auth/auth_harness.dart' show NoDiskCache;
import 'features/calendar/appointments_harness.dart' show closedWeek;
import 'features/online_booking/online_booking_harness.dart' show meJson;
import 'test_me.dart';

final _az = lookupAppLocalizations(const Locale('az'));
final _ru = lookupAppLocalizations(const Locale('ru'));
const _name = 'Aysel Test';

class _Server {
  _Server({this.locale = 'az'});

  String locale;
  bool offline = false;
  bool onboarded = true;

  /// The answer to `GET /v1/me` when it is not the profile.
  (int, Object)? meAnswer;

  /// The same for `PATCH /v1/me`; not saved then.
  (int, Object)? patchAnswer;

  /// Set → the next answers to GET / PATCH of `/v1/me` wait.
  Completer<void>? holdMe, holdPatch;

  Map<String, Object> _profile() {
    final me = meJson(onboardedMe.copyWith(locale: locale));
    (me['profile']! as Map)
      ..['displayName'] = _name
      ..['onboardingCompletedAt'] = onboarded ? '2026-12-01T00:00:00Z' : null;
    return me;
  }

  late final fake = FakeBackend((o) async {
    if (offline) {
      throw DioException.connectionError(requestOptions: o, reason: 'offline');
    }
    if (o.path.startsWith('/v1/public/')) {
      return (
        200,
        {'termsVersion': '2026-12-01', 'privacyPolicyVersion': '2026-12-01'}
      );
    }
    if (o.path == '/v1/auth/refresh') return (401, err('INVALID_REFRESH_TOKEN'));
    if (o.path == '/v1/me' && o.method == 'PATCH') {
      await holdPatch?.future;
      if (patchAnswer case final answer?) return answer;
      locale = (o.data as Map)['locale'] as String;
      return (200, _profile());
    }
    if (o.path == '/v1/me' && o.method == 'GET') {
      final profile = _profile();
      await holdMe?.future;
      return meAnswer ?? (200, profile);
    }
    if (o.path == '/v1/me/working-hours') return (200, {'days': closedWeek});
    return (200, {'items': <Object>[]});
  });

  List<Object?> get sent => [
        for (final r in fake.requests)
          if (r.path == '/v1/me' && r.method == 'PATCH')
            (r.data as Map)['locale']
      ];
}

Future<void> _wait(WidgetTester t, [int seconds = 1]) async {
  for (var i = 0; i < seconds * 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<ProviderContainer> _start(WidgetTester t, _Server s,
    {String? chosen,
    String? taken,
    bool signedIn = true,
    bool splash = true}) async {
  SharedPreferences.setMockInitialValues({
    if (chosen != null) 'sheasy_locale': chosen,
    if (taken != null) 'sheasy_account_locale': taken,
  });
  FlutterSecureStorage.setMockInitialValues({
    if (signedIn) SessionStore.accessTokenKey: 'a',
    if (signedIn) SessionStore.refreshTokenKey: 'r',
  });
  await t.pumpWidget(ProviderScope(overrides: [
    secureCacheProvider.overrideWithValue(NoDiskCache()),
    apiClientProvider.overrideWith((ref) => buildApiDio(
        store: ref.watch(sessionStoreProvider),
        onSessionExpired: () => ref.read(sessionProvider.notifier).expire(),
        languageCode: () => ref.read(localeProvider).languageCode,
        onOffline: (v) => ref.read(offlineProvider.notifier).state = v,
        adapter: s.fake,
        debug: false)),
  ], child: const SheasyApp()));
  if (splash) await _wait(t, 4);
  return ProviderScope.containerOf(t.element(find.byType(SheasyApp)));
}

/// As the master does, in Settings.
Future<void> _pick(WidgetTester t, String name) async {
  await t.tap(find.byKey(const ValueKey('nav_tab_settings')));
  await _wait(t);
  await t.tap(find.byIcon(LucideIcons.globe));
  await _wait(t);
  await t.tap(find.text(name).last);
  await _wait(t);
}

void main() {
  setUpAll(initBakuTime);

  void expectQuiet(WidgetTester t) {
    expect(find.byType(SnackBar), findsNothing);
    expect(find.byType(StateMessage), findsNothing);
    expect(find.byType(Dialog), findsNothing);
    expect(t.takeException(), isNull);
  }

  // Back online with a language picked offline: the profile loads again under
  // the open screen.
  for (final answer in [200, 500]) {
    for (final screen in ['Home', 'Settings', 'Profile', 'E-mail']) {
      testWidgets('back online, the profile is loaded again and gets $answer: '
          '$screen shows what it did', (t) async {
        final s = _Server();
        final c = await _start(t, s);
        s.offline = true;
        await _pick(t, 'Русский');
        expect(c.read(offlineProvider), isTrue);
        expect(s.sent, ['ru']);
        if (screen == 'Home') {
          c.read(mainTabIndexProvider.notifier).state = 0;
          await _wait(t);
        }
        if (screen == 'Profile' || screen == 'E-mail') {
          s.offline = false; // the profile screen loads by itself when opened
          s.patchAnswer = (500, err('INTERNAL'));
          unawaited(Navigator.of(t.element(find.byType(MainShell))).push(
              MaterialPageRoute<void>(
                  builder: (_) => screen == 'Profile'
                      ? const ProfileEditScreen()
                      : const AccountEmailScreen())));
          await _wait(t, 25); // and the pause of 10 s is over
          expect(c.read(offlineProvider), isFalse);
          s.offline = true;
          c.read(offlineProvider.notifier).state = true;
          await _wait(t);
        }
        void look() {
          switch (screen) {
            case 'Home':
              expect(
                  find.descendant(
                      of: find.byType(HomeHeader),
                      matching: find.textContaining('Aysel')),
                  findsWidgets);
            case 'Settings':
              expect(
                  find.descendant(
                      of: find.byType(SettingsScreen),
                      matching: find.text(_name)),
                  findsOneWidget);
            case 'Profile':
              expect(find.widgetWithText(TextField, _name), findsOneWidget);
            case 'E-mail':
              expect(
                  find.descendant(
                      of: find.byType(AccountEmailScreen),
                      matching: find.text(onboardedMe.email)),
                  findsOneWidget);
          }
          expect(find.byType(CircularProgressIndicator), findsNothing);
          expect(find.byType(SnackBar), findsNothing);
          expect(t.takeException(), isNull);
        }

        look();
        final sent = s.sent.length;
        final asked = s.fake.requests.length;
        s
          ..patchAnswer = null
          ..offline = false;
        final hold = s.holdMe = Completer();
        c.read(offlineProvider.notifier).state = false;
        for (var i = 0; i < 10; i++) {
          await t.pump(const Duration(milliseconds: 100));
          look();
        }
        expect(
            s.fake.requests
                .skip(asked)
                .where((r) => r.path == '/v1/me' && r.method == 'GET'),
            hasLength(1));
        if (answer != 200) s.meAnswer = (answer, err('INTERNAL'));
        s.holdMe = null;
        hold.complete();
        for (var i = 0; i < 10; i++) {
          await t.pump(const Duration(milliseconds: 100));
          if (!(answer == 500 && screen == 'E-mail')) look();
        }
        if (!(answer == 500 && screen == 'E-mail')) expectQuiet(t);
        expect(s.sent.skip(sent), answer == 200 ? ['ru'] : isEmpty);
        await _wait(t, 25);
        expect(s.sent.skip(sent), answer == 200 ? ['ru'] : isEmpty);
        expect(c.read(localeProvider).languageCode, 'ru');
        if (answer == 500) {
          s.meAnswer = null;
          c.invalidate(meProvider);
          await _wait(t);
          expect(s.sent.skip(sent), ['ru']);
        }
      });
    }
  }

  testWidgets('a start offline with another language on the server: nothing is '
      'sent or said, then one request', (t) async {
    final s = _Server()..offline = true;
    final c = await _start(t, s, chosen: 'ru');
    await _wait(t, 3);
    expect(find.byType(MainShell), findsOneWidget);
    expect(s.sent, isEmpty);
    expect(find.byType(SnackBar), findsNothing);
    s.offline = false;
    await _wait(t, 25);
    expect(s.sent, ['ru']);
    expect(s.locale, 'ru');
    expect(c.read(localeProvider).languageCode, 'ru');
    expectQuiet(t);
  });

  for (final code in [400, 404, 422, 429, 503]) {
    testWidgets('the server answers $code: nothing is shown, not repeated until '
        'the next load', (t) async {
      final s = _Server()..patchAnswer = (code, err('ANY'));
      final c = await _start(t, s, chosen: 'ru');
      await _wait(t, 30);
      expect(s.sent, ['ru']);
      expect(c.read(sessionProvider), SessionStatus.active);
      expectQuiet(t);
      s.patchAnswer = null;
      c.invalidate(meProvider);
      await _wait(t);
      expect(s.sent, ['ru', 'ru']);
      expect(s.locale, 'ru');
    });
  }

  for (final (what, chosen, taken) in [
    ('picked', 'ru', null),
    ('taken from another account', null, 'ru'),
  ]) {
    testWidgets('a new account, the language of the phone was $what: no '
        'request for it, onboarding opens', (t) async {
      // The account is made in the language of the app.
      final s = _Server(locale: 'ru')..onboarded = false;
      final c =
          await _start(t, s, chosen: chosen, taken: taken, signedIn: false);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(c.read(localeProvider).languageCode, 'ru');
      final onboarding = c.read(completeSignInProvider)(
          'new@sheasy.az',
          AuthSessionResponse.fromJson({...tokens('n', 'rn'), 'isNewUser': true}));
      await _wait(t);
      expect(await onboarding, isTrue);
      unawaited(Navigator.of(t.element(find.byType(SignInScreen)))
          .pushAndRemoveUntil(
              MaterialPageRoute<void>(builder: (_) => const OnboardingFlow()),
              (_) => false));
      c.read(meProvider);
      await _wait(t, 3);
      expect(find.byType(OnboardingFlow), findsOneWidget);
      expect(s.sent, isEmpty);
      expect(c.read(localeProvider).languageCode, 'ru');
      expectQuiet(t);
    });
  }

  for (final all in [false, true]) {
    for (final refused in [false, true]) {
      testWidgets('${all ? 'signed out everywhere' : 'signed out'} with one '
          'language on its way and another waiting, then the answer '
          '${refused ? '401' : '200'}: nothing is sent or said', (t) async {
        final s = _Server();
        final hold = s.holdPatch = Completer();
        final c = await _start(t, s, chosen: 'ru');
        expect(s.sent, ['ru']);
        await _pick(t, 'English');
        expect(s.sent, ['ru']);
        final en = lookupAppLocalizations(const Locale('en'));
        final exit = all ? en.logout_all : en.settings_logout;
        await t.scrollUntilVisible(find.text(exit), 200,
            scrollable: find
                .descendant(
                    of: find.byType(SettingsScreen),
                    matching: find.byType(Scrollable))
                .first);
        await t.ensureVisible(find.text(exit));
        await t.pump();
        await t.tap(find.text(exit));
        await _wait(t);
        await t.tap(find.descendant(
            of: find.byType(Dialog), matching: find.text(exit)));
        await _wait(t);
        expect(find.byType(SignInScreen), findsOneWidget);
        final asked = s.fake.requests.length;
        if (refused) s.patchAnswer = (401, err('UNAUTHORIZED'));
        hold.complete();
        await _wait(t, 25);
        expect(s.sent, ['ru']);
        expect(
            [for (final r in s.fake.requests.skip(asked)) r.path],
            everyElement(startsWith('/v1/public/')));
        expect(c.read(sessionProvider), SessionStatus.active);
        expect(find.text(en.session_expired), findsNothing);
        // The next master sees the language of the phone.
        expect(c.read(localeProvider).languageCode, 'en');
      });
    }
  }

  // On a phone the preferences come after the first frame; the slogan is drawn
  // from 1.1 s on.
  for (final (chosen, taken) in [(null, 'ru'), ('ru', 'en'), ('tr', 'ru')]) {
    for (final signedIn in [true, false]) {
      testWidgets('a start with picked: $chosen, taken: $taken, signed in: '
          '$signedIn: Russian in every frame that has text', (t) async {
        final s = _Server(locale: 'ru');
        final hold = s.holdMe = Completer();
        await _start(t, s,
            chosen: chosen, taken: taken, signedIn: signedIn, splash: false);
        var slogans = 0;
        for (var i = 0; i < 350; i++) {
          await t.pump(const Duration(milliseconds: 16));
          if (i == 200) hold.complete();
          expect(find.text(_az.auth_slogan), findsNothing, reason: '$i');
          final splash = find.byType(SplashScreen).evaluate();
          if (splash.isEmpty) continue;
          expect(Localizations.localeOf(splash.first).languageCode, 'ru',
              reason: '$i');
          slogans++;
        }
        expect(slogans, greaterThan(100));
        final screen =
            find.byWidgetPredicate((w) => w is MainShell || w is SignInScreen);
        expect(Localizations.localeOf(t.element(screen)).languageCode, 'ru');
        if (!signedIn) expect(find.text(_ru.auth_slogan), findsOneWidget);
        expect(s.sent, isEmpty);
        await _wait(t, 3);
      });
    }
  }
}
