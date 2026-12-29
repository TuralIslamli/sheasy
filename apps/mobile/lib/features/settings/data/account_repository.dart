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
  Future<void> logout(String refreshToken, String? deviceId) => apiCall(() =>
      _dio.post<Object>('/v1/auth/logout',
          data: {'refreshToken': refreshToken, 'deviceId': deviceId},
          options: Options(extra: {
            AuthInterceptor.refreshTokenInBody: true,
            AuthInterceptor.silentExpiry: true,
          })));

  Future<void> logoutAll() =>
      apiCall(() => _dio.post<Object>('/v1/auth/logout-all'));

  ({String locale, int session})? _language;

  /// One request at a time (TECH-114): a language chosen meanwhile is sent
  /// after the answer, the last one only. [session] is the one it was chosen
  /// in: what waited does not go out after it is over (Leyla, Н-14).
  Future<void> setLocale(String locale, {required int session}) async {
    final sending = _language != null;
    _language = (locale: locale, session: session);
    if (sending) return;
    try {
      for (({String locale, int session})? sent; sent != _language;) {
        final next = sent = _language!;
        try {
          await apiCall(() => _dio.patch<Object>('/v1/me',
              data: {'locale': next.locale},
              options: Options(
                  extra: {AuthInterceptor.sessionOfRequest: next.session})));
        } on ApiError catch (_) {
          if (sent == _language) rethrow;
        }
      }
    } finally {
      _language = null;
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
      apiCall(() async {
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

  Future<void> deleteAccount(String challengeId, String code) => apiCall(() =>
      _dio.delete<Object>('/v1/me',
          data: {'challengeId': challengeId, 'code': code}));

  Future<OtpChallengeResponse> _challenge(String path, Map<String, Object?> body) =>
      apiCall(() async {
        final r = await _dio.post<Map<String, dynamic>>(path, data: body);
        return OtpChallengeResponse.fromJson(r.data!);
      });
}
