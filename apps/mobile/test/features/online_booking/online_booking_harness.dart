import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/features/online_booking/presentation/online_booking_screen.dart';

import '../../core/api/fake_backend.dart';
import '../../test_me.dart';
import '../auth/auth_harness.dart';

// ---------------------------------------------------------------------------
// Mock data helpers
// ---------------------------------------------------------------------------

MeResponse readyMe = testMe;

MeResponse notReadyMe = testMe.copyWith(
  profile: testMe.profile.copyWith(
    bookingEnabled: false,
    contactPhone: null,
    displayName: null,
  ),
  bookingReadiness: const BookingReadiness(
    ready: false,
    missing: [
      'display_name',
      'contact_phone',
      'services',
      'working_hours',
      'booking_disabled',
    ],
  ),
);

Map<String, Object> meJson(MeResponse me) => {
      'id': me.id,
      'email': me.email,
      'emailIsPrivateRelay': me.emailIsPrivateRelay,
      'signInMethods': me.signInMethods,
      'locale': me.locale,
      'subscriptionTier': me.subscriptionTier,
      'createdAt': me.createdAt.toIso8601String(),
      'profile': {
        'displayName': me.profile.displayName,
        'contactPhone': me.profile.contactPhone,
        'sectors': me.profile.sectors,
        'slug': me.profile.slug,
        'slugCustomized': me.profile.slugCustomized,
        'publicUrl': me.profile.publicUrl,
        'timezone': me.profile.timezone,
        'bookingEnabled': me.profile.bookingEnabled,
        'bufferMinutes': me.profile.bufferMinutes,
      },
      'bookingReadiness': {
        'ready': me.bookingReadiness.ready,
        'missing': me.bookingReadiness.missing,
      },
    };

Map<String, Object> availabilityResponse(bool available, {String? reason}) => {
      'available': available,
      if (reason != null) 'reason': reason,
    };

// ---------------------------------------------------------------------------
// Fake backend factory
// ---------------------------------------------------------------------------

/// [meInitial] is served on `GET /v1/me`.
/// [afterPatch] is served on `PATCH /v1/me/profile` (defaults to same me).
/// [slugAvail] is served on `GET /v1/me/profile/slug-availability`.
/// [slugPutStatus] is the HTTP status for `PUT /v1/me/profile/slug`.
FakeBackend bookingBackend({
  required MeResponse meInitial,
  MeResponse? afterPatch,
  Map<String, Object>? slugAvail,
  int slugPutStatus = 200,
}) =>
    FakeBackend((o) async {
      switch (o.path) {
        case '/v1/me':
          return (200, meJson(meInitial));
        case '/v1/me/profile' when o.method == 'PATCH':
          return (200, meJson(afterPatch ?? meInitial));
        case '/v1/me/profile/slug-availability':
          // As the server: without `slug` it is a 400.
          if (!o.uri.queryParameters.containsKey('slug')) {
            return (400, err('VALIDATION_ERROR'));
          }
          return (200, slugAvail ?? availabilityResponse(true));
        case '/v1/me/profile/slug':
          if (slugPutStatus == 429) {
            return (429, err('SLUG_CHANGE_LIMIT'));
          }
          return (slugPutStatus, {'slug': 'new-slug'});
        default:
          return (404, err('NOT_FOUND'));
      }
    });

// ---------------------------------------------------------------------------
// Pump helper
// ---------------------------------------------------------------------------

Future<ProviderContainer> pumpBookingScreen(
  WidgetTester tester,
  FakeBackend fake, {
  bool dark = true,
}) async {
  return pumpAuth(
    tester,
    fake,
    home: const OnlineBookingScreen(),
    dark: dark,
    size: const Size(390, 844),
  );
}
