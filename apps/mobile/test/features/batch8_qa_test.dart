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
  });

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

  // TECH-113 AC2 and AC3.
  for (final fails in [false, true]) {
    testWidgets(
        'TECH-113 ${fails ? 'AC2: a failed reload → retry, the next page at '
            'the next end' : 'AC3: each page is asked for once'}', (t) async {
      final all = [for (var i = 0; i < 45; i++) client('c$i', 'Client $i')];
      Completer<void>? gate;
      var broken = false;
      final pages = <int>[];
      final fake = FakeBackend((o) async {
        final page = int.parse(o.uri.queryParameters['page'] ?? '0');
        pages.add(page);
        await gate?.future;
        if (broken) return (500, err('INTERNAL'));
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
      Future<void> toEnd() async {
        await t.drag(find.byType(CustomScrollView), const Offset(0, -5000));
        await settle(t, 6);
      }

      gate = Completer<void>();
      broken = fails;
      pages.clear();
      c.read(mainTabIndexProvider.notifier).state = clientsTabIndex;
      await t.pump();
      await toEnd();
      await toEnd();
      expect(pages, [0]); // nothing but the reload while it runs
      gate!.complete();
      await settle(t, 10);
      if (fails) {
        expect(pages, [0]);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        broken = false;
        await t.tap(find.text('Yenidən cəhd et'));
        await settle(t, 10);
        expect(pages, [0, 0]);
        await toEnd();
        expect(pages, [0, 0, 1]);
      } else {
        expect(pages, [0, 1]);
      }
      await toEnd();
      expect(pages.where((p) => p == 1), hasLength(1));
      expect(pages.where((p) => p == 2), hasLength(1));
      expect(c.read(clientsListProvider).requireValue.items, hasLength(45));
      expect(c.read(clientsListProvider).requireValue.loadingMore, isFalse);
      await drain(t);
    });
  }
}
