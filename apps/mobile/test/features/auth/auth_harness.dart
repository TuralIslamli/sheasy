import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/auth/presentation/sign_in_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api/fake_backend.dart';
import '../../test_me.dart';

const legalV1 = {'termsVersion': '2026-12-01', 'privacyPolicyVersion': '2026-12-01'};

const challenge = {
  'challengeId': '00000000-0000-0000-0000-0000000000c1',
  'expiresInSeconds': 600,
  'resendAvailableInSeconds': 60,
};

Map<String, Object> session({bool isNewUser = false}) =>
    {...tokens('acc-1', 'ref-1'), 'isNewUser': isNewUser};

/// Hive is not initialised in widget tests: nothing is saved, nothing is found.
class NoDiskCache extends SecureCache {
  @override
  Future<Box<T>> open<T>(String name) async => throw HiveError('no cache');
  @override
  Future<void> wipe() async {}
}

/// Default backend: legal OK, start 202, verify by [verify].
FakeBackend backend({
  Future<(int, Object)> Function(RequestOptions o)? legal,
  Future<(int, Object)> Function(RequestOptions o)? start,
  Future<(int, Object)> Function(RequestOptions o)? verify,
}) =>
    FakeBackend((o) async => switch (o.path) {
          '/v1/public/legal' => legal != null ? await legal(o) : (200, legalV1),
          '/v1/auth/email/start' =>
            start != null ? await start(o) : (202, challenge),
          '/v1/auth/email/verify' =>
            verify != null ? await verify(o) : (200, session()),
          _ => (404, err('NOT_FOUND')),
        });

Future<ProviderContainer> pumpAuth(
  WidgetTester tester,
  FakeBackend fake, {
  Widget home = const SignInScreen(),
  bool dark = true,
  Map<String, String> secure = const {},
  MeResponse? me,
  Size size = const Size(390, 844),
  List<Override> overrides = const [],
  Locale locale = const Locale('az'),
}) async {
  initBakuTime();
  // A phone-sized surface (the default 800 × 600 is landscape).
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'sheasy_dark': dark});
  FlutterSecureStorage.setMockInitialValues(Map.of(secure));
  await tester.pumpWidget(ProviderScope(
    overrides: [
      apiClientProvider.overrideWith((ref) => buildApiDio(
            store: ref.watch(sessionStoreProvider),
            onSessionExpired: () async {},
            adapter: fake,
            debug: false,
          )),
      meProvider.overrideWith((ref) async => me ?? onboardedMe),
      secureCacheProvider.overrideWithValue(NoDiskCache()),
      ...overrides,
    ],
    child: MaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    ),
  ));
  await settle(tester);
  return ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
}

/// pumpAndSettle cannot be used with running countdowns / spinners.
Future<void> settle(WidgetTester tester, [int frames = 10]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Lets every running countdown and timer finish before the test ends.
Future<void> drain(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(hours: 2));
}

Finder textContaining(String s) => find.textContaining(s, findRichText: true);
