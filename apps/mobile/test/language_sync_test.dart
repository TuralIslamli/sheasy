// TECH-178: the language chosen on this phone reaches the server with the next
// load of `/v1/me`. The app itself, back online: app_session_test.dart.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart' show Locale;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/providers/locale_provider.dart';
import 'package:sheasy/core/storage/session_store.dart';
import 'package:sheasy/features/auth/domain/sign_in_providers.dart';
import 'package:sheasy/features/settings/domain/account_providers.dart';

import 'core/api/fake_backend.dart';
import 'features/auth/auth_harness.dart' show NoDiskCache;
import 'features/online_booking/online_booking_harness.dart' show meJson;
import 'test_me.dart';

/// The account language on the server, by access token.
late Map<String, String> _server;
late FakeBackend _fake;

/// The answer to PATCH and to a refresh when it is not a success.
(int, Object)? _refusal;

/// Set → the answer to `GET /v1/me` waits for it.
Completer<void>? _profile;

Future<(int, Object)> _answer(RequestOptions o) async {
  final token = '${o.headers['Authorization']}'.replaceFirst('Bearer ', '');
  if (o.path == '/v1/auth/refresh') return (401, err('INVALID_REFRESH_TOKEN'));
  if (o.path != '/v1/me') return (404, err('NOT_FOUND'));
  if (!_server.containsKey(token)) return (401, err('UNAUTHORIZED'));
  if (o.method == 'PATCH') {
    if (_refusal case final refusal?) return refusal;
    _server[token] = (o.data as Map)['locale'] as String;
    return (200, meJson(onboardedMe.copyWith(locale: _server[token]!)));
  }
  final locale = _server[token]!; // as it was when the request came
  await _profile?.future;
  return (200, meJson(onboardedMe.copyWith(locale: locale)));
}

/// What was sent: `token language`.
List<String> get _sent => [
      for (final r in _fake.requests)
        if (r.method == 'PATCH')
          '${'${r.headers['Authorization']}'.split(' ').last} ${(r.data as Map)['locale']}'
    ];

/// The app of a master signed in as `a`, with [chosen] picked on the phone or
/// [taken] from an account. [chosen] is also all that older builds stored.
ProviderContainer _app({String? chosen, String? taken, bool signedIn = true}) {
  SharedPreferences.setMockInitialValues({
    if (chosen != null) 'sheasy_locale': chosen,
    if (taken != null) 'sheasy_account_locale': taken,
  });
  FlutterSecureStorage.setMockInitialValues({
    if (signedIn) SessionStore.accessTokenKey: 'a',
    if (signedIn) SessionStore.refreshTokenKey: 'ra',
  });
  final c = ProviderContainer(overrides: [
    secureCacheProvider.overrideWithValue(NoDiskCache()),
    apiClientProvider.overrideWith((ref) => buildApiDio(
        store: ref.watch(sessionStoreProvider),
        onSessionExpired: () => ref.read(sessionProvider.notifier).expire(),
        adapter: _fake,
        debug: false)),
  ]);
  addTearDown(c.dispose);
  return c;
}

Future<void> _load(ProviderContainer c) async {
  c.invalidate(meProvider);
  await c.read(meProvider.future);
  await pumpEventQueue();
}

/// As Settings does.
void _pick(ProviderContainer c, String code) {
  c.read(localeProvider.notifier).setLocale(Locale(code));
  c
      .read(accountRepositoryProvider)
      .setLocale(code, session: c.read(sessionStoreProvider).session)
      .ignore();
}

