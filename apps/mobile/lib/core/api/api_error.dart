import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Typed failure for every API call: `ErrorResponse.code` from the server,
/// or [ApiError.network] when there was no response at all.
class ApiError implements Exception {
  const ApiError(this.code, {this.status, this.details, this.retryAfter});

  static const network = 'NETWORK';
  static const unknown = 'UNKNOWN';

  final String code;
  final int? status;
  final Map<String, dynamic>? details;
  final Duration? retryAfter;

  bool get isOffline => code == network;

  /// The server said neither yes nor no in the form we know, so a write may
  /// have gone through: load again what it changes.
  bool get isUnreadable => code == unknown && (status ?? 200) < 300;
  bool get isNotFound => code == 'NOT_FOUND';
  String get messageKey => _rangeTooLarge
      ? 'err_range_too_large'
      : _notStarted
          ? 'err_appt_not_started'
          : apiErrorMessageKey(code);

  /// `details.fields` of a `VALIDATION_ERROR` as {field: code}, so a form can
  /// show the error at the field the server named. Empty for other errors.
  /// A malformed `fields` (not a list) gives an empty map: the generic error.
  Map<String, String> get fieldErrors {
    final fields = details?['fields'];
    return {
      if (code == 'VALIDATION_ERROR' && fields is List)
        for (final f in fields)
          if (f is Map && f['field'] is String) '${f['field']}': '${f['code']}'
    };
  }

  /// The server always allows cancelling a scheduled appointment and refuses
  /// completed / no-show only before its start.
  bool get _notStarted =>
      code == 'INVALID_STATUS_TRANSITION' && details?['from'] == 'scheduled';

  /// `GET /v1/appointments` over its row cap: only `details.fields` says so.
  bool get _rangeTooLarge {
    final fields = details?['fields'];
    return code == 'VALIDATION_ERROR' &&
        fields is List &&
        fields.any((f) => f is Map && f['code'] == 'range_too_large');
  }

  factory ApiError.from(DioException e) {
    final res = e.response;
    if (res == null) {
      return ApiError(isUnreadableBody(e) ? unknown : network);
    }
    final data = res.data;
    final code = data is Map && data['code'] is String
        ? data['code'] as String
        : unknown;
    final details = data is Map && data['details'] is Map
        ? Map<String, dynamic>.from(data['details'] as Map)
        : null;
    final seconds = int.tryParse(res.headers.value('retry-after') ?? '');
    return ApiError(
      code,
      status: res.statusCode,
      details: details,
      // Capped: added to a date, an impossible number would throw.
      retryAfter: seconds == null
          ? null
          : Duration(seconds: seconds.clamp(0, 31 * 24 * 3600)),
    );
  }

  @override
  String toString() => 'ApiError($code, $status)';
}

/// Dio gives a body that is not JSON, or not the expected JSON type, as a
/// failure without a response. An answer did come, so it is not «no network».
bool isUnreadableBody(DioException e) =>
    e.error is FormatException || e.error is TypeError;

/// Every repository call, with the parsing of its answer: whatever fails, the
/// screens get an [ApiError] (TECH-116).
Future<T> apiCall<T>(Future<T> Function() call) async {
  try {
    return await call();
  } on ApiError {
    rethrow;
  } on DioException catch (e) {
    throw ApiError.from(e);
  } catch (e) {
    // The type only: the text of a parsing error can quote the body.
    if (kDebugMode) debugPrint('[api] unreadable answer: ${e.runtimeType}');
    throw const ApiError(ApiError.unknown);
  }
}

