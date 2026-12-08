import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/providers/plan_provider.dart';
import 'package:sheasy/core/storage/session_store.dart';
import 'package:sheasy/features/auth/domain/sign_in_providers.dart';
import 'package:sheasy/features/schedule/domain/working_hours_providers.dart';

import '../../core/api/fake_backend.dart';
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
    await c.read(workingHoursProvider.future);

    final gets = fake.requests.where((r) => r.path == '/v1/me/working-hours').toList();
    expect(gets, hasLength(2));
    expect(gets.last.headers['Authorization'], 'Bearer acc-b');
    expect(c.read(isProProvider), isFalse);
  });
}
