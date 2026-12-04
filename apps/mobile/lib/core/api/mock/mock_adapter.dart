import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Debug-only fake backend (`--dart-define=USE_MOCKS=true`), shapes from
/// OpenAPI 0.5.0. Feature tasks add their endpoints to [_routes].
/// Never referenced outside a `kDebugMode` branch (F-11).
class MockAdapter implements HttpClientAdapter {
  static final _routes = <String, Object Function()>{
    'GET /v1/me': () => {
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
        },
    'POST /v1/auth/refresh': () => {
          'accessToken': 'mock-access',
          'refreshToken': 'mock-refresh',
          'tokenType': 'Bearer',
          'expiresInSeconds': 900,
          'refreshExpiresInSeconds': 2592000,
        },
  };

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final route = _routes['${options.method} ${options.uri.path}'];
    final body = route?.call() ??
        {'code': 'NOT_FOUND', 'message': 'Mock route missing', 'traceId': 'mock'};
    return ResponseBody.fromString(
      jsonEncode(body),
      route == null ? 404 : 200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
