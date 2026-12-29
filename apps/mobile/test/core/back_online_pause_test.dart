import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/navigation/offline_banner.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/session_store.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import 'api/fake_backend.dart';

final _data = FutureProvider.family<int, String>((ref, name) async {
  await ref.watch(apiClientProvider).get<Object>('/$name');
  return 1;
});

/// As every screen of the app: reloads when back online if it has failed.
class _Screen extends ConsumerWidget {
  const _Screen(this.name);
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(_data(name));
    onBackOnline(ref, () {
      if (data.hasError && !data.isLoading) ref.invalidate(_data(name));
    });
    return TextButton(
        onPressed: () => ref.invalidate(_data(name)), child: Text('retry $name'));
  }
}

/// TECH-111: the screens reload at most every 10 s when the connection flaps.
void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  late bool online;
  late ProviderContainer c;
  late FakeBackend api;
  late NavigatorState nav;

  int asked(String name) => api.requests.where((r) => r.path == '/$name').length;

  Future<void> wait(WidgetTester t, int ms) async {
    for (var i = 0; i < ms; i += 100) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  /// Any request that shows the connection as it is now.
  Future<void> ping(WidgetTester t, {required bool up}) async {
    online = up;
    c.read(apiClientProvider).get<Object>('/ping').ignore();
    await wait(t, 200);
    expect(find.text('İnternet bağlantısı yoxdur'),
        up ? findsNothing : findsOneWidget); // the strip never waits
  }

  /// [screens] one above the other, opened without a connection.
  Future<void> open(WidgetTester t, {List<String> screens = const ['a']}) async {
    online = false;
    api = FakeBackend(checkContract: false, (o) async {
      if (!online) {
        throw DioException.connectionError(requestOptions: o, reason: 'offline');
      }
      return (200, <String, Object>{});
    });
    await t.pumpWidget(ProviderScope(
      overrides: [
        apiClientProvider.overrideWith((ref) => buildApiDio(
            store: SessionStore(),
            onSessionExpired: () async {},
            onOffline: (v) => ref.read(offlineProvider.notifier).state = v,
            adapter: api,
            debug: false)),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('az'),
        builder: (_, child) => OfflineBanner(child: child!),
        home: _Screen(screens.first),
      ),
    ));
    nav = t.state(find.byType(Navigator));
    c = ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
    for (final s in screens.skip(1)) {
      nav.push(MaterialPageRoute<void>(builder: (_) => _Screen(s)));
      await wait(t, 500);
    }
    await wait(t, 200);
  }

  /// Back online once (the first reload), then [name] fails again: 400 ms of
  /// the pause have passed.
  Future<void> failAgain(WidgetTester t, {String name = 'a'}) async {
    await ping(t, up: true);
    online = false;
    c.invalidate(_data(name));
    await wait(t, 200);
    expect(c.read(offlineProvider), isTrue);
  }

  testWidgets('AC1: the first time back: at once, one request', (t) async {
    await open(t);
    expect(asked('a'), 1);
    await ping(t, up: true);
    expect(asked('a'), 2);
    await wait(t, 20000);
    expect(asked('a'), 2);
  });

  testWidgets('AC2: flapping within the pause: one request at its end, '
      'and the next pause starts there', (t) async {
    await open(t);
    await failAgain(t);
    final before = asked('a');
    for (var i = 0; i < 4; i++) {
      await ping(t, up: true);
      await ping(t, up: false);
    }
    await ping(t, up: true); // 2,2 s of the pause
    await wait(t, 7500);
    expect(asked('a'), before);
    await wait(t, 500);
    expect(asked('a'), before + 1);

    online = false;
    c.invalidate(_data('a'));
    await wait(t, 200);
    await ping(t, up: true);
    await wait(t, 9000);
    expect(asked('a'), before + 2);
    await wait(t, 1000);
    expect(asked('a'), before + 3);
  });

  testWidgets('AC3: no connection at the end of the pause: later at once',
      (t) async {
    await open(t);
    await failAgain(t);
    await ping(t, up: true);
    await ping(t, up: false);
    final before = asked('a');
    await wait(t, 15000);
    expect(asked('a'), before);
    await ping(t, up: true);
    expect(asked('a'), before + 1);
  });

  testWidgets('AC4: a retry by hand neither waits nor moves the pause', (t) async {
    await open(t);
    await failAgain(t);
    await ping(t, up: true);
    final before = asked('a');
    online = false;
    await t.tap(find.text('retry a'));
    await wait(t, 200);
    expect(asked('a'), before + 1);
    await ping(t, up: true);
    await wait(t, 9300); // 10 s since the first reload, not since the retry
    expect(asked('a'), before + 2);
  });

  testWidgets('AC5: three screens in the stack: each once, a loaded one not; '
      'one closed during the pause not either', (t) async {
    await open(t, screens: ['a', 'b', 'c', 'd']);
    online = true;
    c.invalidate(_data('d')); // loads, and the connection is back by that
    await wait(t, 300);
    expect([for (final s in 'abcd'.split('')) asked(s)], [2, 2, 2, 2]);

    online = false;
    c
      ..invalidate(_data('c'))
      ..invalidate(_data('d'));
    await wait(t, 200);
    await ping(t, up: true);
    nav.pop();
    await wait(t, 11000);
    expect([for (final s in 'abcd'.split('')) asked(s)], [2, 2, 4, 3]);
  });

  testWidgets('AC7: what waits is dropped with the account; the count starts '
      'over', (t) async {
    await open(t);
    await failAgain(t);
    await ping(t, up: true);
    final before = asked('a');
    c.read(accountEpochProvider.notifier).state++;
    await wait(t, 12000);
    expect(asked('a'), before);

    await ping(t, up: false);
    await failAgain(t); // that return is the first one of the new account
    expect(asked('a'), before + 2);
    c.read(accountEpochProvider.notifier).state++;
    await ping(t, up: true);
    expect(asked('a'), before + 3); // no pause left from the account before
  });

  for (final still in [true, false]) {
    testWidgets('rule 11: not in the background; after the return, online: $still',
        (t) async {
      void go(List<AppLifecycleState> to) =>
          to.forEach(t.binding.handleAppLifecycleStateChanged);
      const away = [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ];
      const back = [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ];
      await open(t);
      await failAgain(t);
      await ping(t, up: true);
      final before = asked('a');
      go(away);
      await t.pump(const Duration(seconds: 12));
      expect(asked('a'), before);
      if (!still) c.read(offlineProvider.notifier).state = true;
      go(back);
      await wait(t, 200);
      expect(asked('a'), before + (still ? 1 : 0));
    });
  }
}
