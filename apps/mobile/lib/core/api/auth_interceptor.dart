import 'package:dio/dio.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/storage/session_store.dart';

/// Bearer + single-flight refresh (UI-20 rules 1, 5; release-1 §6.4 rule 4).
/// Never present a superseded refresh token: at most one refresh runs, and
/// the new pair is stored before the waiting requests are retried.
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

  Future<String?>? _refreshing;

  @override
  Future<void> onRequest(
      RequestOptions options, RequestInterceptorHandler handler) async {
    final token = await store.accessToken();
    if (token != null) options.headers['Authorization'] = 'Bearer $token';
    handler.next(options);
  }

  @override
  Future<void> onError(
      DioException err, ErrorInterceptorHandler handler) async {
    final res = err.response;
    final data = res?.data;
    final code = data is Map ? data['code'] : null;
    if (res?.statusCode != 401) return handler.next(err);

    // e.g. POST /v1/me/email/confirm with a dead refresh token (UI-30).
    if (code == 'INVALID_REFRESH_TOKEN') {
      await onSessionExpired();
      return handler.next(err);
    }
    if (code != 'UNAUTHORIZED') return handler.next(err);

    final req = err.requestOptions;
    if (req.extra[_retried] == true) {
      // 401 again with a fresh token: the session is gone (D-83/D-84).
      await onSessionExpired();
      return handler.next(err);
    }

    final sent = req.headers['Authorization'];
    final current = await store.accessToken();
    // Another request already refreshed while this one was in flight.
    final token = current != null && 'Bearer $current' != sent
        ? current
        : await (_refreshing ??= _refresh().whenComplete(() => _refreshing = null));
    if (token == null) return handler.next(err);

    req.extra[_retried] = true;
    try {
      handler.resolve(await dio.fetch(req));
    } on DioException catch (e) {
      handler.next(e);
    }
  }

  Future<String?> _refresh() async {
    final refreshToken = await store.refreshToken();
    if (refreshToken == null) {
      await onSessionExpired();
      return null;
    }
    try {
      final res = await refreshDio.post<Map<String, dynamic>>(
        refreshPath,
        data: {'refreshToken': refreshToken},
      );
      final tokens = AuthTokensResponse.fromJson(res.data!);
      await store.replaceTokens(tokens);
      return tokens.accessToken;
    } on DioException catch (e) {
      // 401 INVALID_REFRESH_TOKEN (reuse, old family D-83, expired) → sign in again.
      // Network/5xx: keep the session, the caller gets the original error.
      if (e.response?.statusCode == 401) await onSessionExpired();
      return null;
    } catch (_) {
      // Malformed 200 body or storage failure: keep the session, fail the request.
      return null;
    }
  }
}
