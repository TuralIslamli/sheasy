import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/features/services/presentation/services_screen.dart';
import 'package:sheasy/features/settings/presentation/settings_screen.dart';

import '../../core/api/fake_backend.dart';
import '../auth/auth_harness.dart';

void main() {
  testWidgets('«Xidmətlər» opens the services screen (D-92)', (tester) async {
    final fake = FakeBackend((o) async => (200, {'items': <Object>[]}));
    await pumpAuth(tester, fake, home: const Scaffold(body: SettingsScreen()));
    await tester.tap(find.text('Xidmətlər'));
    await settle(tester, 8);
    expect(find.byType(ServicesScreen), findsOneWidget);
    expect(fake.requests.single.path, '/v1/services');
    await drain(tester);
  });
}
