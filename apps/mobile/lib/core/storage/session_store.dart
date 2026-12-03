import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sheasy/core/api/api_models.dart';

/// The one secure-storage instance of the app (F-10, release-1 §6.4 rule 7).
/// iOS: readable after first unlock (background push refresh), never in
/// backups or on a new phone. Android: EncryptedSharedPreferences
/// (flutter_secure_storage 9.2.4 `AndroidOptions.encryptedSharedPreferences`).
const secureStorage = FlutterSecureStorage(
  iOptions: IOSOptions(
    accessibility: KeychainAccessibility.first_unlock_this_device,
  ),
  aOptions: AndroidOptions(encryptedSharedPreferences: true),
);

/// Tokens, device id and last email. Nothing token-like goes to Hive or
/// SharedPreferences.
class SessionStore {
  SessionStore([this._storage = secureStorage]);

  final FlutterSecureStorage _storage;

  static const accessTokenKey = 'sheasy_access_token';
  static const refreshTokenKey = 'sheasy_refresh_token';
  static const deviceIdKey = 'sheasy_device_id';
  static const lastEmailKey = 'sheasy_last_email';

  Future<String?> accessToken() => _storage.read(key: accessTokenKey);
  Future<String?> refreshToken() => _storage.read(key: refreshTokenKey);

  /// Used after sign-in, refresh and email change (UI-30).
  Future<void> replaceTokens(AuthTokensResponse tokens) async {
    await _storage.write(key: refreshTokenKey, value: tokens.refreshToken);
    await _storage.write(key: accessTokenKey, value: tokens.accessToken);
  }

  /// Keeps device id and last email (pre-fill on the next sign-in, D-56).
  Future<void> clearTokens() async {
    await _storage.delete(key: accessTokenKey);
    await _storage.delete(key: refreshTokenKey);
  }

  Future<String?> deviceId() => _storage.read(key: deviceIdKey);
  Future<void> saveDeviceId(String id) =>
      _storage.write(key: deviceIdKey, value: id);

  Future<String?> lastEmail() => _storage.read(key: lastEmailKey);
  Future<void> saveLastEmail(String email) =>
      _storage.write(key: lastEmailKey, value: email);
}
