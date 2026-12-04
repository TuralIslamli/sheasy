import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/app.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/storage/session_store.dart';
import 'package:sheasy/features/auth/presentation/sign_in_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/api/fake_backend.dart';
import 'test_me.dart';

class _NoDiskCache extends SecureCache {
  bool wiped = false;
  @override
  Future<void> wipe() async => wiped = true;
}

Future<ProviderContainer> _pumpApp(WidgetTester tester, _NoDiskCache cache,
    {bool dark = true, bool signedIn = true}) async {
  SharedPreferences.setMockInitialValues({'sheasy_dark': dark});
  FlutterSecureStorage.setMockInitialValues({
    if (signedIn) SessionStore.accessTokenKey: 'a',
    if (signedIn) SessionStore.refreshTokenKey: 'r',
  });
  final legal = FakeBackend((o) async => (
        200,
        {'termsVersion': '2026-12-01', 'privacyPolicyVersion': '2026-12-01'}
      ));
  await tester.pumpWidget(ProviderScope(
    overrides: [
      meOverride,
      secureCacheProvider.overrideWithValue(cache),
      apiClientProvider.overrideWith((ref) => buildApiDio(
          store: ref.watch(sessionStoreProvider),
          onSessionExpired: () async {},
          adapter: legal,
          debug: false)),
    ],
    child: const SheasyApp(),
  ));
  await tester.pump(const Duration(seconds: 3)); // splash
  await tester.pump(const Duration(seconds: 1));
  return ProviderScope.containerOf(tester.element(find.byType(SheasyApp)));
}

Future<void> _drain(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
}

void main() {
  testWidgets('cold start without tokens → Sign-in without session_expired '
      '(Idrak, UI-20)', (tester) async {
    await _pumpApp(tester, _NoDiskCache(), signedIn: false);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text('Sessiyanın vaxtı bitib. Yenidən daxil olun'), findsNothing);
    await _drain(tester);
  });

  testWidgets('session expired → Sign-in opens with session_expired, '
      'tokens and cache are wiped', (tester) async {
    final cache = _NoDiskCache();
    final container = await _pumpApp(tester, cache);
    expect(find.byType(SignInScreen), findsNothing);

    await tester.runAsync(() => container.read(sessionProvider.notifier).expire());
    expect(container.read(sessionProvider), SessionStatus.expired);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text('Sessiyanın vaxtı bitib. Yenidən daxil olun'), findsOneWidget);
    expect(cache.wiped, isTrue);
    expect(await container.read(sessionStoreProvider).refreshToken(), isNull);
    await _drain(tester);
  });

  for (final dark in [true, false]) {
    testWidgets('offline banner shows and hides (dark: $dark)', (tester) async {
      final container = await _pumpApp(tester, _NoDiskCache(), dark: dark);
      const text = 'İnternet bağlantısı yoxdur';
      expect(find.text(text), findsNothing);

      container.read(offlineProvider.notifier).state = true;
      await tester.pump();
      expect(find.text(text), findsOneWidget);

      container.read(offlineProvider.notifier).state = false;
      await tester.pump();
      expect(find.text(text), findsNothing);
      await _drain(tester);
    });
  }
}
