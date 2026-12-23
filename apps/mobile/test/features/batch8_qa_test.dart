// QA of batch 8: open findings, each reproduced by a skipped test. Remove the
// `skip` with the fix.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/features/clients/presentation/clients_screen.dart';

import '../core/api/fake_backend.dart';
import 'appointment_form/client_field_test.dart' as f;
import 'appointment_form/appointment_form_test.dart' as form;
import 'auth/auth_harness.dart';
import 'clients/clients_test.dart' show client;

void main() {
  // Minor, open since TECH-89. The tab reloads its list each time it opens. The end reached during that
  // reload must still bring the next page once the reload is over.
  testWidgets('clients: the end reached during a reload loads the next page',
      (t) async {
    final all = [for (var i = 0; i < 45; i++) client('c$i', 'Client $i')];
    Completer<void>? gate;
    final fake = FakeBackend((o) async {
      await gate?.future;
      final page = int.parse(o.uri.queryParameters['page'] ?? '0');
      return (
        200,
        {
          'items': all.skip(page * 20).take(20).toList(),
          'page': page,
          'size': 20,
          'totalItems': all.length,
        }
      );
    });
    final c =
        await pumpAuth(t, fake, home: const Scaffold(body: ClientsScreen()));
    await settle(t, 4);
    gate = Completer<void>();
    c.read(mainTabIndexProvider.notifier).state = clientsTabIndex;
    await t.pump();
    await t.drag(find.byType(CustomScrollView), const Offset(0, -5000));
    await settle(t, 6);
    gate.complete();
    await settle(t, 10);
    expect(c.read(clientsListProvider).requireValue.items, hasLength(40));
    await drain(t);
  }, skip: true);

  // Minor, open since TECH-75. A double tap must not skip the line that asks to check the new client.
  testWidgets('form: a double tap on «Saxla» only opens the new client card',
      (t) async {
    final a = f.Api(search: (_) => f.empty());
    await form.pumpForm(t, a.fake);
    await f.type(t, 'Nigar');
    await form.tap(t, find.text('Manikür'));
    await t.ensureVisible(f.saveButton());
    await t.tap(f.saveButton());
    await t.pump(const Duration(milliseconds: 120));
    await t.tap(f.saveButton(), warnIfMissed: false);
    await settle(t, 6);
    expect(a.saves, isEmpty);
    await drain(t);
  }, skip: true);

  // Older than batch 8; the server keeps one appointment (201 and 409).
  testWidgets('form: two taps in one frame send one appointment', (t) async {
    final a = f.Api();
    await form.pumpForm(t, a.fake);
    await f.type(t, 'Aysel');
    await form.tap(t, find.text('Aysel').last);
    await form.tap(t, find.text('Manikür'));
    await t.ensureVisible(f.saveButton());
    await t.pump();
    await t.tap(f.saveButton());
    await t.tap(f.saveButton(), warnIfMissed: false);
    await settle(t, 6);
    expect(a.saves, hasLength(1));
    await drain(t);
  }, skip: true);
}
