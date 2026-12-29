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

import 'fake_backend.dart';

/// TECH-64 M-10: what turns «İnternet bağlantısı yoxdur» on and off.
void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  /// Path = the `DioExceptionType` name, or a status code.
  // Made-up requests: the path names the answer (/404, /receiveTimeout).
  final backend = FakeBackend(checkContract: false, (o) async {
    final what = o.path.substring(1);
    final status = int.tryParse(what);
    if (status != null) return (status, status < 400 ? <String, Object>{} : err('X'));
    throw DioException(
        requestOptions: o, type: DioExceptionType.values.byName(what));
  });

  for (final (path, flag) in [
    ('connectionError', true),
    ('connectionTimeout', true),
    ('unknown', true),
    ('receiveTimeout', null),
    ('sendTimeout', null),
    ('cancel', null),
    ('badCertificate', null),
    ('200', false),
    ('404', false),
    ('500', false),
  ]) {
    test('$path → ${flag ?? 'no change'}', () async {
      final calls = <bool>[];
      final dio = buildApiDio(
          store: SessionStore(),
          onSessionExpired: () async {},
          onOffline: calls.add,
          adapter: backend,
          debug: false);
      await dio.get<Object>('/$path').then((_) {}, onError: (_) {});
      expect(calls, [if (flag != null) flag]);
    });
  }

  testWidgets('the banner follows the connection, not a slow answer; '
      'onBackOnline runs once per real return', (tester) async {
    late WidgetRef ref;
    var back = 0;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        apiClientProvider.overrideWith((ref) => buildApiDio(
            store: SessionStore(),
            onSessionExpired: () async {},
            onOffline: (v) => ref.read(offlineProvider.notifier).state = v,
            adapter: backend,
            debug: false)),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('az'),
        builder: (_, child) => OfflineBanner(child: child!),
        home: Consumer(builder: (_, r, __) {
          ref = r;
          onBackOnline(r, () => back++);
          return const SizedBox();
        }),
      ),
    ));
    Future<void> ask(String path, {required bool banner, required int returns}) async {
      ref.read(apiClientProvider).get<Object>('/$path').ignore();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      expect(find.text('İnternet bağlantısı yoxdur'),
          banner ? findsOneWidget : findsNothing,
          reason: path);
      expect(back, returns, reason: path);
    }

    await ask('200', banner: false, returns: 0);
    await ask('receiveTimeout', banner: false, returns: 0);
    await ask('200', banner: false, returns: 0);
    await ask('connectionError', banner: true, returns: 0);
    await ask('receiveTimeout', banner: true, returns: 0);
    await ask('connectionTimeout', banner: true, returns: 0);
    await ask('200', banner: false, returns: 1);
    await ask('receiveTimeout', banner: false, returns: 1);
    await ask('200', banner: false, returns: 1);
  });
}
