import 'package:dio/dio.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/api/auth_interceptor.dart';

/// Account endpoints of UI-30 (OpenAPI 0.5.0): logout, logout-all, language,
/// email change (3 steps) and account deletion. Codes, challenge ids and
/// refresh tokens are only sent, never logged. Every failure is an [ApiError].
class AccountRepository {
  AccountRepository(this._dio);

  final Dio _dio;

  /// The interceptor puts the current refresh token into the body (also on
  /// a retry after a refresh) and never starts «session expired» here.
  Future<void> logout(String refreshToken, String? deviceId) => _call(() =>
      _dio.post<Object>('/v1/auth/logout',
          data: {'refreshToken': refreshToken, 'deviceId': deviceId},
          options: Options(extra: {
            AuthInterceptor.refreshTokenInBody: true,
            AuthInterceptor.silentExpiry: true,
          })));

  Future<void> logoutAll() =>
      _call(() => _dio.post<Object>('/v1/auth/logout-all'));

  String? _locale;

  /// One request at a time (TECH-114): a language chosen meanwhile is sent
  /// after the answer, the last one only.
  Future<void> setLocale(String locale) async {
    final sending = _locale != null;
    _locale = locale;
    if (sending) return;
    try {
      for (String? sent; sent != _locale;) {
        sent = _locale;
        try {
          await _call(() => _dio.patch<Object>('/v1/me', data: {'locale': sent}));
        } on ApiError catch (_) {
          if (sent == _locale) rethrow;
        }
      }
    } finally {
      _locale = null;
    }
  }

  Future<OtpChallengeResponse> startEmailChange(String newEmail, String locale) =>
      _challenge('/v1/me/email/change', {'newEmail': newEmail, 'locale': locale});

  Future<OtpChallengeResponse> verifyCurrent(String challengeId, String code) =>
      _challenge('/v1/me/email/verify-current',
          {'challengeId': challengeId, 'code': code});

  Future<OtpChallengeResponse> resendNew(String challengeId) =>
      _challenge('/v1/me/email/resend-new', {'challengeId': challengeId});

  Future<({MeResponse me, AuthTokensResponse tokens})> confirmEmailChange({
    required String challengeId,
    required String code,
    required String refreshToken,
    String? deviceId,
  }) =>
      _call(() async {
        // `refreshToken` must be the active one: a refresh just before or
        // during this call would make the sent token stale (D-84).
        final r = await _dio.post<Map<String, dynamic>>('/v1/me/email/confirm',
            data: {
              'challengeId': challengeId,
              'code': code,
              'refreshToken': refreshToken,
              'deviceId': deviceId,
            },
            options: Options(extra: {AuthInterceptor.refreshTokenInBody: true}));
        return (
          me: MeResponse.fromJson(r.data!['me'] as Map<String, dynamic>),
          tokens: AuthTokensResponse.fromJson(
              r.data!['tokens'] as Map<String, dynamic>),
        );
      });

  Future<OtpChallengeResponse> requestDeletionCode(String locale) =>
      _challenge('/v1/me/deletion-code', {'locale': locale});

  Future<void> deleteAccount(String challengeId, String code) => _call(() =>
      _dio.delete<Object>('/v1/me',
          data: {'challengeId': challengeId, 'code': code}));

  Future<OtpChallengeResponse> _challenge(String path, Map<String, Object?> body) =>
      _call(() async {
        final r = await _dio.post<Map<String, dynamic>>(path, data: body);
        return OtpChallengeResponse.fromJson(r.data!);
      });

  Future<T> _call<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on DioException catch (e) {
      throw ApiError.from(e);
    }
  }
}
