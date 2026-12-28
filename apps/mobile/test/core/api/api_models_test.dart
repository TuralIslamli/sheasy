import 'dart:convert';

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

  group('TECH-67: toString prints no personal data or token', () {
    const at = '2026-12-01T08:00:00.000Z';
    final client = <String, dynamic>{
      'id': 'c1',
      'name': 'SecretName',
      'phoneNumber': '+994500000001',
      'notes': 'SecretNote',
      'visitsCount': 1,
      'lastVisitAt': null,
      'nextAppointmentAt': null,
      'totalSpentAmount': '30.50',
      'currency': 'AZN',
      'createdAt': at,
      'updatedAt': at,
    };
    final clientRef = <String, dynamic>{
      'id': 'c1',
      'name': 'SecretName',
      'phoneNumber': '+994500000001',
    };
    final tokens = <String, dynamic>{
      'accessToken': 'SecretAccess',
      'refreshToken': 'SecretRefresh',
      'tokenType': 'Bearer',
      'expiresInSeconds': 900,
      'refreshExpiresInSeconds': 5184000,
    };
    final me = <String, dynamic>{
      'id': 'u1',
      'email': 'secret@example.com',
      'emailIsPrivateRelay': false,
      'signInMethods': ['email'],
      'locale': 'az',
      'subscriptionTier': 'free',
      'createdAt': at,
      'profile': <String, dynamic>{
        'displayName': 'SecretName',
        'contactPhone': '+994500000001',
        'address': 'SecretStreet 7',
        'addressVisibility': 'after_booking',
        'sectors': <String>[],
        'slug': 'secret-slug',
        'slugCustomized': true,
        'publicUrl': 'https://sheasy.az/secret-slug',
        'timezone': 'Asia/Baku',
        'bookingEnabled': true,
        'bufferMinutes': 0,
        'onboardingCompletedAt': null,
        'onlineBookingCount': 0,
      },
      'bookingReadiness': <String, dynamic>{'ready': true, 'missing': <String>[]},
    };
    final appointment = <String, dynamic>{
      'id': 'a1',
      'client': clientRef,
      'serviceId': null,
      'serviceName': 'Kəsim',
      'durationMinutes': 30,
      'priceAmount': '30.50',
      'currency': 'AZN',
      'startsAt': at,
      'endsAt': at,
      'status': 'scheduled',
      'source': 'online',
      'bookedName': 'SecretBooked',
      'notes': 'SecretNote',
      'createdAt': at,
      'updatedAt': at,
      'unseen': true,
    };
    final page = <String, dynamic>{
      'items': [client],
      'page': 0,
      'size': 20,
      'totalItems': 1,
    };

    void check<T extends Object>(String name, Map<String, dynamic> json,
        T Function(Map<String, dynamic>) parse, T Function(T) copy) {
      test(name, () {
        final model = parse(json);
        expect(model.toString(), '$name(***)');
        // The mask changes nothing else: equality, copyWith and JSON.
        expect(model == parse(json), isTrue);
        expect(model.hashCode, parse(json).hashCode);
        expect(copy(model) == model, isFalse);
        expect(jsonDecode(jsonEncode(model)), json);
      });
    }

    check('AuthTokensResponse', tokens, AuthTokensResponse.fromJson,
        (m) => m.copyWith(accessToken: 'other'));
    check('AuthSessionResponse', {...tokens, 'isNewUser': false},
        AuthSessionResponse.fromJson, (m) => m.copyWith(accessToken: 'other'));
    check('MeResponse', me, MeResponse.fromJson,
        (m) => m.copyWith(email: 'other@example.com'));
    check('ClientRef', clientRef, ClientRef.fromJson,
        (m) => m.copyWith(name: 'other'));
    check('Client', client, Client.fromJson, (m) => m.copyWith(name: 'other'));
    check('ClientPage', page, ClientPage.fromJson,
        (m) => m.copyWith(totalItems: 2));
    check('Appointment', appointment, Appointment.fromJson,
        (m) => m.copyWith(notes: 'other'));
  });
}
