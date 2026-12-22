import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/storage/session_store.dart';

/// The Keychain / Keystore refuses to delete the access token.
class _StuckStorage extends FlutterSecureStorage {
  const _StuckStorage();
  @override
  Future<void> delete({
    required String key,
    IOSOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    MacOsOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    if (key == SessionStore.accessTokenKey) throw PlatformException(code: 'stuck');
    await super.delete(key: key);
  }
}

class _BrokenCache extends SecureCache {
  @override
  Future<void> wipe() async => throw HiveError('disk');
}

void main() {
  late Directory dir;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    dir = await Directory.systemTemp.createTemp('hive');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('appointments_cache file does not contain the client name in plain text',
      () async {
    final box = await SecureCache().open<String>('appointments_cache');
    await box.put('a1', 'Aysel');
    expect(box.get('a1'), 'Aysel');
    await box.close();

    final bytes = File('${dir.path}/appointments_cache.hive').readAsBytesSync();
    expect(bytes, isNotEmpty);
    expect(latin1.decode(bytes).contains('Aysel'), isFalse);
    expect(utf8.decode(bytes, allowMalformed: true).contains('Aysel'), isFalse);
  });

  test('the key is 256-bit, kept in secure storage and reused', () async {
    await SecureCache().open<String>('appointments_cache');
    final stored = await secureStorage.read(key: SecureCache.keyName);
    expect(base64Url.decode(stored!), hasLength(32));
    await Hive.close();

    final box = await SecureCache().open<String>('appointments_cache');
    expect(await secureStorage.read(key: SecureCache.keyName), stored);
    expect(box.isOpen, isTrue);
  });

  test('wipe() deletes the boxes from disk and the key', () async {
    final box = await SecureCache().open<String>('appointments_cache');
    await box.put('a1', 'Aysel');

    await SecureCache().wipe();

    expect(File('${dir.path}/appointments_cache.hive').existsSync(), isFalse);
    expect(await secureStorage.read(key: SecureCache.keyName), isNull);
  });

  test('a value written with the real key cannot be read with a wrong one '
      '(UI-25 AC)', () async {
    final box = await SecureCache().open<String>('appointments_cache');
    await box.put('a1', 'Aysel');
    await box.close();
    await Hive.close();

    // Reopening with a different cipher cannot recover the original value:
    // Hive either throws or yields something other than the plaintext.
    final wrongKey = List<int>.filled(32, 7);
    String? recovered;
    try {
      final wrong = await Hive.openBox<String>('appointments_cache',
          encryptionCipher: HiveAesCipher(wrongKey));
      recovered = wrong.get('a1');
    } catch (_) {
      recovered = null;
    }
    expect(recovered, isNot('Aysel'));
  });

  test('logout: the real cache is left empty (UI-30)', () async {
    final box = await SecureCache().open<String>('appointments_cache');
    await box.put('a1', 'Aysel');
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await container.read(sessionProvider.notifier).signOutLocally();

    expect(dir.listSync(), isEmpty);
    expect(await secureStorage.read(key: SecureCache.keyName), isNull);
  });

  // TECH-65 (Leyla, N-2): one failed cleanup does not cancel the other.
  for (final (name, run) in <(String, Future<void> Function(SessionNotifier))>[
    ('expire', (s) => s.expire()),
    ('logout', (s) => expectLater(s.signOutLocally(), throwsA(anything))),
    (
      'account deletion',
      (s) => expectLater(s.signOutLocally(forgetEmail: true), throwsA(anything))
    ),
  ]) {
    group('$name:', () {
      setUp(() => FlutterSecureStorage.setMockInitialValues({
            SessionStore.accessTokenKey: 'a',
            SessionStore.refreshTokenKey: 'r',
            SessionStore.lastEmailKey: 'aynur@gmail.com',
          }));

      test('secure storage fails → the cache and the refresh token still go',
          () async {
        final box = await SecureCache().open<String>('appointments_cache');
        await box.put('a1', 'Aysel');

        await run(SessionNotifier(SessionStore(const _StuckStorage()), SecureCache()));

        expect(dir.listSync(), isEmpty);
        // Without it the next start opens Sign-in, not the old account.
        expect(await SessionStore().refreshToken(), isNull);
        if (name == 'account deletion') {
          expect(await SessionStore().lastEmail(), isNull);
        }
      });

      test('the cache wipe fails → the tokens still go', () async {
        await run(SessionNotifier(SessionStore(), _BrokenCache()));
        expect(await SessionStore().accessToken(), isNull);
        expect(await SessionStore().refreshToken(), isNull);
      });
    });
  }
}
