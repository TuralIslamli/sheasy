import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/locale_provider.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/storage/session_store.dart';

final sessionStoreProvider = Provider<SessionStore>((ref) => SessionStore());
final secureCacheProvider = Provider<SecureCache>((ref) => SecureCache());

enum SessionStatus { active, expired }

final sessionProvider =
    StateNotifierProvider<SessionNotifier, SessionStatus>((ref) =>
        SessionNotifier(
            ref.watch(sessionStoreProvider), ref.watch(secureCacheProvider)));

class SessionNotifier extends StateNotifier<SessionStatus> {
  SessionNotifier(this._store, this._cache) : super(SessionStatus.active);

  final SessionStore _store;
  final SecureCache _cache;

  /// `401 INVALID_REFRESH_TOKEN` or 401 after refresh: drop tokens and the
  /// encrypted cache; the app root opens Login with `session_expired`.
  Future<void> expire() async {
    await _clearLocal();
    state = SessionStatus.expired;
  }

  /// Logout, logout-all and account deletion (UI-30): drops tokens, device id
  /// and the encrypted cache, with no `session_expired` message. [forgetEmail]
  /// also removes the last email (deletion).
  Future<void> signOutLocally({bool forgetEmail = false}) async {
    await (forgetEmail ? _store.clearAll() : _store.clearSession());
    await _cache.wipe();
    state = SessionStatus.active;
  }

  Future<void> _clearLocal() async {
    await _store.clearTokens();
    await _cache.wipe();
  }

  /// After a successful sign-in (UI-21).
  void signedIn() => state = SessionStatus.active;
}

/// True after a request failed without any response; false after any response.
final offlineProvider = StateProvider<bool>((ref) => false);

final apiClientProvider = Provider<Dio>((ref) => buildApiDio(
      store: ref.watch(sessionStoreProvider),
      onSessionExpired: () => ref.read(sessionProvider.notifier).expire(),
      languageCode: () => ref.read(localeProvider).languageCode,
      onOffline: (v) => ref.read(offlineProvider.notifier).state = v,
    ));

final meProvider = FutureProvider<MeResponse>((ref) async {
  final res =
      await ref.watch(apiClientProvider).get<Map<String, dynamic>>('/v1/me');
  return MeResponse.fromJson(res.data!);
});