/// release-1 §9 + feature specs. Field-level codes (VALIDATION_ERROR,
/// WORKING_HOURS_INVALID, DAY_OFF_INVALID) get `error_generic` here; screens
/// refine them by `details`. Web-only codes map to `error_generic` (UI-20 AC).
const apiErrorMessageKeys = <String, String>{
  ApiError.network: 'offline',
  'UNAUTHORIZED': 'session_expired',
  'INVALID_REFRESH_TOKEN': 'session_expired',
  'RATE_LIMITED': 'err_rate_limited',
  'OTP_RESEND_TOO_EARLY': 'err_rate_limited',
  'PHONE_NOT_ALLOWED': 'err_phone_not_allowed',
  'OTP_INVALID': 'err_otp_invalid',
  'OTP_EXPIRED': 'err_otp_expired',
  'OTP_ATTEMPTS_EXCEEDED': 'err_otp_attempts',
  'OTP_SEND_LIMIT': 'err_otp_send_limit',
  'EMAIL_SEND_FAILED': 'err_email_send_failed',
  'SOCIAL_TOKEN_INVALID': 'err_social_failed',
  'PROVIDER_UNAVAILABLE': 'err_social_failed',
  'SOCIAL_EMAIL_UNVERIFIED': 'err_social_email_unverified',
  'EMAIL_SIGN_IN_REQUIRED': 'err_email_sign_in_required',
  'EMAIL_TAKEN': 'err_email_taken',
  'REAUTH_FAILED': 'err_reauth_failed',
  'DELETE_LOCKED_RECENT_EMAIL_CHANGE': 'err_delete_locked_email',
  'LEGAL_VERSION_MISMATCH': 'err_legal_version',
  'SLUG_INVALID': 'slug_invalid',
  'SLUG_RESERVED': 'slug_reserved',
  'SLUG_TAKEN': 'slug_taken',
  'SLUG_CHANGE_LIMIT': 'err_slug_limit',
  'DAY_OFF_OVERLAP': 'err_day_off_overlap',
  'DAY_OFF_LIMIT': 'err_day_off_limit',
  'SERVICE_NAME_EXISTS': 'err_service_exists',
  'CLIENT_PHONE_EXISTS': 'err_client_phone_exists',
  'CLIENT_HAS_APPOINTMENTS': 'err_client_has_appointments',
  'APPOINTMENT_OVERLAP': 'appt_overlap_confirm',
  'APPOINTMENT_LIMIT': 'err_appointment_limit',
  'APPOINTMENT_NOT_EDITABLE': 'err_appt_not_editable',
  'INVALID_STATUS_TRANSITION': 'err_appt_status_changed',
};

String apiErrorMessageKey(String code) =>
    apiErrorMessageKeys[code] ?? 'error_generic';

/// Localized text for a key from [apiErrorMessageKeys].
String apiErrorText(AppLocalizations l, String key) => switch (key) {
      'offline' => l.offline,
      'session_expired' => l.session_expired,
      'err_rate_limited' => l.err_rate_limited,
      'err_phone_not_allowed' => l.err_phone_not_allowed,
      'err_otp_invalid' => l.err_otp_invalid,
      'err_otp_expired' => l.err_otp_expired,
      'err_otp_attempts' => l.err_otp_attempts,
      'err_otp_send_limit' => l.err_otp_send_limit,
      'err_email_send_failed' => l.err_email_send_failed,
      'err_social_failed' => l.err_social_failed,
      'err_social_email_unverified' => l.err_social_email_unverified,
      'err_email_sign_in_required' => l.err_email_sign_in_required,
      'err_email_taken' => l.err_email_taken,
      'err_reauth_failed' => l.err_reauth_failed,
      'err_delete_locked_email' => l.err_delete_locked_email,
      'err_legal_version' => l.err_legal_version,
      'slug_invalid' => l.slug_invalid,
      'slug_reserved' => l.slug_reserved,
      'slug_taken' => l.slug_taken,
      'err_slug_limit' => l.err_slug_limit,
      'err_day_off_overlap' => l.err_day_off_overlap,
      'err_day_off_limit' => l.err_day_off_limit,
      'err_service_exists' => l.err_service_exists,
      'err_client_phone_exists' => l.err_client_phone_exists,
      'err_client_has_appointments' => l.err_client_has_appointments,
      'appt_overlap_confirm' => l.appt_overlap_confirm,
      'err_appointment_limit' => l.err_appointment_limit,
      'err_range_too_large' => l.err_range_too_large,
      'err_appt_not_editable' => l.err_appt_not_editable,
      'err_appt_status_changed' => l.err_appt_status_changed,
      'err_appt_not_started' => l.err_appt_not_started,
      _ => l.error_generic,
    };

/// The text next to a retry button: the cause only, the button says the rest
/// (TECH-153 rule 10). [place] says what did not load.
String apiErrorCause(AppLocalizations l, Object error, String place) {
  if (error is! ApiError) return place;
  if (error.isOffline) return l.err_network;
  return switch (error.messageKey) {
    'err_rate_limited' => l.err_rate_limited_wait,
    'error_generic' => place,
    final key => apiErrorText(l, key),
  };
}
