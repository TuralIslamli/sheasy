// TECH-143 A: «Müştərilər» is read again by a pull and on return to the app.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/features/clients/presentation/clients_screen.dart';

import '../../core/api/fake_backend.dart';
import '../auth/auth_harness.dart';
import 'clients_test.dart' show client;

class _Api {
  _Api([int count = 3])
      : all = [for (var i = 0; i < count; i++) client('c$i', 'Client $i')];

  List<Map<String, Object?>> all;

  /// Every page asked for, with its search text.
  final asked = <(int, String?)>[];
  Completer<void>? gate;
  bool broken = false;

  late final fake = FakeBackend((o) async {
    final page = int.parse(o.uri.queryParameters['page'] ?? '0');
    final q = o.uri.queryParameters['query'];
    asked.add((page, q));
    // The answer is what the server had when it was asked.
    final found = [
      for (final c in all)
        if (q == null || '${c['name']}'.contains(q)) c
    ];
    final fail = broken;
    await gate?.future;
    if (fail) return (500, err('INTERNAL'));
    return (
      200,
      {
        'items': found.skip(page * 20).take(20).toList(),
        'page': page,
        'size': 20,
        'totalItems': found.length,
      }
    );
  });
}

Future<ProviderContainer> _open(WidgetTester t, _Api api,
    {bool selected = true}) async {
  final c = await pumpAuth(t, api.fake,
      home: const Scaffold(body: ClientsScreen()));
  if (selected) {
    c.read(mainTabIndexProvider.notifier).state = clientsTabIndex;
  }
  await settle(t, 6);
  api.asked.clear();
  return c;
}

Future<void> _pull(WidgetTester t) async {
  await t.drag(find.byType(CustomScrollView), const Offset(0, 500),
      warnIfMissed: false);
  await settle(t, 8);
}

Future<void> _resume(WidgetTester t, [int times = 1]) async {
  for (var i = 0; i < times; i++) {
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }
  await settle(t, 3);
}

final _spinner = find.byType(RefreshProgressIndicator);
final _skeleton =
    find.byWidgetPredicate((w) => '${w.runtimeType}' == '_SkeletonRow');

void main() {
  for (final fails in [false, true]) {
    testWidgets('A1: pull on a short list reads page 0, the indicator leaves '
        '(fails: $fails)', (t) async {
      final api = _Api();
      await _open(t, api);
      api.gate = Completer<void>();
      api.broken = fails;
      await _pull(t);
      expect(api.asked, [(0, null)]);
      expect(_spinner, findsOneWidget);
      api.gate!.complete();
      await settle(t);
      expect(_spinner, findsNothing);
      await drain(t);
    });
  }

  testWidgets('A1: pull on the empty state', (t) async {
    final api = _Api(0);
    await _open(t, api);
    api.all = [client('n', 'Online')];
    await _pull(t);
    expect(api.asked, [(0, null)]);
    expect(find.text('Online'), findsOneWidget);
    await drain(t);
  });

  testWidgets('A1: pull in the search results keeps the text', (t) async {
    final api = _Api();
    await _open(t, api);
    await t.enterText(find.byType(TextField), 'Client 1');
    await settle(t, 6);
    api.asked.clear();
    await _pull(t);
    expect(api.asked, [(0, 'Client 1')]);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text,
        'Client 1');
    await drain(t);
  });

  testWidgets('A2: resume reads page 0 quietly, the scroll stays', (t) async {
    final api = _Api(20);
    await _open(t, api);
    await t.drag(find.byType(CustomScrollView), const Offset(0, -150));
    await settle(t);
    final scroll =
        t.widget<CustomScrollView>(find.byType(CustomScrollView)).controller!;
    final at = scroll.offset;
    expect(at, greaterThan(0));
    api.gate = Completer<void>();
    api.all = [
      client('n', 'Online'),
      client('c1', 'Client 1', visits: 9),
      ...api.all.skip(2),
    ];
    await _resume(t);
    expect(api.asked, [(0, null)]);
    expect(find.text('Client 0'), findsOneWidget);
    expect(_skeleton, findsNothing);
    api.gate!.complete();
    await settle(t);
    expect(find.text('Online'), findsOneWidget);
    expect(find.text('Client 0'), findsNothing);
    expect(find.textContaining(RegExp(r'^9\svizit')), findsOneWidget);
    expect(scroll.offset, at);
    await drain(t);
  });

  testWidgets('A3: a failed quiet read changes nothing; the next return tries '
      'again', (t) async {
    final api = _Api();
    final c = await _open(t, api);
    final before = c.read(clientsListProvider).requireValue;
    api.broken = true;
    await _resume(t);
    expect(c.read(clientsListProvider).requireValue, same(before));
    expect(c.read(clientsListProvider).hasError, isFalse);
    expect(find.text('Client 0'), findsOneWidget);
    api.broken = false;
    api.all = [client('n', 'Online')];
    await _resume(t);
    expect(api.asked, [(0, null), (0, null)]);
    expect(find.text('Online'), findsOneWidget);
    await drain(t);
  });

  testWidgets('A4: another tab → no read', (t) async {
    final api = _Api();
    await _open(t, api, selected: false);
    await _resume(t);
    expect(api.asked, isEmpty);
    await drain(t);
  });

  testWidgets('A4: next pages loaded → no read', (t) async {
    final api = _Api(30);
    final c = await _open(t, api);
    unawaited(c.read(clientsListProvider.notifier).loadMore());
    await settle(t);
    api.asked.clear();
    await _resume(t);
    expect(api.asked, isEmpty);
    await drain(t);
  });

  testWidgets('A4: loading or error → no read', (t) async {
    final api = _Api();
    final c = await _open(t, api);
    api.gate = Completer<void>();
    api.broken = true;
    c.invalidate(clientsListProvider);
    await t.pump();
    await _resume(t);
    expect(api.asked, hasLength(1)); // the reload itself
    api.gate!.complete();
    await settle(t);
    expect(c.read(clientsListProvider).hasError, isTrue);
    api.asked.clear();
    await _resume(t);
    expect(api.asked, isEmpty);
    await drain(t);
  });

  for (final change in ['query', 'reload', 'delete', 'next page']) {
    testWidgets('A5: a late quiet answer is dropped after: $change', (t) async {
      final api = _Api(30);
      final c = await _open(t, api);
      final old = api.gate = Completer<void>();
      api.all = [client('n', 'Online'), ...api.all];
      await _resume(t);
      api.gate = null;
      api.all = [for (var i = 0; i < 30; i++) client('c$i', 'Client $i')];
      final list = c.read(clientsListProvider.notifier);
      switch (change) {
        case 'query':
          c.read(clientsQueryProvider.notifier).state = 'Client 2';
        case 'reload':
          c.invalidate(clientsListProvider);
        case 'delete':
          list.remove('c0');
        case 'next page':
          unawaited(list.loadMore());
      }
      await settle(t);
      final now = c.read(clientsListProvider).requireValue;
      old.complete();
      await settle(t);
      expect(c.read(clientsListProvider).requireValue, same(now));
      await drain(t);
    });
  }

  testWidgets('A6: resumed several times → one request', (t) async {
    final api = _Api()..gate = null;
    await _open(t, api);
    api.gate = Completer<void>();
    await _resume(t, 3);
    await _resume(t);
    expect(api.asked, [(0, null)]);
    api.gate!.complete();
    await settle(t);
    await drain(t);
  });
}
