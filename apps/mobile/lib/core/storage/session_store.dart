import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

const installedFlagKey = 'sheasy_installed';

/// The iOS Keychain survives app deletion; SharedPreferences does not.
/// No flag → first launch after (re)install → drop old tokens and cache key.
Future<void> clearSecureStorageOnFreshInstall(
    [FlutterSecureStorage storage = secureStorage]) async {
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool(installedFlagKey) == true) return;
  await storage.deleteAll();
  await prefs.setBool(installedFlagKey, true);
}

/// Tokens, device id and last email. Nothing token-like goes to Hive or
/// SharedPreferences.
class SessionStore {
  SessionStore([this._storage = secureStorage]);

  final FlutterSecureStorage _storage;

  static const accessTokenKey = 'sheasy_access_token';
  static const refreshTokenKey = 'sheasy_refresh_token';
  static const deviceIdKey = 'sheasy_device_id';
  static const lastEmailKey = 'sheasy_last_email';

  /// Number of the session on this phone: grows on sign-in, logout and expiry,
  /// not on a token refresh. A request remembers it, so an answer that arrives
  /// in another session is not applied to it (TECH-55).
  int get session => _session;
  int _session = 0;

  /// The last session has ended and nobody has signed in since: the API client
  /// sends no requests for the data of the account (TECH-154).
  bool over = false;

  Future<String?> accessToken() => _storage.read(key: accessTokenKey);
  Future<String?> refreshToken() => _storage.read(key: refreshTokenKey);

  /// After sign-in: these tokens start a new session.
  Future<void> startSession(AuthTokensResponse tokens) {
    _session++;
    over = false;
    return replaceTokens(tokens);
  }

  /// New tokens of the same session: refresh and email change (UI-30). Writes
  /// nothing more once [ifSession] (by default the current one) is over.
  Future<void> replaceTokens(AuthTokensResponse tokens, {int? ifSession}) async {
    final session = ifSession ?? _session;
    if (session != _session) return;
    await _storage.write(key: refreshTokenKey, value: tokens.refreshToken);
    if (session != _session) return; // ended during the first write
    await _storage.write(key: accessTokenKey, value: tokens.accessToken);
  }

  // `Future.wait` in the three clear methods: a key that cannot be deleted
  // does not keep the others; the error is thrown after all of them.

  /// Keeps device id and last email (pre-fill on the next sign-in, D-56).
  Future<void> clearTokens() async {
    _session++;
    over = true;
    await Future.wait([
      _storage.delete(key: accessTokenKey),
      _storage.delete(key: refreshTokenKey),
    ]);
  }

  /// Logout and logout-all (UI-30): tokens and device id go, the last email
  /// stays for pre-fill.
  Future<void> clearSession() async {
    await Future.wait([clearTokens(), _storage.delete(key: deviceIdKey)]);
  }

  /// Account deletion (UI-30): nothing of the account stays on the phone.
  Future<void> clearAll() async {
    await Future.wait([clearSession(), _storage.delete(key: lastEmailKey)]);
  }

  Future<String?> deviceId() => _storage.read(key: deviceIdKey);
  Future<void> saveDeviceId(String id) =>
      _storage.write(key: deviceIdKey, value: id);

  Future<String?> lastEmail() => _storage.read(key: lastEmailKey);
  Future<void> saveLastEmail(String email) =>
      _storage.write(key: lastEmailKey, value: email);
}
