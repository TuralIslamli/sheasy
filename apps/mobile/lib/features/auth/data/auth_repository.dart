import 'package:dio/dio.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/features/legal/legal_versions.dart';

/// Email-code sign-in endpoints (OpenAPI 0.5.0). Every failure is an [ApiError].
class AuthRepository {
  AuthRepository(this._dio);

  final Dio _dio;

  Future<LegalVersions> legalVersions() => _call(() async {
        final r = await _dio.get<Map<String, dynamic>>('/v1/public/legal');
        return LegalVersions.fromJson(r.data!);
      });

  Future<OtpChallengeResponse> startEmail(String email, String locale) =>
      _call(() async {
        final r = await _dio.post<Map<String, dynamic>>('/v1/auth/email/start',
            data: {'email': email, 'locale': locale});
        return OtpChallengeResponse.fromJson(r.data!);
      });

  Future<AuthSessionResponse> verifyEmail({
    required String challengeId,
    required String code,
    required String locale,
  }) =>
      _call(() async {
        final r =
            await _dio.post<Map<String, dynamic>>('/v1/auth/email/verify', data: {
          'challengeId': challengeId,
          'code': code,
          'locale': locale,
          // The bundled texts the master could read (FB-02 rule 10).
          'acceptedTermsVersion': kTermsVersion,
          'acceptedPrivacyPolicyVersion': kPrivacyPolicyVersion,
        });
        return AuthSessionResponse.fromJson(r.data!);
      });

  Future<T> _call<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on DioException catch (e) {
      throw ApiError.from(e);
    }
  }
}
