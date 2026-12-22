import 'package:dio/dio.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart';

/// Endpoints for UI-28: booking settings and slug management.
/// Data spec: `specs/api.openapi.yaml` — `PATCH /v1/me/profile`,
/// `PUT /v1/me/profile/slug`, `GET /v1/me/profile/slug-availability`.
class OnlineBookingRepository {
  OnlineBookingRepository(this._dio);

  final Dio _dio;

  Future<MeResponse> updateBookingSettings({
    bool? bookingEnabled,
    int? bufferMinutes,
  }) async {
    final body = <String, Object>{};
    if (bookingEnabled != null) body['bookingEnabled'] = bookingEnabled;
    if (bufferMinutes != null) body['bufferMinutes'] = bufferMinutes;
    try {
      final r =
          await _dio.patch<Map<String, dynamic>>('/v1/me/profile', data: body);
      return MeResponse.fromJson(r.data!);
    } on DioException catch (e) {
      throw ApiError.from(e);
    }
  }

  /// Updates editable profile fields (name, contact phone). Empty string clears
  /// a field (API: null or empty; `address` goes as null). Sends only the keys
  /// provided.
  Future<MeResponse> updateProfile({
    String? displayName,
    String? contactPhone,
    String? address,
    String? addressVisibility,
    List<String>? sectors,
  }) async {
    final body = <String, Object?>{};
    if (displayName != null) body['displayName'] = displayName;
    if (contactPhone != null) body['contactPhone'] = contactPhone;
    if (address != null) body['address'] = address.isEmpty ? null : address;
    if (addressVisibility != null) {
      body['addressVisibility'] = addressVisibility;
    }
    if (sectors != null) body['sectors'] = sectors;
    try {
      final r =
          await _dio.patch<Map<String, dynamic>>('/v1/me/profile', data: body);
      return MeResponse.fromJson(r.data!);
    } on DioException catch (e) {
      throw ApiError.from(e);
    }
  }

  Future<SlugAvailabilityResult> checkSlugAvailability(String value) async {
    try {
      final r = await _dio.get<Map<String, dynamic>>(
        '/v1/me/profile/slug-availability',
        queryParameters: {'value': value},
      );
      final data = r.data!;
      return SlugAvailabilityResult(
        available: data['available'] as bool? ?? false,
        reason: data['reason'] as String?,
      );
    } on DioException catch (e) {
      throw ApiError.from(e);
    }
  }

  Future<void> updateSlug(String slug) async {
    try {
      await _dio.put<Object>('/v1/me/profile/slug', data: {'slug': slug});
    } on DioException catch (e) {
      throw ApiError.from(e);
    }
  }
}

class SlugAvailabilityResult {
  const SlugAvailabilityResult({required this.available, this.reason});

  final bool available;

  /// null when available; 'invalid' | 'reserved' | 'taken' otherwise.
  final String? reason;
}
