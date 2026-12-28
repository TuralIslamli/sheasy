import 'package:dio/dio.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/storage/session_store.dart';

/// Bearer + single-flight refresh (UI-20 rules 1, 5; release-1 §6.4 rule 4).
/// Never present a superseded refresh token: at most one refresh runs, and
/// the new pair is stored before the waiting requests are retried.
///
/// A request belongs to the session it was made in ([SessionStore.session]).
/// Once that session is over, its answer is dropped: no tokens stored, no
/// retry, no «session expired», no data for the caller (TECH-55).
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required this.store,
    required this.dio,
    required this.refreshDio,
    required this.onSessionExpired,
  });

  final SessionStore store;
  final Dio dio;

  /// Same base URL and adapter as [dio], without this interceptor.
  final Dio refreshDio;
  final Future<void> Function() onSessionExpired;

  static const refreshPath = '/v1/auth/refresh';
  static const _retried = 'auth_retried';

  /// `extra`: the session of the request, [SessionStore.session]. Set by the
  /// caller for a write that must not go out in a later one (BOOK-04 rule 29).
  static const sessionOfRequest = 'auth_session';

  /// `extra` flag: the JSON body carries `refreshToken` (logout, email
  /// confirm). It is filled with the stored token when the request is sent,
  /// also on the retry after a refresh, so the server never gets a rotated
  /// one (UI-30, D-84).
  static const refreshTokenInBody = 'auth_refresh_token_in_body';

  /// `extra` flag: a dead session on this request does not start the
  /// «session expired» flow (logout: the app is leaving anyway).
  static const silentExpiry = 'auth_silent_expiry';

  /// Sign-in, sign-out and what everybody may read: sent without a session too.
  static const _withoutSession = ['/v1/auth/', '/v1/public/'];

  /// The refresh in flight, by session: the next master must not wait for or
  /// share the previous one's.
  final _refreshing = <int, Future<String?>>{};

  @override
  Future<void> onRequest(
      RequestOptions options, RequestInterceptorHandler handler) async {
    // `??=`: the retry after a refresh keeps the session of the first try.
    final int session = options.extra[sessionOfRequest] ??= store.session;
    // A refresh in flight rotates the pair: wait for it, so this request
    // goes out with the new tokens.
    await _refreshing[session];
    if (options.extra[refreshTokenInBody] == true && options.data is Map) {
      options.data = {
        ...(options.data as Map),
        'refreshToken': await store.refreshToken(),
      };
    }
    final token = await store.accessToken();
    // The token read above may already be the next master's.
    if (session != store.session) return handler.reject(_sessionOver(options));
    // Made after the end of the session, e.g. by an action that ended later.
    if (store.over && !_withoutSession.any(options.path.startsWith)) {
      return handler.reject(_sessionOver(options));
    }
    if (token != null) options.headers['Authorization'] = 'Bearer $token';
    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    final req = response.requestOptions;
    // Requests without a token (sign-in, legal versions) hold nobody's data.
    if (req.headers['Authorization'] != null &&
        req.extra[sessionOfRequest] != store.session) {
      return handler.reject(_sessionOver(req));
    }
    handler.next(response);
  }

  DioException _sessionOver(RequestOptions o) => DioException(
      requestOptions: o,
      type: DioExceptionType.cancel,
      message: 'The session of this request is over');

  @override
  Future<void> onError(
      DioException err, ErrorInterceptorHandler handler) async {
    final res = err.response;
    final data = res?.data;
    final code = data is Map ? data['code'] : null;
    if (res?.statusCode != 401) return handler.next(err);

    final req = err.requestOptions;
    final session = req.extra[sessionOfRequest] as int?;
    if (session == null || session != store.session) return handler.next(err);
    final silent = req.extra[silentExpiry] == true;
    Future<void> expire() async {
      if (!silent && session == store.session) await onSessionExpired();
    }

    // e.g. POST /v1/me/email/confirm with a dead refresh token (UI-30).
    if (code == 'INVALID_REFRESH_TOKEN') {
      await expire();
      return handler.next(err);
    }
    if (code != 'UNAUTHORIZED') return handler.next(err);

    if (req.extra[_retried] == true) {
      // 401 again with a fresh token: the session is gone (D-83/D-84).
      await expire();
      return handler.next(err);
    }

    final sent = req.headers['Authorization'];
    final current = await store.accessToken();
    // Another request already refreshed while this one was in flight.
    final token = current != null && 'Bearer $current' != sent
        ? current
        : await (_refreshing[session] ??=
            _refresh(session, expire).whenComplete(() {
            _refreshing.remove(session);
          }));
    if (token == null || session != store.session) return handler.next(err);

    req.extra[_retried] = true;
    try {
      handler.resolve(await dio.fetch(req));
    } on DioException catch (e) {
      handler.next(e);
    }
  }

  Future<String?> _refresh(int session, Future<void> Function() expire) async {
    final refreshToken = await store.refreshToken();
    if (refreshToken == null) {
      await expire();
      return null;
    }
    try {
      final res = await refreshDio.post<Map<String, dynamic>>(
        refreshPath,
        data: {'refreshToken': refreshToken},
      );
      final tokens = AuthTokensResponse.fromJson(res.data!);
      await store.replaceTokens(tokens, ifSession: session);
      return tokens.accessToken;
    } on DioException catch (e) {
      // 401 INVALID_REFRESH_TOKEN (reuse, old family D-83, expired) → sign in again.
      // Network/5xx: keep the session, the caller gets the original error.
      if (e.response?.statusCode == 401) {
        // The pair was replaced meanwhile (email confirm, D-84): use it.
        if (await store.refreshToken() != refreshToken) return store.accessToken();
        await expire();
      }
      return null;
    } catch (_) {
      // Malformed 200 body or storage failure: keep the session, fail the request.
      return null;
    }
  }
}
