import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/providers/plan_provider.dart';
import 'package:sheasy/core/storage/session_store.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/features/auth/domain/sign_in_providers.dart';
import 'package:sheasy/features/home/presentation/widgets/home_header.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/domain/working_hours_providers.dart';
import 'package:sheasy/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api/fake_backend.dart';
import '../../test_me.dart';
import '../online_booking/online_booking_harness.dart' show meJson;
import '../schedule/schedule_harness.dart' show dayOff;
import 'auth_harness.dart';

/// QA, PR #118: a second account must not see (and save) the first one's
/// working hours or plan after logout and sign-in.
void main() {
  test('sign in as A → logout → sign in as B: working hours are fetched '
      'again with B\'s token, Pro flag reset', () async {
    FlutterSecureStorage.setMockInitialValues({
      SessionStore.accessTokenKey: 'acc-a',
      SessionStore.refreshTokenKey: 'ref-a',
    });
    final fake = FakeBackend((o) async => o.path == '/v1/me/working-hours'
        ? (200, {'days': <Object>[]})
        : (404, err('NOT_FOUND')));
    final store = SessionStore();
    final c = ProviderContainer(overrides: [
      sessionStoreProvider.overrideWithValue(store),
      secureCacheProvider.overrideWithValue(NoDiskCache()),
      apiClientProvider.overrideWithValue(buildApiDio(
          store: store, onSessionExpired: () async {}, mocks: false, adapter: fake)),
    ]);
    addTearDown(c.dispose);
    c.listen(workingHoursProvider, (_, __) {}); // «İş qrafiki» watches it

    await c.read(workingHoursProvider.future);
    c.read(isProProvider.notifier).set(true);
    await c.read(sessionProvider.notifier).signOutLocally();

    await c.read(completeSignInProvider)('b@sheasy.az',
        AuthSessionResponse.fromJson({...tokens('acc-b', 'ref-b'), 'isNewUser': true}));
    // Until B's week is in, «İş qrafiki» shows loading, not A's rows.
    expect(c.read(workingHoursProvider), isA<AsyncLoading<Object?>>());
    await c.read(workingHoursProvider.future);

    final gets = fake.requests.where((r) => r.path == '/v1/me/working-hours').toList();
    expect(gets, hasLength(2));
    expect(gets.last.headers['Authorization'], 'Bearer acc-b');
    expect(c.read(isProProvider), isFalse);
  });

  testWidgets('A → logout → B whose /v1/me fails: the Home header and the '
      'profile form show nothing of A, also while B loads (Leyla, PR #202)',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final meB = onboardedMe.copyWith(
        id: 'u2',
        email: 'b@sheasy.az',
        profile: onboardedMe.profile.copyWith(displayName: 'Bəxtiyar'));
    final firstB = Completer<void>();
    var bCalls = 0;
    final fake = FakeBackend((o) async {
      switch (o.headers['Authorization']) {
        case 'Bearer acc-a':
          return (200, meJson(onboardedMe));
        case 'Bearer acc-b':
          if (++bCalls > 1) return (200, meJson(meB));
          await firstB.future;
          return (500, err('INTERNAL'));
      }
      return (401, err('UNAUTHORIZED'));
    });
    final store = SessionStore();
    final c = ProviderContainer(overrides: [
      sessionStoreProvider.overrideWithValue(store),
      secureCacheProvider.overrideWithValue(NoDiskCache()),
      apiClientProvider.overrideWithValue(buildApiDio(
          store: store, onSessionExpired: () async {}, mocks: false, adapter: fake)),
    ]);
    addTearDown(c.dispose);
    Future<void> show(Widget body) async {
      await tester.pumpWidget(UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('az'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: body,
        ),
      ));
      await settle(tester, 4);
    }

    final screens = Scaffold(
      body: Column(children: [
        HomeHeader(now: DateTime(2026, 12, 22, 10)),
        const Expanded(child: ProfileEditScreen()),
      ]),
    );
    Future<bool> signIn(String email, String acc, String ref) =>
        c.read(completeSignInProvider)(email,
            AuthSessionResponse.fromJson({...tokens(acc, ref), 'isNewUser': false}));
    Finder ofA() => find.textContaining('Əli');

    await tester.runAsync(() => signIn('ali@sheasy.az', 'acc-a', 'ref-a'));
    await show(screens);
    expect(ofA(), findsWidgets); // header and the name field
    expect(find.byType(TextField), findsWidgets);

    // Settings → «Çıxış»: wipe, Sign-in replaces everything.
    await c.read(sessionProvider.notifier).signOutLocally();
    await show(const Text('sign-in'));

    final signingIn = signIn('b@sheasy.az', 'acc-b', 'ref-b');
    await show(screens);
    expect(ofA(), findsNothing, reason: 'B\'s /v1/me is still loading');
    expect(find.byType(TextField), findsNothing);

    firstB.complete();
    await settle(tester, 4);
    expect(await signingIn, isFalse);
    await show(screens);
    expect(ofA(), findsNothing, reason: 'B\'s /v1/me failed');
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Yenidən cəhd et'), findsOneWidget);
    expect(c.read(currentMeProvider), isNull); // the WhatsApp text reads it too

    // Within B's account the form still waits for /v1/me and then fills.
    await tester.tap(find.text('Yenidən cəhd et'));
    await settle(tester, 4);
    expect(find.text('Bəxtiyar'), findsWidgets);
    expect(ofA(), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  test('A → logout → B: the Calendar marks none of A\'s days off while B\'s '
      'load or after they fail (Nigar, PR #202)', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final meB = onboardedMe.copyWith(id: 'u2', email: 'b@sheasy.az');
    final bDaysOff = Completer<void>();
    final fake = FakeBackend((o) async {
      final isA = o.headers['Authorization'] == 'Bearer acc-a';
      switch (o.path) {
        case '/v1/me':
          return (200, meJson(isA ? onboardedMe : meB));
        case '/v1/me/days-off' when isA:
          return (200, {'items': [dayOff('d-a', '2026-12-31', '2026-12-31')]});
        case '/v1/me/days-off':
          await bDaysOff.future;
          return (500, err('INTERNAL'));
      }
      return (404, err('NOT_FOUND'));
    });
    final store = SessionStore();
    final c = ProviderContainer(overrides: [
      sessionStoreProvider.overrideWithValue(store),
      secureCacheProvider.overrideWithValue(NoDiskCache()),
      apiClientProvider.overrideWithValue(buildApiDio(
          store: store, onSessionExpired: () async {}, mocks: false, adapter: fake)),
    ]);
    addTearDown(c.dispose);
    Future<void> signIn(String email, String acc, String ref) =>
        c.read(completeSignInProvider)(email,
            AuthSessionResponse.fromJson({...tokens(acc, ref), 'isNewUser': true}));

    await signIn('ali@sheasy.az', 'acc-a', 'ref-a');
    final calendarA = c.listen(daysOffProvider, (_, __) {});
    expect(await c.read(daysOffProvider.future), hasLength(1));

    // «Çıxış»: Sign-in replaces the shell, A's Calendar goes with it.
    await c.read(sessionProvider.notifier).signOutLocally();
    calendarA.close();
    await c.pump();

    await signIn('b@sheasy.az', 'acc-b', 'ref-b');
    c.listen(daysOffProvider, (_, __) {}); // B's Calendar
    expect(c.read(daysOffProvider).valueOrNull, isNull,
        reason: 'B\'s days off are loading');
    bDaysOff.complete();
    await expectLater(c.read(daysOffProvider.future), throwsA(isA<ApiError>()));
    expect(c.read(daysOffProvider).valueOrNull, isNull,
        reason: 'B\'s days off failed');
  });
}
