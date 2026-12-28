import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/api/auth_interceptor.dart';
import 'package:sheasy/core/api/mock/mock_adapter.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/storage/session_store.dart';

import 'fake_backend.dart';

const refreshPath = '/v1/auth/refresh';

/// The phone cannot delete the cache.
class _BrokenCache extends SecureCache {
  @override
  Future<void> wipe() async => throw StateError('disk');
}

void main() {
  late Directory hiveDir;
  late SessionStore store;
  late SessionNotifier session;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({
      SessionStore.accessTokenKey: 'old-access',
      SessionStore.refreshTokenKey: 'old-refresh',
      SessionStore.lastEmailKey: 'aynur@gmail.com',
    });
    hiveDir = await Directory.systemTemp.createTemp('hive');
    Hive.init(hiveDir.path);
    store = SessionStore();
    session = SessionNotifier(store, SecureCache());
  });

  tearDown(() async {
    await Hive.close();
    await hiveDir.delete(recursive: true);
  });

  Dio build(FakeBackend backend) => buildApiDio(
        store: store,
        onSessionExpired: session.expire,
        adapter: backend,
      );

  /// Protected endpoint: 200 only with the new token.
  Future<(int, Object)> protected(RequestOptions o) async =>
      o.headers['Authorization'] == 'Bearer new-access'
          ? (200, {'ok': o.path})
          : (401, err('UNAUTHORIZED'));

  test('3 parallel 401s → exactly one delayed refresh, all 3 succeed, '
      'new refresh token stored', () async {
    // Made-up requests: /v1/a, b, c.
    final backend = FakeBackend(checkContract: false, (o) async {
      if (o.path == refreshPath) {
        expect(o.data, {'refreshToken': 'old-refresh'});
        await Future<void>.delayed(const Duration(milliseconds: 100));
        return (200, tokens('new-access', 'new-refresh'));
      }
      return protected(o);
    });
    final dio = build(backend);

    final results = await Future.wait(
        ['/v1/a', '/v1/b', '/v1/c'].map((p) => dio.get<Map<String, dynamic>>(p)));

    expect(results.map((r) => r.data!['ok']), ['/v1/a', '/v1/b', '/v1/c']);
    expect(backend.count(refreshPath), 1);
    expect(await store.refreshToken(), 'new-refresh');
    expect(await store.accessToken(), 'new-access');
    expect(session.state, SessionStatus.active);
  });

  test('a 401 that arrives after the refresh finished reuses the new token',
      () async {
    // Made-up requests: /v1/fast, slow.
    final backend = FakeBackend(checkContract: false, (o) async {
      if (o.path == refreshPath) return (200, tokens('new-access', 'new-refresh'));
      if (o.path == '/v1/slow' && o.headers['Authorization'] != 'Bearer new-access') {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      return protected(o);
    });
    final dio = build(backend);

    await Future.wait([dio.get<Object>('/v1/fast'), dio.get<Object>('/v1/slow')]);

    expect(backend.count(refreshPath), 1);
  });

  test('refresh → 401 INVALID_REFRESH_TOKEN: tokens deleted, cache wiped, '
      'session expired', () async {
    final box = await SecureCache().open<String>('appointments_cache');
    await box.put('c1', 'Aysel');
    final boxFile = File('${hiveDir.path}/appointments_cache.hive');
    expect(boxFile.existsSync(), isTrue);

    final backend = FakeBackend((o) async => o.path == refreshPath
        ? (401, err('INVALID_REFRESH_TOKEN'))
        : (401, err('UNAUTHORIZED')));
    final dio = build(backend);

    await expectLater(dio.get<Object>('/v1/me'), throwsA(isA<DioException>()));

    expect(session.state, SessionStatus.expired);
    expect(await store.accessToken(), isNull);
    expect(await store.refreshToken(), isNull);
    expect(await store.lastEmail(), 'aynur@gmail.com', reason: 'pre-fill (D-56)');
    expect(boxFile.existsSync(), isFalse);
    expect(await secureStorage.read(key: SecureCache.keyName), isNull);
  });

  test('401 again after a successful refresh → session expired', () async {
    final backend = FakeBackend((o) async => o.path == refreshPath
        ? (200, tokens('new-access', 'new-refresh'))
        : (401, err('UNAUTHORIZED')));
    final dio = build(backend);

    await expectLater(dio.get<Object>('/v1/me'), throwsA(isA<DioException>()));

    expect(backend.count(refreshPath), 1);
    expect(backend.count('/v1/me'), 2);
    expect(session.state, SessionStatus.expired);
    expect(await store.refreshToken(), isNull);
  });

  test('401 INVALID_REFRESH_TOKEN from any endpoint → session expired '
      '(email confirm, UI-30)', () async {
    // No body in the request: only the 401 answer matters here.
    final backend = FakeBackend(checkContract: false, (o) async => (401, err('INVALID_REFRESH_TOKEN')));
    final dio = build(backend);

    await expectLater(
        dio.post<Object>('/v1/me/email/confirm'), throwsA(isA<DioException>()));

    expect(backend.count(refreshPath), 0);
    expect(session.state, SessionStatus.expired);
  });

  test('refresh fails without a response → session kept', () async {
    final backend = FakeBackend((o) async {
      if (o.path == refreshPath) {
        throw DioException.connectionError(requestOptions: o, reason: 'offline');
      }
      return protected(o);
    });
    final dio = build(backend);

    await expectLater(dio.get<Object>('/v1/me'), throwsA(isA<DioException>()));

    expect(session.state, SessionStatus.active);
    expect(await store.refreshToken(), 'old-refresh');
  });

  test('refresh 200 with a malformed body → request fails, no hang, '
      'session kept', () async {
    final backend = FakeBackend((o) async => o.path == refreshPath
        ? (200, {'unexpected': true})
        : (401, err('UNAUTHORIZED')));
    final dio = build(backend);

    await expectLater(
      dio.get<Object>('/v1/me').timeout(const Duration(seconds: 5)),
      throwsA(isA<DioException>()),
    );

    expect(backend.count(refreshPath), 1);
    expect(session.state, SessionStatus.active);
    expect(await store.refreshToken(), 'old-refresh');
  });

  group('UI-30 flags', () {
    final logoutOptions = Options(extra: {
      AuthInterceptor.refreshTokenInBody: true,
      AuthInterceptor.silentExpiry: true,
    });

    test('refreshTokenInBody: the retry after a refresh carries the new '
        'refresh token, never the rotated one', () async {
      final backend = FakeBackend((o) async {
        if (o.path == refreshPath) return (200, tokens('new-access', 'new-refresh'));
        return protected(o);
      });
      final dio = build(backend);

      await dio.post<Object>('/v1/auth/logout',
          data: {'refreshToken': 'stale', 'deviceId': 'd1'}, options: logoutOptions);

      // The retry reuses the same RequestOptions, so the record shows the
      // body as finally sent: the placeholder is gone, the new token is in.
      final sent = backend.requests.where((r) => r.path == '/v1/auth/logout').toList();
      expect(sent, hasLength(2));
      expect(sent.last.data, {'refreshToken': 'new-refresh', 'deviceId': 'd1'});
    });

    test('silentExpiry: a dead session during logout does not start '
        '«session expired»', () async {
      final backend = FakeBackend((o) async => o.path == refreshPath
          ? (401, err('INVALID_REFRESH_TOKEN'))
          : (401, err('UNAUTHORIZED')));
      final dio = build(backend);

      await expectLater(
          dio.post<Object>('/v1/auth/logout',
              data: {'refreshToken': 'x'}, options: logoutOptions),
          throwsA(isA<DioException>()));

      expect(session.state, SessionStatus.active);
      expect(await store.refreshToken(), 'old-refresh',
          reason: 'the caller wipes the session itself');
    });

    test('refresh 401 after the pair was replaced (email confirm) → retry '
        'with the current access, the session stays', () async {
      // Made-up requests: /v1/a.
      final backend = FakeBackend(checkContract: false, (o) async {
        if (o.path == refreshPath) {
          // Confirm committed meanwhile: new family stored, the old one revoked.
          await store.replaceTokens(
              AuthTokensResponse.fromJson(tokens('new-access', 'new-refresh')));
          return (401, err('INVALID_REFRESH_TOKEN'));
        }
        return protected(o);
      });
      final dio = build(backend);

      final r = await dio.get<Map<String, dynamic>>('/v1/a');

      expect(r.data!['ok'], '/v1/a');
      expect(session.state, SessionStatus.active);
      expect(await store.refreshToken(), 'new-refresh');
    });

    test('a request started during a refresh waits and goes out with the '
        'new token', () async {
      // Made-up requests: /v1/a, b.
      final backend = FakeBackend(checkContract: false, (o) async {
        if (o.path == refreshPath) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          return (200, tokens('new-access', 'new-refresh'));
        }
        return protected(o);
      });
      final dio = build(backend);

      final first = dio.get<Object>('/v1/a');
      await Future<void>.delayed(const Duration(milliseconds: 30)); // refresh in flight
      await Future.wait([first, dio.get<Object>('/v1/b')]);

      final b = backend.requests.where((r) => r.path == '/v1/b').toList();
      expect(b, hasLength(1));
      expect(b.single.headers['Authorization'], 'Bearer new-access');
      expect(backend.count(refreshPath), 1);
    });
  });

  group('TECH-55: an answer from a session that is over', () {
    late Completer<void> wire;
    setUp(() => wire = Completer<void>());

    /// Lets the request reach the backend (secure storage reads are async).
    Future<void> sent(FakeBackend b, String path) async {
      while (b.count(path) == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
    }

    Future<void> signInB() => store
        .startSession(AuthTokensResponse.fromJson(tokens('b-access', 'b-refresh')));

    /// A's refresh answers with [answer] once [wire] completes.
    // Made-up requests: /v1/a, b.
    FakeBackend slowRefresh((int, Object) answer) => FakeBackend(checkContract: false, (o) async {
          if (o.path == refreshPath) {
            await wire.future;
            return answer;
          }
          return o.headers['Authorization'] == 'Bearer old-access'
              ? (401, err('UNAUTHORIZED'))
              : (200, {'ok': o.path});
        });

    test('refresh for A after A left: the store stays empty', () async {
      final backend = slowRefresh((200, tokens('new-access', 'new-refresh')));
      final request = build(backend).get<Object>('/v1/a');
      final failed = expectLater(request, throwsA(isA<DioException>()));
      await sent(backend, refreshPath);

      await session.signOutLocally();
      wire.complete();
      await failed;

      expect(await store.refreshToken(), isNull);
      expect(await store.accessToken(), isNull);
      expect(session.state, SessionStatus.active);
      expect(backend.count('/v1/a'), 1, reason: 'no retry');
    });

    for (final (name, answer) in [
      ('200', (200, tokens('new-access', 'new-refresh') as Object)),
      ('401', (401, err('INVALID_REFRESH_TOKEN') as Object)),
    ]) {
      test('refresh for A ($name) after B signed in: B\'s tokens stay, A\'s '
          'request is not repeated', () async {
        final backend = slowRefresh(answer);
        final dio = build(backend);
        final request = dio.patch<Object>('/v1/a');
        final failed = expectLater(request, throwsA(isA<DioException>()));
        await sent(backend, refreshPath);

        await session.signOutLocally();
        await signInB();
        // B does not wait for A's refresh.
        await dio.get<Object>('/v1/b').timeout(const Duration(seconds: 1));
        wire.complete();
        await failed;

        expect(await store.refreshToken(), 'b-refresh');
        expect(await store.accessToken(), 'b-access');
        expect(session.state, SessionStatus.active);
        expect(backend.count('/v1/a'), 1);
      });
    }

    for (final bIsIn in [true, false]) {
      test('A\'s 401 after ${bIsIn ? 'B signed in: not repeated with B\'s token' : 'A left: the session is not marked expired'}',
          () async {
        // Made-up requests: /v1/a.
        final backend = FakeBackend(checkContract: false, (o) async {
          await wire.future;
          return (401, err('UNAUTHORIZED'));
        });
        final request = build(backend).patch<Object>('/v1/a');
        final failed = expectLater(
            request,
            throwsA(isA<DioException>()
                .having((e) => e.response?.statusCode, 'status', 401)));
        await sent(backend, '/v1/a');

        await session.signOutLocally();
        if (bIsIn) await signInB();
        wire.complete();
        await failed;

        expect(backend.requests, hasLength(1), reason: 'no retry, no refresh');
        expect(session.state, SessionStatus.active);
        expect(await store.refreshToken(), bIsIn ? 'b-refresh' : null);
      });
    }

    test('A\'s request still waiting for a refresh is never sent with B\'s '
        'token', () async {
      final backend = slowRefresh((200, tokens('new-access', 'new-refresh')));
      final dio = build(backend);
      final first = expectLater(dio.get<Object>('/v1/a'), throwsA(isA<DioException>()));
      await sent(backend, refreshPath);
      final waiting =
          expectLater(dio.patch<Object>('/v1/w'), throwsA(isA<DioException>()));
      await Future<void>.delayed(const Duration(milliseconds: 10));

      await session.signOutLocally();
      await signInB();
      wire.complete();
      await Future.wait([first, waiting]);

      expect(backend.count('/v1/w'), 0);
    });

    test('A\'s data that arrives after A left does not reach the caller',
        () async {
      // Made-up requests: /v1/a.
      final backend = FakeBackend(checkContract: false, (o) async {
        await wire.future;
        return (200, {'client': 'A'});
      });
      final request = build(backend).get<Object>('/v1/a');
      final failed = expectLater(request, throwsA(isA<DioException>()));
      await sent(backend, '/v1/a');
      await session.signOutLocally();
      wire.complete();
      await failed;
    });
  });

  group('TECH-154 rule 9: requests made after the end of the session', () {
    // The bodies do not matter here.
    late FakeBackend backend;
    setUp(() => backend =
        FakeBackend(checkContract: false, (o) async => (200, {'ok': o.path})));

    for (final how in ['logout', 'expiry']) {
      test('$how: only those without data of the account are sent', () async {
        final dio = build(backend);
        await (how == 'logout' ? session.signOutLocally() : session.expire());

        await expectLater(
            dio.get<Object>('/v1/appointments'), throwsA(isA<DioException>()));
        await expectLater(
            dio.patch<Object>('/v1/me'), throwsA(isA<DioException>()));
        await dio.get<Object>('/v1/public/legal');
        await dio.post<Object>('/v1/auth/email/start');
        await dio.post<Object>('/v1/auth/email/verify');
        expect([for (final r in backend.requests) r.path], [
          '/v1/public/legal',
          '/v1/auth/email/start',
          '/v1/auth/email/verify',
        ]);

        await store.startSession(
            AuthTokensResponse.fromJson(tokens('b-access', 'b-refresh')));
        await dio.get<Object>('/v1/me');
        expect(backend.requests.last.headers['Authorization'], 'Bearer b-access');
      });
    }

    test('a logout that failed on the phone does not stop the requests',
        () async {
      session = SessionNotifier(store, _BrokenCache());
      await expectLater(session.signOutLocally(), throwsA(anything));
      await build(backend).get<Object>('/v1/me');
      expect(backend.count('/v1/me'), 1);
    });
  });

  test('sends Bearer and Accept-Language', () async {
    FlutterSecureStorage.setMockInitialValues(
        {SessionStore.accessTokenKey: 'new-access'});
    final backend = FakeBackend(protected);
    final dio = buildApiDio(
        store: store,
        onSessionExpired: session.expire,
        languageCode: () => 'ru',
        adapter: backend);

    await dio.get<Object>('/v1/me');

    expect(backend.requests.single.headers['Accept-Language'], 'ru');
    expect(backend.requests.single.headers['Authorization'], 'Bearer new-access');
  });

  group('build configuration (F-11, rule 3)', () {
    Dio config({required bool debug}) => buildApiDio(
        store: store,
        onSessionExpired: session.expire,
        debug: debug,
        mocks: true);

    test('release: no mock adapter, no logging interceptor', () {
      final dio = config(debug: false);
      expect(dio.httpClientAdapter, isNot(isA<MockAdapter>()));
      expect(dio.interceptors.whereType<SafeLogInterceptor>(), isEmpty);
      expect(dio.interceptors.whereType<LogInterceptor>(), isEmpty);
    });

    test('debug + USE_MOCKS: mock adapter and safe log (control)', () {
      final dio = config(debug: true);
      expect(dio.httpClientAdapter, isA<MockAdapter>());
      expect(dio.interceptors.whereType<SafeLogInterceptor>(), hasLength(1));
    });

    test('timeouts 10 s / 20 s', () {
      final o = config(debug: false).options;
      expect(o.connectTimeout, const Duration(seconds: 10));
      expect(o.receiveTimeout, const Duration(seconds: 20));
    });
  });
}
