import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/app.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/storage/session_store.dart';
import 'package:sheasy/features/auth/login/login_flow.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_me.dart';

class _NoDiskCache extends SecureCache {
  bool wiped = false;
  @override
  Future<void> wipe() async => wiped = true;
}

Future<ProviderContainer> _pumpApp(WidgetTester tester, _NoDiskCache cache,
    {bool dark = true}) async {
  SharedPreferences.setMockInitialValues({'sheasy_dark': dark});
  FlutterSecureStorage.setMockInitialValues({
    SessionStore.accessTokenKey: 'a',
    SessionStore.refreshTokenKey: 'r',
  });
  await tester.pumpWidget(ProviderScope(
    overrides: [meOverride, secureCacheProvider.overrideWithValue(cache)],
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
  testWidgets('session expired → Login opens with session_expired, '
      'tokens and cache are wiped', (tester) async {
    final cache = _NoDiskCache();
    final container = await _pumpApp(tester, cache);
    expect(find.byType(LoginFlow), findsNothing);

    await tester.runAsync(() => container.read(sessionProvider.notifier).expire());
    expect(container.read(sessionProvider), SessionStatus.expired);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(LoginFlow), findsOneWidget);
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
