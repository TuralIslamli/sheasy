import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive/hive.dart';
import 'package:sheasy/core/storage/session_store.dart';

/// Encrypted Hive boxes for appointments, clients and day-off labels (D-48).
class SecureCache {
  SecureCache([this._storage = secureStorage]);

  final FlutterSecureStorage _storage;

  static const keyName = 'sheasy_cache_key';

  // shortcut: only the box named in specs so far; UI-27 (clients) and UI-31
  // (day-off labels) add their box names here so wipe() deletes them too.
  static const boxNames = {'appointments_cache'};

  /// Goes up with every [wipe]: what was asked for before it is not written.
  int get wipeRun => _wipeRun;
  int _wipeRun = 0;

  Future<Box<T>> open<T>(String name) async {
    assert(boxNames.contains(name), 'Register $name in SecureCache.boxNames');
    return Hive.openBox<T>(name, encryptionCipher: HiveAesCipher(await _key()));
  }

  Future<List<int>> _key() async {
    final stored = await _storage.read(key: keyName);
    if (stored != null) return base64Url.decode(stored);
    final key = Hive.generateSecureKey();
    await _storage.write(key: keyName, value: base64UrlEncode(key));
    return key;
  }

  /// Logout (UI-30), session expiry, account deletion.
  Future<void> wipe() async {
    _wipeRun++;
    for (final name in boxNames) {
      await Hive.deleteBoxFromDisk(name);
    }
    await _storage.delete(key: keyName);
  }
}
