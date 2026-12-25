// TECH-113: the next page of «Müştərilər» comes whenever the list end is in
// sight, not only after a scroll. AC1 is in batch8_qa_test.dart.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/features/clients/presentation/clients_screen.dart';

import '../../core/api/fake_backend.dart';
import '../auth/auth_harness.dart';
import 'clients_test.dart' show client;

const _retry = 'Yenidən cəhd et';

/// 45 clients, 20 per page.
class _Api {
  _Api([int count = 45])
      : all = [for (var i = 0; i < count; i++) client('c$i', 'Client $i')];

  List<Map<String, Object?>> all;

  /// Every page asked for, with its search text.
  final asked = <(int, String?)>[];

  /// Holds back the answers of a page.
  final gates = <int, Completer<void>>{};

  /// Pages that answer 500, and pages that answer empty.
  final broken = <int>{};
  final empty = <int>{};

  List<int> get pages => [for (final (p, _) in asked) p];

  late final fake = FakeBackend((o) async {
    final page = int.parse(o.uri.queryParameters['page'] ?? '0');
    final query = o.uri.queryParameters['query'];
    asked.add((page, query));
    await gates[page]?.future;
    if (broken.contains(page)) return (500, err('INTERNAL'));
    return (
      200,
      {
        'items':
            empty.contains(page) ? [] : all.skip(page * 20).take(20).toList(),
        'page': page,
        'size': 20,
        'totalItems': all.length,
      }
    );
  });
}

Future<ProviderContainer> _open(WidgetTester t, _Api api,
    {Size size = const Size(390, 844)}) async {
  final c = await pumpAuth(t, api.fake,
      size: size, home: const Scaffold(body: ClientsScreen()));
  await settle(t, 6);
  return c;
}

Future<void> _toEnd(WidgetTester t) async {
  await t.drag(find.byType(CustomScrollView), const Offset(0, -5000));
  await settle(t, 6);
}

/// Opening the tab reloads the list.
Future<void> _reload(WidgetTester t, ProviderContainer c) async {
  c.read(mainTabIndexProvider.notifier).state = clientsTabIndex;
  await t.pump();
}

/// The skeleton row under the list.
final _indicator =
    find.byWidgetPredicate((w) => '${w.runtimeType}' == '_SkeletonRow');

int _count(ProviderContainer c) =>
    c.read(clientsListProvider).requireValue.items.length;

