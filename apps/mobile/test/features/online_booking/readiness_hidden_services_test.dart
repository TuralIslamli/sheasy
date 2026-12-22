// TECH-69 (3): every service is hidden from clients — the checklist says so.
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/features/online_booking/presentation/online_booking_screen.dart';

import '../../core/api/fake_backend.dart';
import '../auth/auth_harness.dart';
import 'online_booking_harness.dart';

const _add = 'Ən azı 1 xidmət əlavə edin';
const _show = 'Ən azı 1 xidməti online qeyddə göstərin';

Map<String, Object> _service({required bool active}) => {
      'id': 's1',
      'name': 'Test',
      'durationMinutes': 30,
      'priceAmount': '10.00',
      'currency': 'AZN',
      'isActive': active,
      'publicVisible': false,
      'createdAt': '2026-12-01T08:00:00Z',
      'updatedAt': '2026-12-01T08:00:00Z',
    };

void main() {
  for (final (name, status, items, text) in [
    ('an active hidden service', 200, [_service(active: true)], _show),
    ('no active service', 200, [_service(active: false)], _add),
    ('services fail to load', 500, <Object>[], _add),
  ]) {
    testWidgets(name, (t) async {
      final me = meJson(notReadyMe);
      await pumpAuth(
        t,
        FakeBackend((o) async => switch (o.path) {
              '/v1/me' => (200, me),
              '/v1/services' => (status, {'items': items}),
              _ => (404, err('NOT_FOUND')),
            }),
        home: const OnlineBookingScreen(),
      );
      await settle(t, 8);
      expect(find.text(text), findsOneWidget);
      expect(find.text(text == _add ? _show : _add), findsNothing);
      await drain(t);
    });
  }
}
