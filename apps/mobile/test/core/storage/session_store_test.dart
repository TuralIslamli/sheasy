import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/storage/session_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/fake_backend.dart';

void main() {
  test('one secure-storage instance with F-10 options', () {
    expect(secureStorage.iOptions.toMap()['accessibility'],
        'first_unlock_this_device');
    expect(secureStorage.aOptions.toMap()['encryptedSharedPreferences'], 'true');
  });

  test('tokens exist only in secure storage, not in Hive or SharedPreferences',
      () async {
    SharedPreferences.setMockInitialValues({'sheasy_dark': true});
    FlutterSecureStorage.setMockInitialValues({
      SessionStore.accessTokenKey: 'old-access',
      SessionStore.refreshTokenKey: 'old-refresh',
    });
    final hiveDir = await Directory.systemTemp.createTemp('hive');
    Hive.init(hiveDir.path);
    final store = SessionStore();

    // A refresh plus a cached appointment: everything the app writes on disk.
    final dio = buildApiDio(
      store: store,
      onSessionExpired: () async {},
      adapter: FakeBackend((o) async => o.path == '/v1/auth/refresh'
          ? (200, tokens('secret-access-123', 'secret-refresh-456'))
          : o.headers['Authorization'] == 'Bearer secret-access-123'
              ? (200, {'ok': true})
              : (401, err('UNAUTHORIZED'))),
    );
    await dio.get<Object>('/v1/me');
    final box = await SecureCache().open<String>('appointments_cache');
    await box.put('a', 'Aysel');
    await Hive.close();

    final all = await secureStorage.readAll();
    expect(all[SessionStore.accessTokenKey], 'secret-access-123');
    expect(all[SessionStore.refreshTokenKey], 'secret-refresh-456');

    final prefs = await SharedPreferences.getInstance();
    for (final k in prefs.getKeys()) {
      final v = '${prefs.get(k)}';
      expect(v.contains('secret'), isFalse, reason: 'SharedPreferences $k');
    }

    for (final f in hiveDir.listSync(recursive: true).whereType<File>()) {
      final text = latin1.decode(f.readAsBytesSync());
      expect(text.contains('secret-access-123'), isFalse, reason: f.path);
      expect(text.contains('secret-refresh-456'), isFalse, reason: f.path);
    }
    await hiveDir.delete(recursive: true);
  });

  test('replaceTokens / clearTokens keep device id and last email', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final store = SessionStore();
    await store.saveDeviceId('d1');
    await store.saveLastEmail('aynur@gmail.com');
    await store.clearTokens();
    expect(await store.deviceId(), 'd1');
    expect(await store.lastEmail(), 'aynur@gmail.com');
  });

  group('fresh install wipes a Keychain left from a deleted app', () {
    setUp(() => FlutterSecureStorage.setMockInitialValues({
          SessionStore.refreshTokenKey: 'left-over',
          SecureCache.keyName: 'old-key',
        }));

    test('no flag → secure storage cleared, flag set', () async {
      SharedPreferences.setMockInitialValues({});
      await clearSecureStorageOnFreshInstall();
      expect(await secureStorage.readAll(), isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(installedFlagKey), isTrue);
    });

    test('flag present → tokens kept', () async {
      SharedPreferences.setMockInitialValues({installedFlagKey: true});
      await clearSecureStorageOnFreshInstall();
      expect(await SessionStore().refreshToken(), 'left-over');
    });
  });
}
