import 'package:dio/dio.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart';

/// `PATCH /v1/me/profile`, `PUT /v1/me/working-hours` (OpenAPI 0.5.0).
class OnboardingRepository {
  OnboardingRepository(this._dio);

  final Dio _dio;

  Future<MeResponse> updateProfile(Map<String, Object> body) async {
    return apiCall(() async {
      final r = await _dio.patch<Map<String, dynamic>>('/v1/me/profile', data: body);
      return MeResponse.fromJson(r.data!);
    });
  }

  /// [days]: `WorkingDay` objects; weekdays left out are non-working.
  Future<void> replaceWorkingHours(List<Map<String, Object>> days) async {
    return apiCall(() async {
      await _dio.put<Object>('/v1/me/working-hours', data: {'days': days});
    });
  }
}