Future<bool> _signIn(ProviderContainer c, String token) =>
    c.read(completeSignInProvider)('$token@sheasy.az',
        AuthSessionResponse.fromJson({...tokens(token, 'r$token'), 'isNewUser': false}));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    _server = {'a': 'az'};
    _fake = FakeBackend(_answer);
    _refusal = null;
    _profile = null;
  });

  test('AC1: another language on the server → sent once per load, not on '
      'every reading of the profile', () async {
    final c = _app(chosen: 'ru');
    await _load(c);
    expect(_sent, ['a ru']);
    // The loaded profile still says `az`.
    expect(c.read(currentMeProvider)!.locale, 'az');
    await c.read(meProvider.future);
    await pumpEventQueue();
    expect(_sent, ['a ru']);
    await _load(c);
    expect(c.read(currentMeProvider)!.locale, 'ru');
    expect(_sent, ['a ru']);
  });

  test('AC2: the same language → nothing is sent', () async {
    await _load(_app(chosen: 'az'));
    expect(_sent, isEmpty);
  });

  test('AC2: nothing picked → the account language on every load, nothing is '
      'sent', () async {
    final c = _app();
    for (final code in ['ru', 'en', 'az']) {
      _server['a'] = code; // changed on another phone
      await _load(c);
      expect(c.read(localeProvider).languageCode, code);
    }
    expect(_sent, isEmpty);
  });

  test('AC2: nothing picked, the older of two loads answers last → its '
      'language is not taken', () async {
    final c = _app();
    final old = _profile = Completer();
    c.listen(meProvider, (_, __) {});
    await pumpEventQueue();
    _server['a'] = 'ru';
    _profile = null;
    await _load(c);
    old.complete();
    await pumpEventQueue();
    expect(c.read(localeProvider).languageCode, 'ru');
  });

  test('AC2: a language taken from the account, then one picked → sent',
      () async {
    final c = _app(taken: 'ru');
    c.read(localeProvider.notifier).setLocale(const Locale('en'));
    await _load(c);
    expect(_sent, ['a en']);
    expect(c.read(localeProvider).languageCode, 'en');
  });

  test('AC8: a stored code outside az / ru / en is not a choice', () async {
    _server['a'] = 'ru';
    final c = _app(chosen: 'tr');
    await _load(c);
    expect(c.read(localeProvider).languageCode, 'ru');
    expect(_sent, isEmpty);
  });

  test('AC9: the language stored by an older build stays and is sent',
      () async {
    final c = _app(chosen: 'en');
    await _load(c);
    expect(c.read(localeProvider).languageCode, 'en');
    expect(_sent, ['a en']);
  });

  test('AC3: languages picked while the request is in flight go after the '
      'answer, the last one only', () async {
    final c = _app(chosen: 'ru');
    final answer = _fake.write = Completer();
    await _load(c);
    _pick(c, 'az');
    _pick(c, 'en');
    await _load(c); // finds `en` chosen, already waiting
    expect(_sent, ['a ru']);
    answer.complete(null);
    await pumpEventQueue();
    expect(_sent, ['a ru', 'a en']);
    expect(_server['a'], 'en');
  });

  test('AC4: a refused request is sent again by the next load only', () async {
    _refusal = (500, err('INTERNAL'));
    final c = _app(chosen: 'ru');
    await _load(c);
    expect(c.read(meProvider).hasError, isFalse);
    expect(_sent, ['a ru']);
    _refusal = null;
    await _load(c);
    expect(_sent, ['a ru', 'a ru']);
    expect(_server['a'], 'ru');
  });

  test('AC5: sign-in to an existing account → the server gets the language of '
      'the phone', () async {
    _server = {'b': 'az'};
    final c = _app(chosen: 'ru', signedIn: false);
    expect(await _signIn(c, 'b'), isTrue); // meJson: onboarding not finished
    await pumpEventQueue();
    expect(_sent, ['b ru']);
  });

  test('AC5: the language of the phone came from the previous account → the '
      'new account\'s is taken, nothing is sent', () async {
    _server = {'a': 'ru', 'b': 'en'};
    final c = _app();
    await _load(c);
    await c.read(sessionProvider.notifier).signOutLocally();
    expect(c.read(localeProvider).languageCode, 'ru'); // the sign-in screen
    await _signIn(c, 'b');
    await pumpEventQueue();
    expect(c.read(localeProvider).languageCode, 'en');
    expect(_sent, isEmpty);
  });

  test('AC10: the previous master\'s profile answers when the next one is '
      'signed in, nothing picked → no language changes', () async {
    _server = {'a': 'ru', 'b': 'en'};
    final c = _app();
    final late = _profile = Completer();
    c.listen(meProvider, (_, __) {});
    await pumpEventQueue();
    await c.read(sessionProvider.notifier).signOutLocally();
    _profile = null;
    await _signIn(c, 'b');
    late.complete();
    await pumpEventQueue();
    expect(_fake.requests.first.headers['Authorization'], 'Bearer a');
    expect(c.read(localeProvider).languageCode, 'en');
    expect(
        (await SharedPreferences.getInstance()).getString('sheasy_account_locale'),
        'en');
    expect(_sent, isEmpty);
    expect(_server['b'], 'en');
  });

  test('AC6: the profile answers after the sign-out → nothing is sent',
      () async {
    final c = _app(chosen: 'ru');
    _profile = Completer();
    c.read(meProvider.future).ignore();
    await pumpEventQueue();
    await c.read(sessionProvider.notifier).signOutLocally();
    _profile!.complete();
    await pumpEventQueue();
    expect(_fake.requests, hasLength(1));
  });

  for (final next in [null, 'b']) {
    test('AC6: a language waits, then sign-out, then '
        '${next == null ? 'nobody' : 'another master'} → it is not sent',
        () async {
      _server['b'] = 'en'; // the language of the phone: B has nothing to send
      final c = _app(chosen: 'ru');
      final answer = _fake.write = Completer();
      await _load(c);
      _pick(c, 'en');
      await c.read(sessionProvider.notifier).signOutLocally();
      if (next != null) await _signIn(c, next);
      answer.complete(null);
      await pumpEventQueue();
      expect(_sent, ['a ru']);
      expect(c.read(sessionProvider), SessionStatus.active);
    });
  }

  for (final refused in [false, true]) {
    test('AC6: the account is deleted with a language on its way and another '
        'waiting, the answer is ${refused ? '401' : '200'} → nothing more',
        () async {
      final c = _app(chosen: 'ru');
      final answer = _fake.write = Completer();
      await _load(c);
      _pick(c, 'en');
      await c.read(sessionProvider.notifier).signOutLocally(forgetEmail: true);
      final asked = _fake.requests.length;
      answer.complete(refused ? (401, err('UNAUTHORIZED')) : null);
      await pumpEventQueue();
      expect(_fake.requests, hasLength(asked));
      expect(_sent, ['a ru']);
      expect(c.read(sessionProvider), SessionStatus.active);
    });
  }

  test('AC6: the request of the previous master still hangs → the next one '
      'sends his own', () async {
    _server['b'] = 'az';
    final c = _app(chosen: 'ru');
    final answer = _fake.write = Completer();
    await _load(c);
    await c.read(sessionProvider.notifier).signOutLocally();
    await _signIn(c, 'b');
    answer.complete(null);
    await pumpEventQueue();
    expect(_sent, ['a ru', 'b ru']);
  });

  test('401 on the request: the session expires once, nothing more is sent',
      () async {
    _refusal = (401, err('UNAUTHORIZED'));
    final c = _app(chosen: 'ru');
    final seen = <SessionStatus>[];
    c.listen(sessionProvider, (_, s) => seen.add(s));
    await _load(c);
    await pumpEventQueue();
    expect(seen, [SessionStatus.expired]);
    expect(_sent, ['a ru']);
    expect(_fake.count('/v1/auth/refresh'), 1);
  });
}