void main() {
  testWidgets('AC2: a failed reload → no indicator, no page; after the retry '
      'page 1 at the end', (t) async {
    final api = _Api();
    final c = await _open(t, api);
    api.gates[0] = Completer<void>();
    api.broken.add(0);
    api.asked.clear();
    await _reload(t, c);
    await _toEnd(t);
    expect(api.pages, [0]); // nothing but the reload while it runs
    api.gates[0]!.complete();
    await settle(t);
    expect(api.pages, [0]);
    expect(_indicator, findsNothing);
    api.broken.clear();
    await t.ensureVisible(find.text(_retry)); // the notice over the list, D-300
    await t.pump();
    await t.tap(find.text(_retry));
    await settle(t);
    await _toEnd(t);
    expect(api.pages, [0, 0, 1]);
    await drain(t);
  });

  testWidgets('AC3: scroll, rebuilds and the reload answer at the end: page 1 '
      'once', (t) async {
    final api = _Api();
    final c = await _open(t, api);
    api.gates[0] = Completer<void>();
    api.gates[1] = Completer<void>();
    api.asked.clear();
    await _reload(t, c);
    await _toEnd(t);
    api.gates[0]!.complete();
    await settle(t);
    await _toEnd(t);
    t.view.physicalSize = const Size(390, 900); // a rebuild
    await settle(t);
    expect(api.pages, [0, 1]);
    expect(_indicator, findsOneWidget);
    api.gates[1]!.complete();
    await settle(t);
    expect(_count(c), 40);
    expect(_indicator, findsNothing);
    await drain(t);
  });

  testWidgets('AC4: a failed page is asked again only by «retry»', (t) async {
    final api = _Api()..broken.add(1);
    final c = await _open(t, api);
    await _toEnd(t);
    expect(api.pages, [0, 1]);
    expect(_indicator, findsNothing);
    await t.pump(const Duration(seconds: 5));
    await t.drag(find.byType(CustomScrollView), const Offset(0, 300));
    await _toEnd(t);
    expect(api.pages, [0, 1]);
    api.broken.clear();
    await t.tap(find.text(_retry));
    await settle(t);
    expect(api.pages, [0, 1, 1]);
    expect(_count(c), 40);
    await drain(t);
  });

  testWidgets('rule 4: back online asks for the failed page once', (t) async {
    final api = _Api()..broken.add(1);
    final c = await _open(t, api);
    await _toEnd(t);
    final offline = c.read(offlineProvider.notifier);
    for (final answers in [false, true]) {
      await t.pump(BackOnlineNotifier.pause); // TECH-111
      api.asked.clear();
      if (answers) api.broken.clear();
      offline.state = true;
      await settle(t);
      expect(api.pages, isEmpty);
      offline.state = false;
      await settle(t);
      expect(api.pages, [1]);
    }
    expect(_count(c), 40);
    await drain(t);
  });

  for (final page in [0, 1]) {
    testWidgets('AC5: page $page is empty, totalItems 45: the paging is over',
        (t) async {
      final api = _Api()..empty.add(page);
      await _open(t, api, size: const Size(390, 2000));
      await _toEnd(t);
      expect(api.pages, [for (var i = 0; i <= page; i++) i]);
      expect(_indicator, findsNothing);
      await drain(t);
    });
  }

  testWidgets('AC6: 20 rows fit the screen: the pages come without a scroll',
      (t) async {
    final api = _Api();
    final c = await _open(t, api, size: const Size(390, 2000));
    await settle(t);
    expect(api.pages, [0, 1]);
    expect(_count(c), 40);
    await drain(t);
  });

  testWidgets('rule 1: the screen grows → the next page', (t) async {
    final api = _Api();
    await _open(t, api);
    expect(api.pages, [0]);
    t.view.physicalSize = const Size(390, 2000);
    await settle(t);
    expect(api.pages, [0, 1]);
    await drain(t);
  });

  testWidgets('AC7: 21 clients, one deleted: the last is seen without a scroll',
      (t) async {
    final api = _Api(21);
    final c = await _open(t, api);
    await _toEnd(t);
    expect(_count(c), 21);
    api.all = [...api.all]..removeAt(3);
    // As the client card does after a delete.
    c.read(clientsListProvider.notifier).remove('c3');
    c.invalidate(clientsListProvider);
    await settle(t);
    expect(_count(c), 20);
    expect(find.text('Client 20').hitTestable(), findsOneWidget);
    await drain(t);
  });

  testWidgets('AC8: exactly 20 clients: page 1 is not asked for', (t) async {
    final api = _Api(20);
    await _open(t, api);
    await _toEnd(t);
    expect(api.pages, [0]);
    await drain(t);
  });

  testWidgets('AC8: a new search while a page is on the way: the old answer is '
      'dropped, the new list pages by itself', (t) async {
    final api = _Api();
    final c = await _open(t, api, size: const Size(390, 2000));
    final old = api.gates[1] = Completer<void>();
    c.invalidate(clientsListProvider);
    await settle(t);
    api.asked.clear();
    api.gates[1] = Completer<void>(); // the new list's page 1
    c.read(clientsQueryProvider.notifier).state = 'Client';
    await settle(t);
    expect(api.asked, [(0, 'Client'), (1, 'Client')]);
    old.complete();
    await settle(t);
    expect(_count(c), 20);
    api.gates[1]!.complete();
    await settle(t);
    expect(_count(c), 40);
    await drain(t);
  });

  testWidgets('rule 6: a page dropped by a reload leaves no indicator',
      (t) async {
    final api = _Api()..gates[1] = Completer<void>();
    final c = await _open(t, api);
    await _toEnd(t);
    expect(_indicator, findsOneWidget);
    api.gates[0] = Completer<void>();
    c.invalidate(clientsListProvider);
    await t.pump();
    api.gates[1]!.complete();
    await settle(t);
    expect(_indicator, findsNothing);
    api.gates[0]!.complete();
    await settle(t);
    await drain(t);
  });

  testWidgets('a hidden tab asks for no page', (t) async {
    final api = _Api();
    final shown = ValueNotifier(1);
    addTearDown(shown.dispose);
    final c = await pumpAuth(t, api.fake,
        size: const Size(390, 2000),
        home: Scaffold(
          body: ValueListenableBuilder(
            valueListenable: shown,
            builder: (_, i, __) => IndexedStack(
                index: i, children: const [ClientsScreen(), SizedBox()]),
          ),
        ));
    await settle(t);
    expect(api.pages, [0]);
    c.invalidate(clientsListProvider);
    await settle(t);
    expect(api.pages, [0, 0]);
    shown.value = 0;
    await settle(t);
    expect(api.pages, [0, 0, 1]);
    await drain(t);
  });
}
