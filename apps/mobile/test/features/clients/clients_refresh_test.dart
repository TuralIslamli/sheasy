// TECH-143 A: «Müştərilər» is read again by a pull and on return to the app.
import 'dart:async';

import 'package:dio/dio.dart' show Dio, DioException;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart' show AuthTokensResponse, ClientPage;
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/features/clients/data/clients_repository.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/features/clients/presentation/clients_screen.dart';

import '../../core/api/fake_backend.dart';
import '../../core/widgets/visual_check.dart';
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
  bool offline = false;

  late final fake = FakeBackend((o) async {
    final page = int.parse(o.uri.queryParameters['page'] ?? '0');
    final q = o.uri.queryParameters['query'];
    asked.add((page, q));
    if (offline) {
      throw DioException.connectionError(requestOptions: o, reason: 'x');
    }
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

class _FailingRepository extends ClientsRepository {
  _FailingRepository() : super(Dio());
  final answer = Completer<ClientPage>();
  int asked = 0;

  @override
  Future<ClientPage> list({String? query, int page = 0}) {
    asked++;
    return answer.future;
  }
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

  testWidgets('A4: loading → no read', (t) async {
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

  testWidgets('a quiet answer of the last account does not reach the next one',
      (t) async {
    final api = _Api();
    final c = await _open(t, api);
    final old = api.gate = Completer<void>();
    api.all = [client('x', 'Foreign')];
    await _resume(t);
    expect(api.asked, hasLength(1));
    // As the sign-out and the next sign-in do.
    final store = c.read(sessionStoreProvider);
    await store.clearSession();
    await store.startSession(const AuthTokensResponse(
        accessToken: 'b',
        refreshToken: 'b',
        tokenType: 'Bearer',
        expiresInSeconds: 900,
        refreshExpiresInSeconds: 9000));
    api
      ..gate = null
      ..all = [client('n', 'Mine')];
    c.invalidate(clientsListProvider);
    await settle(t);
    old.complete();
    await settle(t);
    expect(find.text('Mine'), findsOneWidget);
    expect(find.text('Foreign'), findsNothing);
    await drain(t);
  });

  group('D-300: the reload failed with something on the screen', () {
    final notice = find.byType(StaleNotice);
    final retry = find.text('Yenidən cəhd et');
    final error = find.byType(StateMessage);

    Future<void> reopen(WidgetTester t, ProviderContainer c) async {
      final tab = c.read(mainTabIndexProvider.notifier);
      tab.state = 0;
      await t.pump();
      tab.state = clientsTabIndex;
      await settle(t);
    }

    for (final by in ['pull', 'tab']) {
      testWidgets('$by: the rows and one notice under the search; retry: '
          'inactive while it runs, fails → stays, succeeds → gone', (t) async {
        final api = _Api();
        final c = await _open(t, api);
        api.broken = true;
        by == 'pull' ? await _pull(t) : await reopen(t, c);
        await settle(t);
        void expectNotice() {
          expect(notice, findsOneWidget);
          expect(retry, findsOneWidget);
          expect(error, findsNothing);
          expect(find.text('Client 0'), findsOneWidget);
          expect(find.byType(SnackBar), findsNothing);
        }

        expect(api.asked, [(0, null)]);
        expectNotice();
        expect(t.getTopLeft(notice).dy,
            greaterThan(t.getBottomLeft(find.byType(TextField)).dy));
        expect(t.getBottomLeft(notice).dy,
            lessThan(t.getTopLeft(find.text('Client 0')).dy));

        api.gate = Completer<void>();
        await t.tap(retry);
        await t.pump();
        await t.tap(retry);
        await settle(t, 2);
        expect(api.asked, hasLength(2));
        expect(_skeleton, findsNothing);
        expectNotice();
        api.gate!.complete();
        await settle(t);
        expectNotice();

        api
          ..gate = null
          ..broken = false
          ..all = [client('n', 'Online')];
        await t.tap(retry);
        await settle(t);
        expect(notice, findsNothing);
        expect(find.text('Online'), findsOneWidget);
        await drain(t);
      });
    }

    testWidgets('a pull repeats it: fails → the notice stays, succeeds → gone',
        (t) async {
      final api = _Api()..broken = false;
      await _open(t, api);
      api.broken = true;
      await _pull(t);
      await _pull(t);
      expect(api.asked, hasLength(2));
      expect(notice, findsOneWidget);
      api.broken = false;
      await _pull(t);
      expect(api.asked, hasLength(3));
      expect(notice, findsNothing);
      expect(find.text('Client 0'), findsOneWidget);
      await drain(t);
    });

    testWidgets('the empty state stays too', (t) async {
      final api = _Api(0);
      await _open(t, api);
      api.broken = true;
      await _pull(t);
      expect(notice, findsOneWidget);
      expect(find.text('Hələ müştəri yoxdur'), findsOneWidget);
      await drain(t);
    });

    testWidgets('the first load failed → the error screen; a pull repeats it; '
        'a return to the app does not', (t) async {
      final api = _Api()..broken = true;
      await _open(t, api);
      expect(error, findsOneWidget);
      expect(notice, findsNothing);
      await _resume(t);
      expect(api.asked, isEmpty);
      await _pull(t);
      expect(api.asked, [(0, null)]);
      expect(error, findsOneWidget);
      api.broken = false;
      await _pull(t);
      expect(error, findsNothing);
      expect(find.text('Client 0'), findsOneWidget);
      await drain(t);
    });

    for (final fails in [true, false]) {
      testWidgets('return to the app: one request (fails: $fails)', (t) async {
        final api = _Api();
        await _open(t, api);
        api.broken = true;
        await _pull(t);
        api
          ..asked.clear()
          ..broken = fails
          ..gate = Completer<void>();
        await _resume(t, 3);
        await _resume(t);
        expect(api.asked, [(0, null)]);
        expect(find.text('Client 0'), findsOneWidget);
        api.gate!.complete();
        await settle(t);
        expect(api.asked, hasLength(1));
        expect(notice, fails ? findsOneWidget : findsNothing);
        await drain(t);
      });
    }

    testWidgets('no network: the return to the app brings it back with one '
        'request', (t) async {
      final api = _Api();
      final c = await pumpAuth(t, api.fake,
          home: const Scaffold(body: ClientsScreen()),
          overrides: [
            apiClientProvider.overrideWith((ref) => buildApiDio(
                  store: ref.watch(sessionStoreProvider),
                  onSessionExpired: () async {},
                  onOffline: (v) => ref.read(offlineProvider.notifier).state = v,
                  adapter: api.fake,
                  debug: false,
                )),
          ]);
      c.read(mainTabIndexProvider.notifier).state = clientsTabIndex;
      await settle(t, 6);
      api.offline = true;
      await _pull(t);
      expect(c.read(offlineProvider), isTrue);
      expect(notice, findsOneWidget);
      api
        ..offline = false
        ..asked.clear();
      await _resume(t);
      await settle(t);
      expect(api.asked, [(0, null)]);
      expect(notice, findsNothing);
      await drain(t);
    });

    testWidgets('in a search: the text and the scroll stay; a new search that '
        'fails → the error, not the rows of the old one', (t) async {
      final api = _Api(20);
      final c = await _open(t, api);
      await t.enterText(find.byType(TextField), 'Client');
      await settle(t, 6);
      await t.drag(find.byType(CustomScrollView), const Offset(0, -150));
      await settle(t);
      final scroll =
          t.widget<CustomScrollView>(find.byType(CustomScrollView)).controller!;
      final at = scroll.offset;
      expect(at, greaterThan(0));
      api.broken = true;
      await reopen(t, c);
      expect(notice, findsOneWidget);
      expect(scroll.offset, at);
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text,
          'Client');

      api.gate = Completer<void>();
      await t.enterText(find.byType(TextField), 'Client 1');
      await settle(t, 6);
      expect(find.text('Client 0'), findsOneWidget); // until the answer
      expect(error, findsNothing);
      api.gate!.complete();
      await settle(t);
      expect(error, findsOneWidget);
      expect(notice, findsNothing);
      expect(find.text('Client 0'), findsNothing);
      expect(find.byType(TextField), findsOneWidget);
      await drain(t);
    });

    testWidgets('a next page was loading or had failed: no indicator, no old '
        'error',
        (t) async {
      final api = _Api(30);
      final c = await _open(t, api);
      final page = api.gate = Completer<void>();
      unawaited(c.read(clientsListProvider.notifier).loadMore());
      await settle(t, 2);
      expect(_skeleton, findsOneWidget);
      api
        ..gate = null
        ..broken = true;
      c.invalidate(clientsListProvider);
      await settle(t);
      page.complete();
      await settle(t);
      expect(notice, findsOneWidget);
      expect(_skeleton, findsNothing);

      api.broken = false;
      await t.tap(retry.first);
      await settle(t);
      api.broken = true;
      unawaited(c.read(clientsListProvider.notifier).loadMore());
      await settle(t);
      expect(c.read(clientsListProvider).requireValue.moreError, isA<ApiError>());
      c.invalidate(clientsListProvider);
      await settle(t);
      expect(notice, findsOneWidget);
      expect(retry, findsNWidgets(2)); // the notice and the end of the list
      await drain(t);
    });

    testWidgets('more pages on the server: the error at the end too; its retry '
        'reads page 0; fails → both stay, succeeds → both gone', (t) async {
      final api = _Api(45);
      final c = await _open(t, api);
      api.broken = true;
      await reopen(t, c);
      await t.drag(find.byType(CustomScrollView), const Offset(0, -5000));
      await settle(t);
      final text = find.text('Qalan müştəriləri yükləmək alınmadı');
      final atEnd = retry.hitTestable();
      expect(atEnd, findsOneWidget);
      expect(notice.hitTestable(), findsNothing);
      expect(api.asked, [(0, null)]);

      for (final fails in [true, false]) {
        api
          ..broken = fails
          ..gate = Completer<void>()
          ..asked.clear();
        await t.tap(atEnd);
        await t.pump();
        await t.tap(atEnd, warnIfMissed: false);
        await settle(t, 2);
        expect(api.asked, [(0, null)]);
        expect(text, findsOneWidget);
        expect(notice, findsOneWidget);
        expect(_skeleton, findsNothing);
        api.gate!.complete();
        api.gate = null;
        await settle(t, 1);
        if (fails) {
          await settle(t);
          expect(text, findsOneWidget);
          expect(notice, findsOneWidget);
        }
      }
      await settle(t);
      expect(text, findsNothing);
      expect(notice, findsNothing);
      expect(api.asked, [(0, null), (1, null)]); // the end is in sight
      await drain(t);
    });

    for (final lang in ['az', 'ru', 'en']) {
      testWidgets('320, ×2, $lang: whole, inside the screen', (t) async {
        useTextScale(t, 2);
        final api = _Api();
        final c = await pumpAuth(t, api.fake,
            size: const Size(320, 1200),
            locale: Locale(lang),
            home: const Scaffold(body: ClientsScreen()));
        await loadInter(t);
        api.broken = true;
        c.invalidate(clientsListProvider);
        await settle(t);
        final box = t.getRect(notice);
        expect(box.left, greaterThanOrEqualTo(0));
        expect(box.right, lessThanOrEqualTo(320));
        expectNotCut(t, notice);
        expect(t.takeException(), isNull);
        await drain(t);
      });
    }
  });

  group('TECH-150: what is empty is told by the answer on the screen', () {
    final none = find.text('Heç nə tapılmadı');
    final noClients = find.text('Hələ müştəri yoxdur');
    final field = find.byType(TextField);

    for (final (name, left) in [('Zz', 'nothing found'), ('Client 1', 'rows')]) {
      testWidgets('the search is cleared: $left and the field stay until the '
          'answer; it fails → the error under the field', (t) async {
        final api = _Api();
        await _open(t, api);
        await t.enterText(field, name);
        await settle(t, 6);
        final shown = name == 'Zz' ? none : find.text('Client 1');
        void expectBefore() {
          expect(find.descendant(of: find.byType(ClientsScreen), matching: field),
              findsOneWidget);
          expect(noClients, findsNothing);
          expect(name == 'Zz' ? none : find.text('Client 1').last, findsOneWidget);
        }

        expect(shown, findsWidgets);
        for (final fails in [true, false]) {
          api
            ..broken = fails
            ..gate = Completer<void>();
          await t.enterText(field, '');
          await settle(t, 6);
          expectBefore();
          api.gate!.complete();
          api.gate = null;
          await settle(t);
          expect(field, findsOneWidget);
          expect(noClients, findsNothing);
          if (!fails) {
            expect(find.text('Client 0'), findsOneWidget);
            break;
          }
          expect(find.byType(StateMessage), findsOneWidget);
          expect(find.byType(StaleNotice), findsNothing);
          api.broken = false;
          await t.enterText(field, name);
          await settle(t, 6);
        }
        await drain(t);
      });
    }

    testWidgets('no clients at all: the text without the field, as before',
        (t) async {
      await _open(t, _Api(0));
      expect(noClients, findsOneWidget);
      expect(field, findsNothing);
      await drain(t);
    });
  });

  group('TECH-155: after the error screen no rows without an answer', () {
    final error = find.byType(StateMessage);
    final notice = find.byType(StaleNotice);
    final field = find.byType(TextField);
    final leyla = find.text('Leyla Məmmədova');
    final kamran = find.text('Kamran');

    Future<_Api> open(WidgetTester t) async {
      final api = _Api(0)
        ..all = [client('l', 'Leyla Məmmədova'), client('k', 'Kamran')];
      await _open(t, api);
      return api;
    }

    /// [frames] of the wait for an answer: the skeleton in each of them once
    /// the 300 ms pause is over, the rows of an earlier answer in none.
    Future<void> expectSkeleton(WidgetTester t, [int frames = 8]) async {
      for (var i = 0; i < frames; i++) {
        await t.pump(const Duration(milliseconds: 100));
        expect(leyla, findsNothing);
        expect(kamran, findsNothing);
        expect(notice, findsNothing);
        expect(field, findsOneWidget);
        if (i > 3) {
          expect(_skeleton, findsNWidgets(5));
          expect(find.bySemanticsLabel('Yüklənir'), findsOneWidget);
          expect(error, findsNothing);
        }
      }
    }

    void fail(_Api api, bool offline) =>
        offline ? api.offline = true : api.broken = true;
    void heal(_Api api) => api
      ..offline = false
      ..broken = false;

    /// «Ley» answered, «Ays» failed.
    Future<_Api> openFailed(WidgetTester t, bool offline) async {
      final api = await open(t);
      await t.enterText(field, 'Ley');
      await settle(t, 6);
      expect(leyla, findsOneWidget);
      fail(api, offline);
      await t.enterText(field, 'Ays');
      await settle(t, 6);
      expect(error, findsOneWidget);
      heal(api);
      return api;
    }

    for (final offline in [false, true]) {
      testWidgets('155-AC1: a new text (offline: $offline)', (t) async {
        final api = await openFailed(t, offline);
        api.gate = Completer<void>();
        await t.enterText(field, 'Kam');
        await expectSkeleton(t);
        expect(t.widget<TextField>(field).controller!.text, 'Kam');
        api.gate!.complete();
        await settle(t);
        expect(kamran, findsOneWidget);
        expect(leyla, findsNothing);
        await drain(t);
      });

      testWidgets('155-AC2: back to the text that had rows (offline: $offline)',
          (t) async {
        final api = await openFailed(t, offline);
        api
          ..broken = true
          ..gate = Completer<void>();
        await t.enterText(field, 'Ley');
        await expectSkeleton(t);
        api.gate!.complete();
        await settle(t);
        expect(error, findsOneWidget);
        expect(leyla, findsNothing);
        expect(notice, findsNothing);
        await drain(t);
      });
    }

    testWidgets('155-AC3: the field is cleared', (t) async {
      final api = await open(t);
      expect(leyla, findsOneWidget);
      api.broken = true;
      await t.enterText(field, 'Ays');
      await settle(t, 6);
      expect(error, findsOneWidget);
      api
        ..broken = false
        ..gate = Completer<void>();
      await t.enterText(field, '');
      await expectSkeleton(t);
      expect(find.text('Hələ müştəri yoxdur'), findsNothing);
      api.gate!.complete();
      await settle(t);
      expect(leyla, findsOneWidget);
      await drain(t);
    });

    for (final lateFails in [false, true]) {
      testWidgets('155-AC4: two texts, the first answers last '
          '(fails: $lateFails)', (t) async {
        final api = await openFailed(t, false);
        final first = api.gate = Completer<void>();
        api.broken = lateFails;
        await t.enterText(field, 'Ley');
        await expectSkeleton(t);
        final second = api.gate = Completer<void>();
        api.broken = false;
        await t.enterText(field, 'Kam');
        await expectSkeleton(t);
        if (lateFails) {
          first.complete();
          await expectSkeleton(t);
        }
        second.complete();
        await settle(t);
        expect(kamran, findsOneWidget);
        if (!lateFails) first.complete();
        await settle(t);
        expect(kamran, findsOneWidget);
        expect(leyla, findsNothing);
        await drain(t);
      });
    }

    testWidgets('155-AC5: no error before → the rows stay until the answer',
        (t) async {
      final api = await open(t);
      await t.enterText(field, 'Ley');
      await settle(t, 6);
      api.gate = Completer<void>();
      await t.enterText(field, 'Kam');
      await settle(t, 6);
      expect(leyla, findsOneWidget);
      expect(_skeleton, findsNothing);
      api.gate!.complete();
      await settle(t);
      expect(kamran, findsOneWidget);
      expect(leyla, findsNothing);
      await drain(t);
    });

    testWidgets('155-AC6: rows with the notice stay until the answer; it fails '
        '→ the error screen', (t) async {
      final api = await open(t);
      api.broken = true;
      await _pull(t);
      expect(notice, findsOneWidget);
      api.gate = Completer<void>();
      await t.enterText(field, 'Kam');
      await settle(t, 6);
      expect(leyla, findsOneWidget);
      expect(notice, findsNothing);
      expect(_skeleton, findsNothing);
      api.gate!.complete();
      await settle(t);
      expect(error, findsOneWidget);
      expect(leyla, findsNothing);
      await drain(t);
    });

    test('a reload is due when the first load fails: it is not started twice',
        () async {
      final repo = _FailingRepository();
      final c = ProviderContainer(
          overrides: [clientsRepositoryProvider.overrideWithValue(repo)]);
      addTearDown(c.dispose);
      // As the sign-in does: with no screen the reload waits for a reader.
      c.read(Provider((ref) => ref.invalidate(clientsListProvider)));
      expect(repo.asked, 1);
      repo.answer.completeError(const ApiError('INTERNAL'));
      await pumpEventQueue();
      expect(repo.asked, 1);
    });

    for (final by in ['retry', 'pull', 'network']) {
      testWidgets('155-AC7: $by → one request, no rows before the answer',
          (t) async {
        final api = await openFailed(t, false);
        final c = ProviderScope.containerOf(t.element(find.byType(ClientsScreen)));
        c.read(offlineProvider.notifier).state = by == 'network';
        await t.pump();
        api
          ..asked.clear()
          ..gate = Completer<void>();
        switch (by) {
          case 'retry':
            await t.tap(find.text('Yenidən cəhd et'));
          case 'pull':
            await _pull(t);
          case 'network':
            c.read(offlineProvider.notifier).state = false;
        }
        await settle(t, 3);
        expect(leyla, findsNothing);
        expect(_skeleton, findsNWidgets(5));
        api.gate!.complete();
        await settle(t);
        expect(api.asked, [(0, 'Ays')]);
        expect(leyla, findsNothing);
        await drain(t);
      });
    }
  });
}
