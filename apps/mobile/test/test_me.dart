import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/api_providers.dart';

final testMe = MeResponse(
  id: 'u1',
  email: 'ali@sheasy.az',
  emailIsPrivateRelay: false,
  signInMethods: const ['email'],
  locale: 'az',
  subscriptionTier: 'free',
  createdAt: DateTime.utc(2026, 12, 1),
  profile: const MasterProfile(
    displayName: 'Əli M.',
    sectors: ['barber'],
    slug: 'ali-m',
    slugCustomized: false,
    publicUrl: 'https://sheasy.az/ali-m',
    timezone: 'Asia/Baku',
    bookingEnabled: true,
    bufferMinutes: 0,
  ),
  bookingReadiness: const BookingReadiness(ready: true, missing: []),
);

/// Screens with the home header read `GET /v1/me`; tests never hit the network.
final meOverride = meProvider.overrideWith((ref) async => testMe);
