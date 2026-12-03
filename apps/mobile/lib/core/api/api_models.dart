// DTOs from specs/api.openapi.yaml 0.5.0 used by the client layer (UI-20).
// Feature tasks add their schemas here. Enums are kept as String so a new
// server value never breaks parsing. Money is a String ("30.50"), never double.
import 'package:freezed_annotation/freezed_annotation.dart';

part 'api_models.freezed.dart';
part 'api_models.g.dart';

@freezed
class AuthTokensResponse with _$AuthTokensResponse {
  const factory AuthTokensResponse({
    required String accessToken,
    required String refreshToken,
    required String tokenType,
    required int expiresInSeconds,
    required int refreshExpiresInSeconds,
  }) = _AuthTokensResponse;

  factory AuthTokensResponse.fromJson(Map<String, dynamic> json) =>
      _$AuthTokensResponseFromJson(json);
}

@freezed
class MeResponse with _$MeResponse {
  const factory MeResponse({
    required String id,
    required String email,
    required bool emailIsPrivateRelay,
    required List<String> signInMethods,
    required String locale,
    required String subscriptionTier,
    required DateTime createdAt,
    required MasterProfile profile,
    required BookingReadiness bookingReadiness,
  }) = _MeResponse;

  factory MeResponse.fromJson(Map<String, dynamic> json) =>
      _$MeResponseFromJson(json);
}

@freezed
class MasterProfile with _$MasterProfile {
  const factory MasterProfile({
    String? displayName,
    String? contactPhone,
    required List<String> sectors,
    required String slug,
    required bool slugCustomized,
    required String publicUrl,
    required String timezone,
    required bool bookingEnabled,
    required int bufferMinutes,
    DateTime? onboardingCompletedAt,
  }) = _MasterProfile;

  factory MasterProfile.fromJson(Map<String, dynamic> json) =>
      _$MasterProfileFromJson(json);
}

@freezed
class BookingReadiness with _$BookingReadiness {
  const factory BookingReadiness({
    required bool ready,
    required List<String> missing,
  }) = _BookingReadiness;

  factory BookingReadiness.fromJson(Map<String, dynamic> json) =>
      _$BookingReadinessFromJson(json);
}

@freezed
class Service with _$Service {
  const factory Service({
    required String id,
    required String name,
    required int durationMinutes,
    required String priceAmount,
    required String currency,
    required bool isActive,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) = _Service;

  factory Service.fromJson(Map<String, dynamic> json) =>
      _$ServiceFromJson(json);
}
