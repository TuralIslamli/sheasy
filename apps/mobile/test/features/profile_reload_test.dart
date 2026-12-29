// TECH-133 rule 4: the profile form starts from the freshest profile, so the
// sectors (saved whole) changed on another phone are not lost.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';

import '../core/api/fake_backend.dart';
import '../test_me.dart';
import 'auth/auth_harness.dart';

MeResponse _me(List<String> sectors, {String? phone}) => testMe.copyWith(
    profile: testMe.profile.copyWith(
        displayName: 'Aysel', sectors: sectors, contactPhone: phone));

/// Opens the form while the re-read is held by [gate].
Future<FakeBackend> _open(
    WidgetTester t, MeResponse fresh, Completer<void> gate) async {
  final answers = [_me(['manicure']), fresh];
  final fake = FakeBackend((o) async => (200, fresh.toJson()));
  await pumpAuth(t, fake,
      size: const Size(390, 1600),
      overrides: [
        meProvider.overrideWith((ref) async {
          final me = answers.removeAt(0);
          if (answers.isEmpty) await gate.future;
          return me;
        }),
      ],
      home: Consumer(
          builder: (c, ref, _) => Scaffold(
              body: ref.watch(currentMeProvider) == null
                  ? null
                  : TextButton(
                      onPressed: () => Navigator.of(c).push(
                          MaterialPageRoute<void>(
                              builder: (_) => const ProfileEditScreen())),
                      child: const Text('open')))));
  await t.tap(find.text('open'));
  await settle(t);
  return fake;
}

void main() {
  testWidgets('a sector added on the other phone stays after a save here',
      (t) async {
    final gate = Completer<void>();
    final fake = await _open(
        t, _me(['manicure', 'massage'], phone: '+994551112233'), gate);
    expect(find.text('Aysel'), findsOneWidget); // no blank form meanwhile
    gate.complete();
    await settle(t);
    expect(find.text('55 111-22-33'), findsOneWidget);
    await t.tap(find.text('Bərbər'));
    await settle(t, 3);
    await t.tap(find.text('Saxla'));
    await settle(t);
    expect(fake.requests.singleWhere((r) => r.method == 'PATCH').data, {
      'sectors': ['manicure', 'massage', 'barber']
    });
    await drain(t);
  });

  testWidgets('a form being edited is not filled again', (t) async {
    final gate = Completer<void>();
    await _open(t, _me(['manicure'], phone: '+994551112233'), gate);
    await t.enterText(find.byType(TextField).first, 'Aysel Q');
    gate.complete();
    await settle(t);
    expect(find.text('Aysel Q'), findsOneWidget);
    expect(find.text('55 111-22-33'), findsNothing);
    await drain(t);
  });
}
