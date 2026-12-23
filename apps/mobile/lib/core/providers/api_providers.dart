import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/api/api_error.dart';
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
  /// Never throws: the failed request waits for it. What the phone could not
  /// delete is deleted by the next sign-in, before it stores any tokens.
  Future<void> expire() async {
    try {
      await _clearLocal(_store.clearTokens);
    } catch (_) {}
    state = SessionStatus.expired;
  }

  /// Logout, logout-all and account deletion (UI-30): drops tokens, device id
  /// and the encrypted cache, with no `session_expired` message. [forgetEmail]
  /// also removes the last email (deletion).
  Future<void> signOutLocally({bool forgetEmail = false}) async {
    await _clearLocal(forgetEmail ? _store.clearAll : _store.clearSession);
    state = SessionStatus.active;
  }

  /// The cache goes even if secure storage fails (TECH-65); the error is
  /// still thrown.
  Future<void> _clearLocal(Future<void> Function() clearStore) async {
    try {
      await clearStore();
    } finally {
      await _cache.wipe();
    }
  }

  /// After a successful sign-in (UI-21).
  void signedIn() => state = SessionStatus.active;
}

/// True after a request could not connect; false after any response. A timeout
/// waiting for the answer changes nothing.
final offlineProvider = StateProvider<bool>((ref) => false);

/// Call in `build`: runs [reload] when the server answers again after
/// [offlineProvider] was on. Reload only what failed: a reload that cannot
/// connect turns the flag on again.
void onBackOnline(WidgetRef ref, void Function() reload) =>
    ref.listen(offlineProvider, (was, offline) {
      if (was == true && !offline) reload();
    });

final apiClientProvider = Provider<Dio>((ref) => buildApiDio(
      store: ref.watch(sessionStoreProvider),
      onSessionExpired: () => ref.read(sessionProvider.notifier).expire(),
      languageCode: () => ref.read(localeProvider).languageCode,
      onOffline: (v) => ref.read(offlineProvider.notifier).state = v,
    ));

/// Bumped by every sign-in: what [meProvider] held before belongs to the
/// account that was signed in then.
final accountEpochProvider = StateProvider<int>((ref) => 0);

/// How long the start and the sign-in wait for `/v1/me` before they open Home
/// without it; `MainShell` finishes the job when the answer comes (TECH-60).
const meLimit = Duration(seconds: 4);

final meProvider = FutureProvider<MeResponse>((ref) async {
  ref.watch(accountEpochProvider); // a new account reloads, `.when` shows loading
  final dio = ref.watch(apiClientProvider);
  return apiCall(() async {
    final res = await dio.get<Map<String, dynamic>>('/v1/me');
    return MeResponse.fromJson(res.data!);
  });
});

/// `/v1/me` of the account signed in now, or null until it has loaded. Screens
/// read this, not `meProvider.valueOrNull`: Riverpod keeps the previous value
/// while reloading and after an error, which after a sign-in can be the
/// previous account's (Leyla, PR #202). Within one account it keeps the last
/// loaded value while `/v1/me` reloads or fails.
final currentMeProvider = Provider.autoDispose<MeResponse?>((ref) {
  ref.watch(accountEpochProvider); // every sign-in starts empty
  MeResponse? loaded(AsyncValue<MeResponse> me) =>
      me is AsyncData<MeResponse> && !me.isLoading ? me.value : null;
  ref.listen(meProvider, (_, next) {
    final me = loaded(next);
    if (me != null) ref.state = me;
  });
  return loaded(ref.read(meProvider));
});
