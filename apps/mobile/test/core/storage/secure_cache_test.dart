import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/storage/session_store.dart';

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
}
