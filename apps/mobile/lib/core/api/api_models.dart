// DTOs from specs/api.openapi.yaml 0.5.0 used by the client layer (UI-20).
// Feature tasks add their schemas here. Enums are kept as String so a new
// server value never breaks parsing. Money is a String ("30.50"), never double.
import 'package:freezed_annotation/freezed_annotation.dart';

part 'api_models.freezed.dart';
part 'api_models.g.dart';

@freezed
class AuthTokensResponse with _$AuthTokensResponse {
  const AuthTokensResponse._();

  const factory AuthTokensResponse({
    required String accessToken,
    required String refreshToken,
    required String tokenType,
    required int expiresInSeconds,
    required int refreshExpiresInSeconds,
  }) = _AuthTokensResponse;

  factory AuthTokensResponse.fromJson(Map<String, dynamic> json) =>
      _$AuthTokensResponseFromJson(json);

  /// Tokens: never in a log.
  @override
  String toString() => 'AuthTokensResponse(***)';
}

@freezed
class MeResponse with _$MeResponse {
  const MeResponse._();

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

  /// The email and the profile are personal data: never in a log.
  @override
  String toString() => 'MeResponse(***)';
}

@freezed
class MasterProfile with _$MasterProfile {
  const MasterProfile._();

  const factory MasterProfile({
    String? displayName,
    String? contactPhone,

    /// FB-11; both are absent on a server that does not know them yet.
    String? address,
    @Default('after_booking') String addressVisibility,
    required List<String> sectors,
    required String slug,
    required bool slugCustomized,
    required String publicUrl,
    required String timezone,
    required bool bookingEnabled,
    required int bufferMinutes,
    DateTime? onboardingCompletedAt,
    @Default(0) int onlineBookingCount,
  }) = _MasterProfile;

  factory MasterProfile.fromJson(Map<String, dynamic> json) =>
      _$MasterProfileFromJson(json);

  /// Name, phone and address are personal data: never in a log.
  @override
  String toString() => 'MasterProfile(***)';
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
    required bool publicVisible,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) = _Service;

  factory Service.fromJson(Map<String, dynamic> json) =>
      _$ServiceFromJson(json);
}

@freezed
class ClientRef with _$ClientRef {
  const ClientRef._();

  const factory ClientRef({
    required String id,
    required String name,
    String? phoneNumber,
  }) = _ClientRef;

  factory ClientRef.fromJson(Map<String, dynamic> json) =>
      _$ClientRefFromJson(json);

  /// Name and phone are personal data: never in a log.
  @override
  String toString() => 'ClientRef(***)';
}

/// `GET /v1/clients[/{id}]` (OpenAPI `Client`). Money stays a String.
@freezed
class Client with _$Client {
  const Client._();

  const factory Client({
    required String id,
    required String name,
    String? phoneNumber,
    String? notes,
    required int visitsCount,
    DateTime? lastVisitAt,
    DateTime? nextAppointmentAt,
    required String totalSpentAmount,
    required String currency,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) = _Client;

  factory Client.fromJson(Map<String, dynamic> json) => _$ClientFromJson(json);

  /// Name, phone and notes are personal data: never in a log.
  @override
  String toString() => 'Client(***)';
}

@freezed
class ClientPage with _$ClientPage {
  const ClientPage._();

  const factory ClientPage({
    required List<Client> items,
    required int page,
    required int size,
    required int totalItems,
  }) = _ClientPage;

  factory ClientPage.fromJson(Map<String, dynamic> json) =>
      _$ClientPageFromJson(json);

  /// Holds clients (personal data): never in a log.
  @override
  String toString() => 'ClientPage(***)';
}

@freezed
class Appointment with _$Appointment {
  const Appointment._();

  const factory Appointment({
    required String id,
    ClientRef? client, // null: the client was deleted (CLIENT-02)
    String? serviceId,
    required String serviceName,
    required int durationMinutes,
    required String priceAmount,
    required String currency,
    required DateTime startsAt,
    required DateTime endsAt,
    // Kept as String so a new server status/source never breaks parsing.
    required String status,
    required String source,
    String? bookedName,
    String? notes,
    required DateTime createdAt,
    required DateTime updatedAt,
    // Not in the disk cache of an older version (BOOK-04 rule 30).
    @Default(false) bool unseen,
  }) = _Appointment;

  factory Appointment.fromJson(Map<String, dynamic> json) =>
      _$AppointmentFromJson(json);

  /// Client, booked name and notes are personal data: never in a log.
  @override
  String toString() => 'Appointment(***)';
}

@freezed
class LegalVersions with _$LegalVersions {
  const factory LegalVersions({
    required String termsVersion,
    required String privacyPolicyVersion,
  }) = _LegalVersions;

  factory LegalVersions.fromJson(Map<String, dynamic> json) =>
      _$LegalVersionsFromJson(json);
}

@freezed
class OtpChallengeResponse with _$OtpChallengeResponse {
  const factory OtpChallengeResponse({
    required String challengeId,
    required int expiresInSeconds,
    required int resendAvailableInSeconds,
  }) = _OtpChallengeResponse;

  factory OtpChallengeResponse.fromJson(Map<String, dynamic> json) =>
      _$OtpChallengeResponseFromJson(json);
}

/// `AuthTokensResponse` + `isNewUser` (allOf in OpenAPI).
@freezed
class AuthSessionResponse with _$AuthSessionResponse {
  const AuthSessionResponse._();

  const factory AuthSessionResponse({
    required String accessToken,
    required String refreshToken,
    required String tokenType,
    required int expiresInSeconds,
    required int refreshExpiresInSeconds,
    required bool isNewUser,
  }) = _AuthSessionResponse;

  factory AuthSessionResponse.fromJson(Map<String, dynamic> json) =>
      _$AuthSessionResponseFromJson(json);

  AuthTokensResponse get tokens => AuthTokensResponse(
        accessToken: accessToken,
        refreshToken: refreshToken,
        tokenType: tokenType,
        expiresInSeconds: expiresInSeconds,
        refreshExpiresInSeconds: refreshExpiresInSeconds,
      );

  /// Tokens: never in a log.
  @override
  String toString() => 'AuthSessionResponse(***)';
}
