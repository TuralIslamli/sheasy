import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/api/mock/mock_adapter.dart';

void main() {
  test('priceAmount "30.50" round-trips without floating-point error', () {
    final json = {
      'id': 's1',
      'name': 'Saç kəsimi',
      'durationMinutes': 30,
      'priceAmount': '30.50',
      'currency': 'AZN',
      'isActive': true,
      'publicVisible': true,
      'createdAt': '2026-12-01T08:00:00Z',
      'updatedAt': '2026-12-01T08:00:00Z',
    };
    final s = Service.fromJson(json);
    expect(s.priceAmount, '30.50');
    expect(s.toJson()['priceAmount'], '30.50');
    expect(s.createdAt.isUtc, isTrue);
  });

  test('MeResponse parses nullable profile fields', () {
    final me = MeResponse.fromJson({
      'id': 'u1',
      'email': 'aynur@gmail.com',
      'emailIsPrivateRelay': false,
      'signInMethods': ['email', 'google'],
      'locale': 'az',
      'subscriptionTier': 'free',
      'createdAt': '2026-12-01T08:00:00Z',
      'profile': {
        'displayName': null,
        'contactPhone': null,
        'sectors': <String>[],
        'slug': 'u-1',
        'slugCustomized': false,
        'publicUrl': 'https://sheasy.az/u-1',
        'timezone': 'Asia/Baku',
        'bookingEnabled': true,
        'bufferMinutes': 0,
        'onboardingCompletedAt': null,
      },
      'bookingReadiness': {
        'ready': false,
        'missing': ['display_name'],
      },
    });
    expect(me.profile.displayName, isNull);
    expect(me.profile.onboardingCompletedAt, isNull);
    expect(me.bookingReadiness.missing, ['display_name']);
    // Absent field falls back to 0 (banner stays visible).
    expect(me.profile.onlineBookingCount, 0);
  });

  test('MasterProfile parses onlineBookingCount', () {
    final p = MasterProfile.fromJson({
      'sectors': <String>[],
      'slug': 'u-1',
      'slugCustomized': false,
      'publicUrl': 'https://sheasy.az/u-1',
      'timezone': 'Asia/Baku',
      'bookingEnabled': true,
      'bufferMinutes': 0,
      'onlineBookingCount': 3,
    });
    expect(p.onlineBookingCount, 3);
  });

  test('mock GET /v1/me returns a parseable onlineBookingCount >= 0',
      () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://mock'))
      ..httpClientAdapter = MockAdapter();
    final res = await dio.get<Map<String, dynamic>>('/v1/me');
    expect((res.data!['profile'] as Map)['onlineBookingCount'], isA<int>());
    final me = MeResponse.fromJson(res.data!);
    expect(me.profile.onlineBookingCount, greaterThanOrEqualTo(0));
  });
}
