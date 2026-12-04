import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Debug-only fake backend (`--dart-define=USE_MOCKS=true`), shapes from
/// OpenAPI 0.5.0. Feature tasks add their endpoints to [_routes].
/// Never referenced outside a `kDebugMode` branch (F-11).
/// Sign-in (UI-21): any email; code `123456` → existing master,
/// `111111` → new master (onboarding), anything else → `OTP_INVALID`;
/// the 3rd wrong code → `429 OTP_ATTEMPTS_EXCEEDED` (Retry-After 600).
class MockAdapter implements HttpClientAdapter {
  int _wrongCodes = 0;

  late final _routes = <String, _Route>{
    'GET /v1/public/legal': (_) => (
          200,
          {'termsVersion': '2026-12-01', 'privacyPolicyVersion': '2026-12-01'},
          null
        ),
    'POST /v1/auth/email/start': (_) {
      _wrongCodes = 0;
      return (
        202,
        {
          'challengeId': '00000000-0000-0000-0000-0000000000c1',
          'expiresInSeconds': 600,
          'resendAvailableInSeconds': 60,
        },
        null
      );
    },
    'POST /v1/auth/email/verify': (o) {
      final code = (o.data as Map)['code'];
      if (code == '123456' || code == '111111') {
        return (200, {..._tokens, 'isNewUser': code == '111111'}, null);
      }
      _wrongCodes++;
      if (_wrongCodes >= 3) {
        return (429, _error('OTP_ATTEMPTS_EXCEEDED'), '600');
      }
      return (
        400,
        {
          ..._error('OTP_INVALID'),
          'details': {'attemptsLeft': 3 - _wrongCodes},
        },
        null
      );
    },
    'GET /v1/me': (_) => (200, {
          'id': '00000000-0000-0000-0000-000000000001',
          'email': 'demo@sheasy.az',
          'emailIsPrivateRelay': false,
          'signInMethods': ['email'],
          'locale': 'az',
          'subscriptionTier': 'free',
          'createdAt': '2026-12-01T08:00:00Z',
          'profile': {
            'displayName': 'Əli M.',
            'contactPhone': '+994501234567',
            'sectors': ['barber'],
            'slug': 'ali-m',
            'slugCustomized': false,
            'publicUrl': 'https://sheasy.az/ali-m',
            'timezone': 'Asia/Baku',
            'bookingEnabled': true,
            'bufferMinutes': 0,
            'onboardingCompletedAt': '2026-12-01T08:05:00Z',
          },
          'bookingReadiness': {'ready': true, 'missing': <String>[]},
        }, null),
    'POST /v1/auth/refresh': (_) => (200, _tokens, null),
  };

  static const _tokens = {
    'accessToken': 'mock-access',
    'refreshToken': 'mock-refresh',
    'tokenType': 'Bearer',
    'expiresInSeconds': 900,
    'refreshExpiresInSeconds': 2592000,
  };

  static Map<String, Object> _error(String code) =>
      {'code': code, 'message': code, 'traceId': 'mock'};

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final route = _routes['${options.method} ${options.uri.path}'];
    final (status, body, retryAfter) =
        route?.call(options) ?? (404, _error('NOT_FOUND'), null);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        if (retryAfter != null) 'retry-after': [retryAfter],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

typedef _Route = (int, Object, String?) Function(RequestOptions o);
