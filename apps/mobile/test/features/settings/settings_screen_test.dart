import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/features/services/presentation/services_screen.dart';
import 'package:sheasy/features/settings/presentation/settings_screen.dart';

import '../../core/api/fake_backend.dart';
import '../../test_me.dart';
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

  testWidgets('the phone in the profile row is grouped', (tester) async {
    final fake = FakeBackend((o) async => (200, {'items': <Object>[]}));
    await pumpAuth(tester, fake,
        home: const Scaffold(body: SettingsScreen()),
        me: onboardedMe.copyWith(
            profile: onboardedMe.profile
                .copyWith(contactPhone: '+994501234567')));
    expect(find.textContaining('+994 50 123-45-67'), findsOneWidget);
    await drain(tester);
  });

  testWidgets('TECH-69: rows with a value keep the chevron at the right edge',
      (tester) async {
    final fake = FakeBackend((o) async => (200, {'items': <Object>[]}));
    await pumpAuth(tester, fake,
        home: const Scaffold(body: SettingsScreen()),
        size: const Size(390, 1600));
    double chevron(String label) => tester
        .getRect(find.descendant(
            of: find.ancestor(of: find.text(label), matching: find.byType(InkWell)),
            matching: find.byIcon(LucideIcons.chevronRight)))
        .right;
    final sample = chevron('Xidmətlər');
    for (final label in ['Dil', 'Tema', 'E\u2011poçt']) {
      expect(chevron(label), sample, reason: label);
    }
    await drain(tester);
  });

  testWidgets('TECH-69: «Bütün cihazlardan çıx» has a devices icon',
      (tester) async {
    final fake = FakeBackend((o) async => (200, {'items': <Object>[]}));
    await pumpAuth(tester, fake,
        home: const Scaffold(body: SettingsScreen()),
        size: const Size(390, 1600));
    final row = find.ancestor(
        of: find.text('Bütün cihazlardan çıx'), matching: find.byType(InkWell));
    expect(
        find.descendant(
            of: row, matching: find.byIcon(LucideIcons.monitorSmartphone)),
        findsOneWidget);
    expect(find.byIcon(LucideIcons.phone), findsNothing);
    await drain(tester);
  });
}
