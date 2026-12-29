import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/locale_provider.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/storage/session_store.dart';
import 'package:sheasy/features/settings/domain/account_providers.dart';

final sessionStoreProvider = Provider<SessionStore>((ref) => SessionStore());
final secureCacheProvider = Provider<SecureCache>((ref) => SecureCache());

enum SessionStatus { active, expired }

final sessionProvider =
    StateNotifierProvider<SessionNotifier, SessionStatus>((ref) =>
        SessionNotifier(
            ref.watch(sessionStoreProvider), ref.watch(secureCacheProvider),
            onOver: (v) => ref.read(sessionOverProvider.notifier).state = v));

class SessionNotifier extends StateNotifier<SessionStatus> {
  SessionNotifier(this._store, this._cache, {this.onOver})
      : super(SessionStatus.active);

  final SessionStore _store;
  final SecureCache _cache;
  final void Function(bool over)? onOver;

  /// `401 INVALID_REFRESH_TOKEN` or 401 after refresh: drop tokens and the
  /// encrypted cache; the app root opens Login with `session_expired`.
  /// Never throws: the failed request waits for it. What the phone could not
  /// delete is deleted by the next sign-in, before it stores any tokens.
  Future<void> expire() async {
    try {
      await _clearLocal(_store.clearTokens);
    } catch (_) {}
    state = SessionStatus.expired;
    onOver?.call(true);
  }

  /// Logout, logout-all and account deletion (UI-30): drops tokens, device id
  /// and the encrypted cache, with no `session_expired` message. [forgetEmail]
  /// also removes the last email (deletion).
  Future<void> signOutLocally({bool forgetEmail = false}) async {
    try {
      await _clearLocal(forgetEmail ? _store.clearAll : _store.clearSession);
    } catch (_) {
      _store.over = false; // not signed out: the button tries again
      rethrow;
    }
    state = SessionStatus.active;
    onOver?.call(true);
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
  void signedIn() {
    state = SessionStatus.active;
    onOver?.call(false);
  }
}

/// True from the end of a session, however it ended, to the next sign-in.
final sessionOverProvider = StateProvider<bool>((ref) => false);

/// Call in the build of a provider with data of the account: it is kept between
/// screens, but only while the session lasts. After it the data goes with the
/// last screen that shows it. Not by `invalidate`: that keeps the old value and
/// asks the server again (TECH-154).
void keepForSession(Ref<Object?> ref) {
  if (ref.read(sessionOverProvider)) return;
  final link = ref.keepAlive();
  ref.listen(sessionOverProvider, (_, over) {
    if (over) link.close();
  });
}

/// True after a request could not connect; false after any response. A timeout
/// waiting for the answer changes nothing.
final offlineProvider = StateProvider<bool>((ref) => false);

/// Goes up when the screens reload what failed: at once when the server answers
/// again, then at most every 10 s, together (TECH-111).
final backOnlineProvider =
    NotifierProvider<BackOnlineNotifier, int>(BackOnlineNotifier.new);

class BackOnlineNotifier extends Notifier<int> with WidgetsBindingObserver {
  static const pause = Duration(seconds: 10);
  Timer? _pause;

  /// The connection came back; the screens have not reloaded since.
  bool _due = false;

  @override
  int build() {
    ref.listen(offlineProvider, (was, offline) {
      if (was != true || offline) return;
      _due = true;
      _reload();
    });
    // What waited belongs to the account before.
    ref.listen(accountEpochProvider, (_, __) => _stop());
    WidgetsBinding.instance.addObserver(this);
    ref.onDispose(() => WidgetsBinding.instance.removeObserver(this));
    ref.onDispose(_stop);
    return 0;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _reload();

  void _reload() {
    final app = WidgetsBinding.instance.lifecycleState;
    final onScreen = app == null || app == AppLifecycleState.resumed;
    if (!_due || _pause != null || !onScreen || ref.read(offlineProvider)) return;
    // The screens of the account are still under the coming Sign-in.
    if (ref.read(sessionOverProvider)) return;
    _due = false;
    _pause = Timer(pause, () {
      _pause = null;
      _reload();
    });
    state++;
  }

  void _stop() {
    _pause?.cancel();
    _pause = null;
    _due = false;
  }
}

/// Call in `build`: runs [reload] when the server answers again after
/// [offlineProvider] was on, see [backOnlineProvider]. Reload only what failed:
/// a reload that cannot connect turns the flag on again.
void onBackOnline(WidgetRef ref, void Function() reload) =>
    ref.listen(backOnlineProvider, (_, __) => reload());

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

/// Every load also settles the language: nothing picked on this phone → the
/// account's one; another one picked → the server gets it, silently (TECH-178).
final meProvider = FutureProvider.autoDispose<MeResponse>((ref) async {
  keepForSession(ref);
  ref.watch(accountEpochProvider); // a new account reloads, `.when` shows loading
  final dio = ref.watch(apiClientProvider);
  // Read now: a sign-out before the answer disposes this provider.
  final language = ref.read(localeProvider.notifier);
  final account = ref.read(accountRepositoryProvider);
  final session = ref.read(sessionStoreProvider).session;
  var replaced = false; // by a newer load, whose answer may come first
  ref.onDispose(() => replaced = true);
  final me = await apiCall(() async {
    final res = await dio.get<Map<String, dynamic>>('/v1/me');
    return MeResponse.fromJson(res.data!);
  });
  if (replaced) return me;
  try {
    final chosen = await language.adoptAccountLocale(me.locale);
    if (chosen != null && chosen != me.locale) {
      account.setLocale(chosen, session: session).ignore();
    }
  } catch (_) {} // the profile is in, whatever happens to the language
  return me;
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
