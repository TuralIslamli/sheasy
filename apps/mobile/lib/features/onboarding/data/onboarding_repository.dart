import 'package:dio/dio.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart';

/// `PATCH /v1/me/profile`, `PUT /v1/me/working-hours` (OpenAPI 0.5.0).
class OnboardingRepository {
  OnboardingRepository(this._dio);

  final Dio _dio;

  Future<MeResponse> updateProfile(Map<String, Object> body) async {
    try {
      final r = await _dio.patch<Map<String, dynamic>>('/v1/me/profile', data: body);
      return MeResponse.fromJson(r.data!);
    } on DioException catch (e) {
      throw ApiError.from(e);
    }
  }

  /// [days]: `WorkingDay` objects; weekdays left out are non-working.
  Future<void> replaceWorkingHours(List<Map<String, Object>> days) async {
    try {
      await _dio.put<Object>('/v1/me/working-hours', data: {'days': days});
    } on DioException catch (e) {
      throw ApiError.from(e);
    }
  }
}
