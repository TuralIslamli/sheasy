import 'dart:async';

import 'package:sheasy/core/storage/session_store.dart';
import 'package:sheasy/features/settings/domain/account_providers.dart';
import 'package:sheasy/features/settings/data/account_repository.dart';
import 'package:flutter/services.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pinput/pinput.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/providers/locale_provider.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/auth/domain/email_format.dart';
import 'package:sheasy/features/auth/domain/sign_in_providers.dart';
import 'package:sheasy/features/auth/presentation/sign_in_screen.dart';
import 'package:sheasy/features/auth/presentation/widgets/email_maybe_changed_hint.dart';
import 'package:sheasy/features/auth/presentation/widgets/resend_code.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';
import 'package:sheasy/features/settings/presentation/account_email_screen.dart';
import 'package:sheasy/features/settings/presentation/delete_account_screen.dart';
import 'package:sheasy/features/settings/presentation/email_change_screen.dart';
import 'package:sheasy/features/settings/presentation/settings_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/api/fake_backend.dart';
import '../../core/widgets/visual_check.dart';
import '../../test_me.dart';
import '../auth/auth_harness.dart';
import '../online_booking/online_booking_harness.dart' show meJson;

final _l = lookupAppLocalizations(const Locale('az'));
const _storage = FlutterSecureStorage();

const _session = {
  'sheasy_access_token': 'acc-1',
  'sheasy_refresh_token': 'ref-1',
  'sheasy_device_id': 'dev-1',
  'sheasy_last_email': 'ali@sheasy.az',
};

/// Counts `SecureCache.wipe()` (the real wipe is covered by UI-20 tests).
class SpyCache extends NoDiskCache {
  int wipes = 0;
  @override
  Future<void> wipe() async => wipes++;
}

/// The phone cannot delete the cache.
class _BrokenCache extends SpyCache {
  @override
  Future<void> wipe() async => throw StateError('disk');
}

Map<String, Object> _challenge(String id) =>
    {'challengeId': id, 'expiresInSeconds': 600, 'resendAvailableInSeconds': 60};

/// M-8: [broken] step fails with something that is not an `ApiError`.
class _BrokenRepo extends AccountRepository {
  _BrokenRepo(super.dio, this.broken);
  final String broken;

  void _check(String step) {
    if (step == broken) throw const FormatException('unexpected body');
  }

  @override
  Future<OtpChallengeResponse> startEmailChange(String newEmail, String locale) {
    _check('start');
    return super.startEmailChange(newEmail, locale);
  }

  @override
  Future<OtpChallengeResponse> verifyCurrent(String challengeId, String code) {
    _check('verify');
    return super.verifyCurrent(challengeId, code);
  }

  @override
  Future<OtpChallengeResponse> resendNew(String challengeId) {
    _check('resend');
    return super.resendNew(challengeId);
  }

  @override
  Future<({MeResponse me, AuthTokensResponse tokens})> confirmEmailChange({
    required String challengeId,
    required String code,
    required String refreshToken,
    String? deviceId,
  }) {
    _check('confirm');
    return super.confirmEmailChange(
        challengeId: challengeId,
        code: code,
        refreshToken: refreshToken,
        deviceId: deviceId);
  }
}

class _BrokenStore extends SessionStore {
  @override
  Future<void> replaceTokens(AuthTokensResponse tokens, {int? ifSession}) async =>
      throw PlatformException(code: 'keystore');
}

class _NoLastEmailStore extends SessionStore {
  @override
  Future<void> saveLastEmail(String email) async =>
      throw PlatformException(code: 'keystore');
}

/// In-memory account endpoints. Code `123456` is right, anything else is
/// `OTP_INVALID` with 2 attempts left.
class AccountApi {
  AccountApi({bool relay = false})
      : me = meJson(onboardedMe.copyWith(emailIsPrivateRelay: relay));

  Map<String, Object> me;
  bool offline = false;
  String? takenEmail;

  /// The new address gets taken between step 1 and `verify-current`.
  bool takenOnVerify = false;

  /// Holds logout, logout-all and DELETE /v1/me and the e-mail `confirm` until completed.
  Completer<void>? hold;

  /// The same for the other e-mail change calls.
  Completer<void>? holdCodes;
  String newEmail = '';

  /// Non-null → the answer of the e-mail `confirm`.
  (int, Object)? confirmAnswer;

  /// Non-null → both deletion calls answer 409 (SUP-T8) with these details.
  Map<String, Object>? deleteLock;

  /// A non-null answer replaces the default one (TECH-101).
  Future<(int, Object)?> Function(RequestOptions o)? answer;

  late final fake = FakeBackend((o) async {
    final body = o.data is Map ? o.data as Map : const {};
    final own = await answer?.call(o);
    if (own != null) return own;
    (int, Object) code(int status, Object ok) => body['code'] == '123456'
        ? (status, ok)
        : (400, {...err('OTP_INVALID'), 'details': {'attemptsLeft': 2}});
    if (deleteLock != null &&
        (o.path == '/v1/me/deletion-code' || o.method == 'DELETE')) {
      return (
        409,
        {...err('DELETE_LOCKED_RECENT_EMAIL_CHANGE'), 'details': deleteLock!},
      );
    }
    switch ('${o.method} ${o.path}') {
      case 'GET /v1/me':
        return (200, me);
      case 'PATCH /v1/me':
        return (200, me);
      case 'POST /v1/auth/logout':
      case 'POST /v1/auth/logout-all':
        await hold?.future;
        if (offline) throw DioException.connectionError(requestOptions: o, reason: 'offline');
        return (204, <String, Object>{});
      case 'POST /v1/me/deletion-code':
        return (202, _challenge('d1'));
      case 'DELETE /v1/me':
        await hold?.future;
        return code(204, <String, Object>{});
      case 'POST /v1/me/email/change':
        await holdCodes?.future;
        if (body['newEmail'] == takenEmail) return (409, err('EMAIL_TAKEN'));
        newEmail = body['newEmail']! as String;
        return (202, _challenge('c1'));
      case 'POST /v1/me/email/verify-current':
        await holdCodes?.future;
        if (takenOnVerify) return (409, err('EMAIL_TAKEN'));
        return code(202, _challenge('c2'));
      case 'POST /v1/me/email/resend-new':
        await holdCodes?.future;
        return (202, _challenge('c3'));
      case 'POST /v1/me/email/confirm':
        await hold?.future;
        if (offline) throw DioException.connectionError(requestOptions: o, reason: 'offline');
        if (confirmAnswer != null) return confirmAnswer!;
        if (body['code'] != '123456') return code(200, <String, Object>{});
        me = {...me, 'email': newEmail};
        return (200, {'me': me, 'tokens': tokens('new-acc', 'new-ref')});
      case 'PATCH /v1/me/profile':
        return (200, me);
    }
    return (404, err('NOT_FOUND'));
  });

  RequestOptions last(String method, String path) =>
      fake.requests.lastWhere((r) => r.method == method && r.path == path);
  bool called(String method, String path) =>
      fake.requests.any((r) => r.method == method && r.path == path);
}

Future<SpyCache> pumpAccount(WidgetTester tester, AccountApi api,
    {Widget home = const Scaffold(body: SettingsScreen()),
    SpyCache? disk,
    bool dark = true,
    Locale locale = const Locale('az'),
    List<Override> overrides = const []}) async {
  final cache = disk ?? SpyCache();
  await pumpAuth(tester, api.fake,
      home: home,
      secure: _session,
      dark: dark,
      locale: locale,
      size: const Size(390, 1600),
      overrides: [
        secureCacheProvider.overrideWithValue(cache),
        ...overrides,
        // The real provider (server-driven), not the fixed test override.
        meProvider.overrideWith((ref) async {
          final r = await ref.watch(apiClientProvider).get<Map<String, dynamic>>('/v1/me');
          return MeResponse.fromJson(r.data!);
        }),
      ]);
  return cache;
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await settle(tester, 8);
}

Future<void> tapInDialog(WidgetTester tester, String text) async {
  await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text(text)));
  await settle(tester, 8);
}

Future<void> enterCode(WidgetTester tester, String code) async {
  await tester.enterText(find.byType(Pinput), code);
  await settle(tester, 8);
}

Future<String?> _stored(String key) => _storage.read(key: key);

/// The screen goes away while the request is in flight (Leyla, UI-30).
Future<void> leaveScreen(WidgetTester tester) async {
  Navigator.of(tester.element(find.byType(Scaffold).first), rootNavigator: true)
      .pushAndRemoveUntil(
          MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('away'))),
          (_) => false);
  await settle(tester, 8);
  expect(find.byType(SettingsScreen), findsNothing);
}

/// Starts the held request, leaves the screen, then lets the request finish.
Future<void> finishAfterLeaving(WidgetTester tester, AccountApi api,
    Future<void> Function() start) async {
  api.hold = Completer<void>();
  await start();
  await leaveScreen(tester);
  api.hold!.complete();
  await settle(tester, 8);
  expect(find.byType(SignInScreen), findsNothing);
}

void main() {
  setUpAll(initBakuTime);

  group('settings list', () {
    testWidgets('groups, existing rows and no «Pro»', (tester) async {
      await pumpAccount(tester, AccountApi());
      for (final s in [
        'BİZNES', _l.services_title, _l.schedule_title, _l.ob_title,
        _l.settings_language, _l.settings_theme, _l.legal_terms, _l.legal_privacy,
        _l.settings_email, _l.settings_logout, _l.logout_all, _l.delete_account,
      ]) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
      expect(find.textContaining('Pro'), findsNothing);
      await drain(tester);
    });

    testWidgets('AC1: language RU switches the app locale and sends PATCH /v1/me',
        (tester) async {
      final api = AccountApi();
      await pumpAccount(tester, api);
      final container =
          ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
      await tapText(tester, 'Dil');
      await tapText(tester, 'Русский');
      expect(container.read(localeProvider).languageCode, 'ru');
      expect(api.last('PATCH', '/v1/me').data, {'locale': 'ru'});
      await drain(tester);
    });

    testWidgets('151-AC11: the list says which language is selected',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpAccount(tester, AccountApi());
      void expectSelected(String selected) {
        final list = find.byType(BottomSheet);
        for (final name in ['Azərbaycanca', 'Русский', 'English']) {
          final node = find.descendant(of: list, matching: find.text(name));
          expect(
              tester.getSemantics(node),
              containsSemantics(
                  label: name,
                  isButton: true,
                  hasTapAction: true,
                  hasSelectedState: true,
                  isSelected: name == selected),
              reason: name);
          expect(
              find.descendant(
                  of: find.ancestor(of: node, matching: find.byType(ListTile)),
                  matching: find.byIcon(LucideIcons.check)),
              name == selected ? findsOneWidget : findsNothing);
        }
      }

      await tapText(tester, _l.settings_language);
      expectSelected('Azərbaycanca');
      await tapText(tester, 'Русский');
      await tapText(tester, _l.settings_language);
      expectSelected('Русский');
      semantics.dispose();
      await drain(tester);
    });
  });

  testWidgets('TECH-80: the new address field has the focus when its step opens',
      (tester) async {
    await pumpAccount(tester, AccountApi(), home: const EmailChangeScreen());
    bool focused() =>
        tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus;
    expect(focused(), isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
    // Back from the code step opens it again.
    await tester.enterText(find.byType(TextField), 'new@sheasy.az');
    await settle(tester, 2);
    await tapText(tester, _l.email_send_code);
    await tester.tap(find.byType(BackButton));
    await settle(tester, 8);
    expect(focused(), isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
    await drain(tester);
  });

  group('logout', () {
    testWidgets('online: POST /v1/auth/logout, then local wipe → Sign-in',
        (tester) async {
      final api = AccountApi();
      final cache = await pumpAccount(tester, api);
      await tapText(tester, 'Çıxış');
      await tapInDialog(tester, 'Çıxış');
      expect(api.last('POST', '/v1/auth/logout').data,
          {'refreshToken': 'ref-1', 'deviceId': 'dev-1'});
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(cache.wipes, 1);
      expect(await _stored('sheasy_refresh_token'), isNull);
      expect(await _stored('sheasy_last_email'), 'ali@sheasy.az');
      await drain(tester);
    });

    testWidgets('AC2: offline — the local session is still cleared', (tester) async {
      final api = AccountApi()..offline = true;
      final cache = await pumpAccount(tester, api);
      await tapText(tester, 'Çıxış');
      await tapInDialog(tester, 'Çıxış');
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(cache.wipes, 1);
      expect(await _stored('sheasy_access_token'), isNull);
      expect(await _stored('sheasy_refresh_token'), isNull);
      await drain(tester);
    });

    testWidgets('screen gone during the request → the session is still wiped',
        (tester) async {
      final api = AccountApi();
      final cache = await pumpAccount(tester, api);
      await finishAfterLeaving(tester, api, () async {
        await tapText(tester, 'Çıxış');
        await tapInDialog(tester, 'Çıxış');
      });
      expect(cache.wipes, 1);
      expect(await _stored('sheasy_refresh_token'), isNull);
      expect(await _stored('sheasy_device_id'), isNull);
      await drain(tester);
    });

    testWidgets('TECH-55: the server never answers → a spinner that cannot be '
        'dismissed, then Sign-in within 5 s', (tester) async {
      final api = AccountApi()..hold = Completer<void>();
      final cache = await pumpAccount(tester, api);
      await tapText(tester, 'Çıxış');
      await tapInDialog(tester, 'Çıxış');
      expect(
          find.descendant(
              of: find.byType(Dialog),
              matching: find.byType(CircularProgressIndicator)),
          findsOneWidget);
      await tester.tapAt(const Offset(5, 5)); // outside the dialog
      await settle(tester, 5);
      expect(find.byType(Dialog), findsOneWidget);
      expect(cache.wipes, 0);

      await settle(tester, 37); // 5 s in total
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(cache.wipes, 1);
      expect(await _stored('sheasy_refresh_token'), isNull);

      api.hold!.complete(); // the late answer changes nothing
      await settle(tester, 5);
      expect(find.byType(SignInScreen), findsOneWidget);
      await drain(tester);
    });

    testWidgets('«Geri» keeps the session', (tester) async {
      final api = AccountApi();
      final cache = await pumpAccount(tester, api);
      await tapText(tester, 'Çıxış');
      await tapInDialog(tester, 'Geri');
      expect(find.byType(SignInScreen), findsNothing);
      expect(cache.wipes, 0);
      expect(api.called('POST', '/v1/auth/logout'), isFalse);
      await drain(tester);
    });
  });

  group('logout on all devices', () {
    testWidgets('online: POST logout-all, wipe, Sign-in with the toast',
        (tester) async {
      final api = AccountApi();
      final cache = await pumpAccount(tester, api);
      await tapText(tester, 'Bütün cihazlardan çıx');
      expect(find.text('Bütün cihazlardan çıxılsın?'), findsOneWidget);
      await tapInDialog(tester, 'Bütün cihazlardan çıx');
      expect(api.called('POST', '/v1/auth/logout-all'), isTrue);
      expect(api.last('POST', '/v1/auth/logout-all').data, isNull);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.text('Bütün cihazlardan çıxış edildi'), findsOneWidget);
      expect(cache.wipes, 1);
      expect(await _stored('sheasy_refresh_token'), isNull);
      expect(await _stored('sheasy_device_id'), isNull);
      expect(await _stored('sheasy_last_email'), 'ali@sheasy.az');
      await drain(tester);
    });

    testWidgets('dialog gone during the request → the session is still wiped',
        (tester) async {
      final api = AccountApi();
      final cache = await pumpAccount(tester, api);
      await finishAfterLeaving(tester, api, () async {
        await tapText(tester, 'Bütün cihazlardan çıx');
        await tapInDialog(tester, 'Bütün cihazlardan çıx');
      });
      expect(cache.wipes, 1);
      expect(await _stored('sheasy_refresh_token'), isNull);
      expect(await _stored('sheasy_device_id'), isNull);
      await drain(tester);
    });

    testWidgets('TECH-103 AC15: «Geri» sends nothing and keeps the session',
        (tester) async {
      final api = AccountApi();
      final cache = await pumpAccount(tester, api);
      await tapText(tester, 'Bütün cihazlardan çıx');
      expect(api.called('POST', '/v1/auth/logout-all'), isFalse);
      await tapInDialog(tester, 'Geri');
      expect(api.called('POST', '/v1/auth/logout-all'), isFalse);
      expect(cache.wipes, 0);
      expect(await _stored('sheasy_refresh_token'), 'ref-1');
      await drain(tester);
    });

    testWidgets('offline: nothing is wiped, the dialog shows err_network',
        (tester) async {
      final api = AccountApi()..offline = true;
      final cache = await pumpAccount(tester, api);
      await tapText(tester, 'Bütün cihazlardan çıx');
      await tapInDialog(tester, 'Bütün cihazlardan çıx');
      expect(find.text('İnternet bağlantısı yoxdur'), findsOneWidget);
      expect(find.byType(SignInScreen), findsNothing);
      expect(cache.wipes, 0);
      expect(await _stored('sheasy_refresh_token'), 'ref-1');
      await drain(tester);
    });
  });

  group('delete account', () {
    Future<SpyCache> openDelete(WidgetTester tester, AccountApi api,
        {SpyCache? disk}) async {
      final cache = await pumpAccount(tester, api, disk: disk);
      await tapText(tester, 'Hesabı sil');
      return cache;
    }

    testWidgets('«Kodu göndər» → POST deletion-code and the email in the text',
        (tester) async {
      final api = AccountApi();
      await openDelete(tester, api);
      expect(find.text(_l.delete_warning), findsOneWidget);
      await tapText(tester, 'Kodu göndər');
      expect(api.last('POST', '/v1/me/deletion-code').data, {'locale': 'az'});
      expect(find.text(_l.delete_code_sent('ali@sheasy.az')), findsOneWidget);
      await drain(tester);
    });

    testWidgets('AC3: wrong code → attempts left, nothing wiped; right code → Sign-in',
        (tester) async {
      final api = AccountApi();
      final cache = await openDelete(tester, api);
      await tapText(tester, 'Kodu göndər');
      FilledButton button() => tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Hesabı həmişəlik sil'));
      expect(button().onPressed, isNull); // fewer than 6 digits

      await enterCode(tester, '111111');
      await tapText(tester, 'Hesabı həmişəlik sil');
      expect(find.text(_l.err_otp_attempts_left(2)), findsOneWidget);
      expect(cache.wipes, 0);
      expect(await _stored('sheasy_refresh_token'), 'ref-1');

      await enterCode(tester, '123456');
      await tapText(tester, 'Hesabı həmişəlik sil');
      expect(api.last('DELETE', '/v1/me').data,
          {'challengeId': 'd1', 'code': '123456'});
      expect(find.byType(Dialog), findsNothing); // one confirmation, no dialog
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.text('Hesabınız silindi'), findsOneWidget);
      expect(cache.wipes, 1);
      expect(await _stored('sheasy_refresh_token'), isNull);
      expect(await _stored('sheasy_last_email'), isNull);
      await drain(tester);
    });

    testWidgets('the wipe fails on the phone → error_generic, no endless '
        'spinner', (tester) async {
      await openDelete(tester, AccountApi(), disk: _BrokenCache());
      await tapText(tester, 'Kodu göndər');
      await enterCode(tester, '123456');
      await tapText(tester, 'Hesabı həmişəlik sil');
      expect(find.text(_l.error_generic), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await drain(tester);
    });

    // 22:00Z is already the next day in Baku.
    const lock = {'lockedUntil': '2026-12-29T22:00:00Z'};

    testWidgets('409 lock on the code request → text with the Baku date',
        (tester) async {
      await openDelete(tester, AccountApi()..deleteLock = lock);
      await tapText(tester, 'Kodu göndər');
      expect(find.text(_l.err_delete_locked_email_until('30 dekabr, 02:00')),
          findsOneWidget);
      expect(find.byType(Pinput), findsNothing);
      await drain(tester);
    });

    testWidgets('409 lock on DELETE /v1/me → same text, nothing wiped',
        (tester) async {
      final api = AccountApi();
      final cache = await openDelete(tester, api);
      await tapText(tester, 'Kodu göndər');
      api.deleteLock = lock;
      await enterCode(tester, '123456');
      await tapText(tester, 'Hesabı həmişəlik sil');
      expect(find.text(_l.err_delete_locked_email_until('30 dekabr, 02:00')),
          findsOneWidget);
      expect(cache.wipes, 0);
      expect(await _stored('sheasy_refresh_token'), 'ref-1');
      await drain(tester);
    });

    testWidgets('409 lock without lockedUntil → text without a date',
        (tester) async {
      await openDelete(tester, AccountApi()..deleteLock = const {});
      await tapText(tester, 'Kodu göndər');
      expect(find.text(_l.err_delete_locked_email), findsOneWidget);
      await drain(tester);
    });

    testWidgets('screen gone during DELETE /v1/me → everything is wiped',
        (tester) async {
      final api = AccountApi();
      final cache = await openDelete(tester, api);
      await tapText(tester, 'Kodu göndər');
      await enterCode(tester, '123456');
      await finishAfterLeaving(
          tester, api, () => tapText(tester, 'Hesabı həmişəlik sil'));
      expect(cache.wipes, 1);
      expect(await _stored('sheasy_refresh_token'), isNull);
      expect(await _stored('sheasy_device_id'), isNull);
      expect(await _stored('sheasy_last_email'), isNull);
      await drain(tester);
    });

    testWidgets('codes and tokens never reach the logs', (tester) async {
      final logs = <String>[];
      final old = debugPrint;
      debugPrint = (m, {wrapWidth}) => logs.add(m ?? '');
      final api = AccountApi();
      await openDelete(tester, api);
      await tapText(tester, 'Kodu göndər');
      await enterCode(tester, '123456');
      await tapText(tester, 'Hesabı həmişəlik sil');
      debugPrint = old; // before the test ends: the binding checks it
      final all = logs.join('\n');
      for (final secret in ['123456', 'ref-1', 'acc-1']) {
        expect(all.contains(secret), isFalse, reason: secret);
      }
      await drain(tester);
    });
  });

  group('email', () {
    Future<void> openChange(WidgetTester tester, AccountApi api) async {
      await pumpAccount(tester, api, home: const AccountEmailScreen());
      await tapText(tester, 'E\u2011poçtu dəyiş');
    }

    Future<void> submitNew(WidgetTester tester, String email) async {
      await tester.enterText(find.byType(TextField), email);
      await tester.pump();
      await tapText(tester, 'Kodu göndər');
    }

    testWidgets('shows the email, methods and the private-relay note',
        (tester) async {
      await pumpAccount(tester, AccountApi(relay: true),
          home: const AccountEmailScreen());
      expect(find.text('ali@sheasy.az'), findsOneWidget);
      expect(find.text('Apple-ın gizli ünvanı'), findsOneWidget);
      await drain(tester);
      await pumpAccount(tester, AccountApi(), home: const AccountEmailScreen());
      expect(find.text('Apple-ın gizli ünvanı'), findsNothing);
      await drain(tester);
    });

    testWidgets('AC: step 1 → code to the CURRENT email + support hint',
        (tester) async {
      final api = AccountApi();
      await openChange(tester, api);
      await submitNew(tester, 'yeni@salon.az');
      expect(api.last('POST', '/v1/me/email/change').data,
          {'newEmail': 'yeni@salon.az', 'locale': 'az'});
      expect(find.text(_l.email_change_code_current('ali@sheasy.az')), findsOneWidget);
      expect(find.text(_l.email_change_no_access('support@sheasy.az')), findsOneWidget);
      await drain(tester);
    });

    testWidgets('AC: current code → verify-current → code to the NEW email, resend-new',
        (tester) async {
      final api = AccountApi();
      await openChange(tester, api);
      await submitNew(tester, 'yeni@salon.az');
      await enterCode(tester, '123456');
      expect(api.last('POST', '/v1/me/email/verify-current').data,
          {'challengeId': 'c1', 'code': '123456'});
      expect(find.text(_l.email_change_code_new('yeni@salon.az')), findsOneWidget);
      expect(find.text(_l.email_change_no_access('support@sheasy.az')), findsNothing);

      await tester.pump(const Duration(seconds: 61));
      await tapText(tester, 'Kodu yenidən göndər');
      expect(api.last('POST', '/v1/me/email/resend-new').data, {'challengeId': 'c2'});
      await drain(tester);
    });

    group('the keyboard stays during a request (TECH-76, TECH-81)', () {
      /// [act] sends a request; until the answer the field takes no input.
      Future<void> expectFocusKept(WidgetTester tester, AccountApi api,
          Future<void> Function() act) async {
        bool focused() => tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus;
        final hold = api.hold = api.holdCodes = Completer<void>();
        final pin = tester.widget<Pinput>(find.byType(Pinput)).controller!;
        tester.testTextInput.log.clear();
        await act();
        expect(focused(), isTrue);
        final sent = api.fake.requests.length;
        final code = pin.text;
        for (final typed in ['9', '999999']) {
          tester.testTextInput.enterText(typed);
          await settle(tester, 2);
        }
        expect(pin.text, code);
        expect(api.fake.requests.length, sent);
        hold.complete();
        await settle(tester);
        expect(pin.text, isEmpty);
        expect(focused(), isTrue);
        expect(tester.testTextInput.isVisible, isTrue);
        // Never closed in between, not even for a frame.
        expect(tester.testTextInput.log.map((c) => c.method),
            isNot(anyOf(contains('TextInput.hide'), contains('TextInput.clearClient'))));
      }

      Future<AccountApi> openCode(WidgetTester tester, {bool second = false}) async {
        final api = AccountApi();
        await openChange(tester, api);
        await submitNew(tester, 'yeni@salon.az');
        if (second) await enterCode(tester, '123456');
        return api;
      }

      testWidgets('the second step', (tester) async {
        final api = await openCode(tester);
        await expectFocusKept(tester, api, () => enterCode(tester, '123456'));
        expect(find.text(_l.email_change_code_new('yeni@salon.az')), findsOneWidget);
        await drain(tester);
      });

      for (final second in [false, true]) {
        final step = second ? 'new' : 'current';
        testWidgets('a wrong code from the $step e-mail', (tester) async {
          final api = await openCode(tester, second: second);
          await expectFocusKept(tester, api, () => enterCode(tester, '111111'));
          expect(find.text(_l.err_otp_attempts_left(2)), findsOneWidget);
          await drain(tester);
        });

        testWidgets('resend to the $step e-mail', (tester) async {
          final api = await openCode(tester, second: second);
          await tester.pump(const Duration(seconds: 61));
          await expectFocusKept(
              tester, api, () => tapText(tester, 'Kodu yenidən göndər'));
          await drain(tester);
        });
      }

      for (final second in [false, true]) {
        testWidgets(
            'TECH-101 AC24: no resend while the ${second ? 'new' : 'current'} '
            'address code is checked', (tester) async {
          final api = await openCode(tester, second: second);
          await _wait(tester, 61);
          final hold = api.hold = api.holdCodes = Completer<void>();
          await enterCode(tester, '111111');
          final sent = api.fake.requests.length;
          expect(_enabled<TextButton>(tester, _resendBtn), isFalse);
          await tapText(tester, _resendBtn);
          expect(api.fake.requests.length, sent);
          hold.complete();
          await settle(tester);
          expect(_enabled<TextButton>(tester, _resendBtn), isTrue);
          await tapText(tester, _resendBtn);
          expect(api.fake.requests.length, sent + 1);
          await drain(tester);
        });
      }

      // A long message: the icon stands at its first line, not in the middle.
      for (final delete in [false, true]) {
        testWidgets('the error icon is at the first line, delete: $delete',
            (tester) async {
          useTextScale(tester, 2);
          final api = AccountApi();
          if (delete) {
            await _openCode(tester, api);
            await enterCode(tester, '111111');
            await tester.tap(find.text(_deleteBtn));
            await settle(tester);
            expect(tester.widget<Text>(find.text(_deleteBtn)).textAlign,
                TextAlign.center);
          } else {
            await openCode(tester);
            await enterCode(tester, '111111');
          }
          tester.view.physicalSize = const Size(320, 1400);
          await settle(tester, 2);
          await loadInter(tester);
          final text = tester.getRect(find.text(_l.err_otp_attempts_left(2)));
          final icon = tester.getRect(find.byIcon(LucideIcons.circleAlert));
          expect(text.height, greaterThan(40), reason: 'two lines');
          expect(icon.top, text.top);
          await drain(tester);
        });
      }

      testWidgets('a wrong code of the account deletion', (tester) async {
        final api = AccountApi();
        await pumpAccount(tester, api, home: const DeleteAccountScreen());
        await tapText(tester, 'Kodu göndər');
        await enterCode(tester, '111111');
        await expectFocusKept(
            tester, api, () => tapText(tester, 'Hesabı həmişəlik sil'));
        expect(find.text(_l.err_otp_attempts_left(2)), findsOneWidget);
        await drain(tester);
      });
    });

    testWidgets('AC: confirm sends the stored tokens; new pair is stored first',
        (tester) async {
      final api = AccountApi();
      await openChange(tester, api);
      await submitNew(tester, 'yeni@salon.az');
      await enterCode(tester, '123456');
      await tester.pump(const Duration(seconds: 61));
      await tapText(tester, 'Kodu yenidən göndər');
      await enterCode(tester, '123456');

      // The newest challenge id (c3) from resend-new.
      expect(api.last('POST', '/v1/me/email/confirm').data, {
        'challengeId': 'c3',
        'code': '123456',
        'refreshToken': 'ref-1',
        'deviceId': 'dev-1',
      });
      expect(await _stored('sheasy_access_token'), 'new-acc');
      expect(await _stored('sheasy_refresh_token'), 'new-ref');
      expect(await _stored('sheasy_last_email'), 'yeni@salon.az');
      // The next API call (GET /v1/me) already uses the new access token.
      expect(api.last('GET', '/v1/me').headers['Authorization'], 'Bearer new-acc');
      expect(find.byType(AccountEmailScreen), findsOneWidget);
      expect(find.text('yeni@salon.az'), findsOneWidget);
      expect(find.text(_l.email_changed_toast), findsOneWidget);
      await drain(tester);
    });

    for (final step in ['start', 'verify', 'resend', 'confirm', 'storage']) {
      testWidgets('M-8: «$step» throws → error_generic, values kept, not busy',
          (tester) async {
        await pumpAccount(tester, AccountApi(),
            home: const AccountEmailScreen(),
            overrides: [
              accountRepositoryProvider.overrideWith(
                  (ref) => _BrokenRepo(ref.watch(apiClientProvider), step)),
              if (step == 'storage')
                sessionStoreProvider.overrideWithValue(_BrokenStore()),
            ]);
        await tapText(tester, 'E\u2011poçtu dəyiş');
        await submitNew(tester, 'yeni@salon.az');
        if (step != 'start') await enterCode(tester, '123456');
        if (step == 'resend') {
          await tester.pump(const Duration(seconds: 61));
          await tapText(tester, 'Kodu yenidən göndər');
        }
        if (step == 'confirm' || step == 'storage') await enterCode(tester, '123456');

        expect(find.text(_l.error_generic), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        if (step == 'start') {
          final f = tester.widget<TextField>(find.byType(TextField));
          expect(f.controller!.text, 'yeni@salon.az');
          expect(f.readOnly, isFalse);
          expect(
              tester
                  .widget<FilledButton>(find.byType(FilledButton))
                  .onPressed,
              isNotNull);
        } else {
          expect(tester.widget<Pinput>(find.byType(Pinput)).enabled, isTrue);
          expect(tester.widget<Pinput>(find.byType(Pinput)).controller!.text,
              step == 'resend' ? '' : '123456');
        }
        await drain(tester);
      });
    }

    testWidgets('M-8: only the last e-mail is not saved → the change is a success',
        (tester) async {
      await pumpAccount(tester, AccountApi(),
          home: const AccountEmailScreen(),
          overrides: [
            sessionStoreProvider.overrideWithValue(_NoLastEmailStore()),
          ]);
      await tapText(tester, 'E\u2011poçtu dəyiş');
      await submitNew(tester, 'yeni@salon.az');
      await enterCode(tester, '123456');
      await enterCode(tester, '123456');
      expect(find.text(_l.email_changed_toast), findsOneWidget);
      expect(find.text(_l.error_generic), findsNothing);
      expect(find.byType(Pinput), findsNothing);
      expect(find.text('yeni@salon.az'), findsOneWidget);
      await drain(tester);
    });

    for (final (name, frames) in [('at once', 0), ('later', 8)]) {
      testWidgets('M-20: Back twice while confirming, the answer comes $name → '
          'on the account e-mail, as usual', (tester) async {
        final api = AccountApi()..hold = Completer<void>();
        await pumpAccount(tester, api);
        Navigator.of(tester.element(find.byType(SettingsScreen))).push(
            MaterialPageRoute<void>(builder: (_) => const AccountEmailScreen()));
        await settle(tester);
        await tapText(tester, 'E\u2011poçtu dəyiş');
        await submitNew(tester, 'yeni@salon.az');
        await enterCode(tester, '123456');
        await enterCode(tester, '123456');
        for (var i = 0; i < 2; i++) {
          await tester.binding.handlePopRoute();
          await tester.pump();
        }
        await settle(tester, frames);
        api.hold!.complete();
        await settle(tester);
        expect(find.byType(AccountEmailScreen), findsOneWidget);
        expect(find.byType(EmailChangeScreen), findsNothing);
        expect(find.text('yeni@salon.az'), findsOneWidget);
        expect(find.text(_l.email_changed_toast), findsOneWidget);
        await drain(tester);
      });
    }

    bool uncertain(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(MaterialApp)))
            .read(emailChangeUncertainProvider);

    for (final nextAccount in [false, true]) {
      testWidgets('TECH-68: the unclear answer comes after the screen is gone'
          '${nextAccount ? ' and another account signed in → no flag' : ' → flag'}',
          (tester) async {
        final api = AccountApi();
        await openChange(tester, api);
        await submitNew(tester, 'yeni@salon.az');
        await enterCode(tester, '123456');
        final c = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
        api
          ..hold = Completer<void>()
          ..offline = true;
        await enterCode(tester, '123456');
        Navigator.of(tester.element(find.byType(EmailChangeScreen)))
            .pushAndRemoveUntil(
                MaterialPageRoute<void>(builder: (_) => const Scaffold()),
                (_) => false);
        await settle(tester, 8);
        if (nextAccount) {
          await c.read(completeSignInProvider)(
              'b@sheasy.az',
              AuthSessionResponse.fromJson(
                  {...tokens('acc-b', 'ref-b'), 'isNewUser': true}));
        }
        api.hold!.complete();
        await settle(tester, 8);
        expect(c.read(emailChangeUncertainProvider), !nextAccount);
        await drain(tester);
      });
    }

    Future<void> openConfirm(WidgetTester tester, AccountApi api) async {
      await openChange(tester, api);
      await submitNew(tester, 'yeni@salon.az');
      await enterCode(tester, '123456');
      expect(find.text(_l.email_change_code_new('yeni@salon.az')), findsOneWidget);
      expect(find.text(_l.email_change_maybe_done), findsNothing);
    }

    for (final (name, answer, error) in <(String, (int, Object)?, String)>[
      ('no connection', null, _l.err_network),
      ('500', (500, err('INTERNAL_ERROR')), _l.error_generic),
      ('502 without a code', (502, 'Bad gateway'), _l.error_generic),
      ('200 with an unexpected body', (200, <String, Object>{}), _l.error_generic),
    ]) {
      testWidgets('TECH-68: confirm ends with $name → the error and the hint',
          (tester) async {
        final semantics = tester.ensureSemantics();
        final api = AccountApi()
          ..offline = answer == null
          ..confirmAnswer = answer;
        await openConfirm(tester, api);
        await enterCode(tester, '123456');
        expect(find.text(error), findsOneWidget);
        expect(uncertain(tester), isTrue);
        expect(find.text(_l.email_change_maybe_done), findsOneWidget);
        for (final text in [error, _l.email_change_maybe_done]) {
          expect(tester.getSemantics(find.text(text)),
              containsSemantics(label: text, isLiveRegion: true));
        }
        semantics.dispose();
        await drain(tester);
      });
    }

    for (final (status, code) in [
      (400, 'OTP_INVALID'),
      (400, 'OTP_EXPIRED'),
      (409, 'EMAIL_TAKEN'),
      (429, 'OTP_ATTEMPTS_EXCEEDED'),
      (429, 'RATE_LIMITED'),
    ]) {
      testWidgets('TECH-68: confirm refused with $code → no hint', (tester) async {
        final api = AccountApi()..confirmAnswer = (status, err(code));
        await openConfirm(tester, api);
        await enterCode(tester, '123456');
        // TECH-181: a limit shows its reason, the wait is on the next line.
        final text = switch (code) {
          'OTP_ATTEMPTS_EXCEEDED' => _l.limit_attempts,
          'RATE_LIMITED' => _l.limit_requests,
          _ => apiErrorText(_l, apiErrorMessageKey(code)),
        };
        expect(find.text(text), findsOneWidget);
        expect(uncertain(tester), isFalse);
        expect(find.text(_l.email_change_maybe_done), findsNothing);
        await drain(tester);
      });
    }

    testWidgets('TECH-68: the hint stays while typing, after a refused retry, '
        'a new code and Back; success closes the screen', (tester) async {
      final api = AccountApi()..offline = true;
      await openConfirm(tester, api);
      final hint = find.text(_l.email_change_maybe_done);
      await enterCode(tester, '123456');
      expect(hint, findsOneWidget);

      await enterCode(tester, '12');
      expect(find.text(_l.err_network), findsNothing);
      expect(hint, findsOneWidget);

      api
        ..offline = false
        ..confirmAnswer = (400, err('OTP_EXPIRED'));
      await enterCode(tester, '123456');
      expect(find.text(_l.err_otp_expired), findsOneWidget);
      // TECH-101 rule 16: back at the address step, a new code from there.
      expect(find.byType(Pinput), findsNothing);
      expect(hint, findsOneWidget);

      await tapText(tester, 'Kodu göndər');
      expect(hint, findsOneWidget);

      await tester.tap(find.byType(BackButton));
      await settle(tester, 6);
      expect(find.byType(Pinput), findsNothing);
      expect(hint, findsOneWidget);

      api.confirmAnswer = null;
      await submitNew(tester, 'yeni@salon.az');
      await enterCode(tester, '123456');
      await enterCode(tester, '123456');
      expect(find.text(_l.email_changed_toast), findsOneWidget);
      expect(hint, findsNothing);
      expect(uncertain(tester), isFalse);
      await drain(tester);
    });

    testWidgets('TECH-69: Back looks disabled only while confirming',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final api = AccountApi();
      await openConfirm(tester, api);
      final back = find.byTooltip('Geri');
      IconButton button() => tester.widget<IconButton>(
          find.ancestor(of: find.byType(BackButtonIcon), matching: find.byType(IconButton)));
      expect(button().onPressed, isNotNull);

      api
        ..hold = Completer<void>()
        ..offline = true;
      await enterCode(tester, '123456');
      expect(button().onPressed, isNull);
      expect(tester.getSemantics(back),
          containsSemantics(isButton: true, hasEnabledState: true, isEnabled: false));
      final icon = tester.element(find.byType(BackButtonIcon));
      expect(IconTheme.of(icon).color, icon.tokens.textTertiary);

      api.hold!.complete();
      await settle(tester, 8);
      expect(button().onPressed, isNotNull);
      semantics.dispose();
      await drain(tester);
    });

    testWidgets('EMAIL_TAKEN in step 1 → err_email_taken', (tester) async {
      final api = AccountApi()..takenEmail = 'yeni@salon.az';
      await openChange(tester, api);
      await submitNew(tester, 'yeni@salon.az');
      expect(find.text(_l.err_email_taken), findsOneWidget);
      await drain(tester);
    });

    testWidgets('OTP_INVALID in step 2 → attempts left', (tester) async {
      final api = AccountApi();
      await openChange(tester, api);
      await submitNew(tester, 'yeni@salon.az');
      await enterCode(tester, '000000');
      expect(find.text(_l.err_otp_attempts_left(2)), findsOneWidget);
      await drain(tester);
    });

    testWidgets('EMAIL_TAKEN in step 2 → err_email_taken, stays on the step',
        (tester) async {
      final api = AccountApi()..takenOnVerify = true;
      await openChange(tester, api);
      await submitNew(tester, 'yeni@salon.az');
      await enterCode(tester, '123456');
      expect(find.text(_l.err_email_taken), findsOneWidget);
      expect(find.byType(Pinput), findsOneWidget);
      await drain(tester);
    });

    testWidgets('OTP_INVALID in step 3 → attempts left, old tokens kept',
        (tester) async {
      final api = AccountApi();
      await openChange(tester, api);
      await submitNew(tester, 'yeni@salon.az');
      await enterCode(tester, '123456');
      await enterCode(tester, '000000');
      expect(api.called('POST', '/v1/me/email/confirm'), isTrue);
      expect(find.text(_l.err_otp_attempts_left(2)), findsOneWidget);
      expect(await _stored('sheasy_refresh_token'), 'ref-1');
      await drain(tester);
    });

    testWidgets('back from step 3 returns to step 1', (tester) async {
      final api = AccountApi();
      await openChange(tester, api);
      await submitNew(tester, 'yeni@salon.az');
      await enterCode(tester, '123456');
      await tester.tap(find.byType(BackButton));
      await settle(tester, 6);
      expect(find.text('Yeni e\u2011poçt'), findsOneWidget);
      expect(find.byType(Pinput), findsNothing);
      await drain(tester);
    });
  });

  group('TECH-101', resendTests);

  group('profile', () {
    testWidgets('AC: phone «50 123 45 67» → PATCH contactPhone +994501234567',
        (tester) async {
      final api = AccountApi();
      await pumpAccount(tester, api);
      await tapText(tester, 'Əli M.');
      await tester.enterText(find.byType(TextField).at(1), '501234567');
      await tester.pump();
      await tapText(tester, 'Saxla');
      expect(api.last('PATCH', '/v1/me/profile').data,
          {'contactPhone': '+994501234567'});
      await drain(tester);
    });

    testWidgets('audit №5: the first open shows the saved profile; a new '
        'sector is added to the old ones', (tester) async {
      final api = AccountApi();
      await pumpAccount(tester, api);
      final mes = api.fake.count('/v1/me');
      await tapText(tester, 'Əli M.');
      expect(
          tester.widget<TextField>(find.byType(TextField).first).controller!.text,
          'Əli M.');
      await tester.ensureVisible(find.text('Masaj / SPA'));
      await tapText(tester, 'Masaj / SPA');
      await tapText(tester, 'Saxla');
      expect(api.last('PATCH', '/v1/me/profile').data, {
        'sectors': ['massage', 'barber']
      });
      // Settings re-reads /v1/me, so its card shows the new sectors.
      expect(api.fake.count('/v1/me'), greaterThan(mes));
      await drain(tester);
    });

    testWidgets('only changed fields: nothing changed → no PATCH; sectors '
        'changed → only sectors (D-100)', (tester) async {
      final api = AccountApi();
      await pumpAccount(tester, api);
      await tapText(tester, 'Əli M.');
      await tapText(tester, 'Saxla');
      expect(
          api.fake.requests
              .where((r) => r.method == 'PATCH' && r.path == '/v1/me/profile'),
          isEmpty);

      await tapText(tester, 'Əli M.');
      await tester.ensureVisible(find.text('Masaj / SPA'));
      await tapText(tester, 'Masaj / SPA');
      await tapText(tester, 'Saxla');
      expect(api.last('PATCH', '/v1/me/profile').data, {
        'sectors': ['massage', 'barber']
      });
      await drain(tester);
    });
  });

  group('criterion 5: the profile asks before losing changes', () {
    final leaveWays = <(String, Future<void> Function(WidgetTester))>[
      ('the back arrow', (t) => t.tap(find.byType(BackButton))),
      ('Back', (t) => t.binding.handlePopRoute()),
    ];

    for (final (how, leave) in leaveWays) {
      testWidgets('changed + $how → the dialog; «Geri» keeps the input, '
          '«Saxlama» leaves', (tester) async {
        final api = AccountApi();
        await pumpAccount(tester, api);
        await tapText(tester, 'Əli M.');
        await tester.enterText(find.byType(TextField).first, 'Əli Məmmədov');
        await settle(tester, 2);
        await leave(tester);
        await settle(tester, 8);
        expect(find.text('Dəyişikliklər saxlanılmasın?'), findsOneWidget);
        await tapText(tester, 'Geri');
        expect(find.text('Əli Məmmədov'), findsOneWidget);

        await leave(tester);
        await settle(tester, 8);
        await tapText(tester, 'Saxlama');
        expect(find.byType(ProfileEditScreen), findsNothing);
        expect(api.called('PATCH', '/v1/me/profile'), isFalse);
        await drain(tester);
      });
    }

    testWidgets('a new sector asks too; unchanged leaves at once',
        (tester) async {
      await pumpAccount(tester, AccountApi());
      await tapText(tester, 'Əli M.');
      await tester.ensureVisible(find.text('Masaj / SPA'));
      await tapText(tester, 'Masaj / SPA');
      await leaveWays.first.$2(tester);
      await settle(tester, 8);
      expect(find.text('Dəyişikliklər saxlanılmasın?'), findsOneWidget);
      await tapText(tester, 'Saxlama');

      for (final (how, leave) in leaveWays) {
        await tapText(tester, 'Əli M.');
        expect(find.byType(ProfileEditScreen), findsOneWidget, reason: how);
        await leave(tester);
        await settle(tester, 8);
        expect(find.text('Dəyişikliklər saxlanılmasın?'), findsNothing,
            reason: how);
        expect(find.byType(ProfileEditScreen), findsNothing, reason: how);
      }
      await drain(tester);
    });
  });

  group('TECH-77', () {
    for (final dark in [true, false]) {
      testWidgets('both sign-out questions have the common look, dark: $dark',
          (tester) async {
        await pumpAccount(tester, AccountApi(), dark: dark);
        for (final row in ['Çıxış', 'Bütün cihazlardan çıx']) {
          await tapText(tester, row);
          expectConfirmDialog(tester);
          await tapInDialog(tester, 'Geri');
        }
        await drain(tester);
      });
    }

    /// Settings of a master with [email]; the drawn address.
    Future<RenderParagraph> emailRow(WidgetTester tester, String email,
        {double width = 393, double scale = 1, String locale = 'az'}) async {
      final api = AccountApi()..me['email'] = email;
      await pumpAccount(tester, api, locale: Locale(locale));
      tester.view.physicalSize = Size(width, 1600);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await settle(tester, 2);
      await loadInter(tester);
      return tester.renderObject(find.descendant(
          of: find.text(email), matching: find.byType(RichText)));
    }

    int lines(RenderParagraph p) =>
        (p.size.height / p.getMaxIntrinsicHeight(double.infinity)).round();

    const relay = 'abcdefgh12@privaterelay.appleid.com'; // 35 characters
    const long = 'konul.rehimova.salon.baku@example-inbox.az'; // over 40
    for (final locale in ['az', 'ru', 'en']) {
      testWidgets('e-mail under its label, whole, one line at 393: $locale',
          (tester) async {
        for (final email in ['audit-2312-4@salon.az', relay]) {
          final p = await emailRow(tester, email, locale: locale);
          expect(p.didExceedMaxLines, isFalse, reason: email);
          expect(lines(p), 1, reason: email);
          final label = lookupAppLocalizations(Locale(locale)).settings_email;
          expect(tester.getTopLeft(find.text(email)).dy,
              tester.getBottomLeft(find.text(label)).dy);
          expect(tester.getTopLeft(find.text(email)).dx,
              tester.getTopLeft(find.text(label)).dx);
          final row = find.ancestor(of: find.text(email), matching: find.byType(InkWell));
          expect(tester.getSize(row.first).height, 56);
          await drain(tester);
        }
      });
    }

    for (final (width, scale) in [(360.0, 1.0), (393.0, 1.3)]) {
      testWidgets('a long e-mail is whole in two lines: $width, ×$scale', (tester) async {
        final p = await emailRow(tester, long, width: width, scale: scale);
        expect(p.didExceedMaxLines, isFalse);
        expect(lines(p), 2);
        await drain(tester);
      });
    }

    testWidgets('a very long e-mail ends with «…», is read whole; the arrows '
        'stay in one line', (tester) async {
      final semantics = tester.ensureSemantics();
      final email = '${'a' * 60}@${'b' * 60}.az';
      final p = await emailRow(tester, email);
      expect(p.didExceedMaxLines, isTrue);
      expect(lines(p), 2);
      expect(find.bySemanticsLabel(RegExp(email)), findsOneWidget);
      final arrows = find.byIcon(LucideIcons.chevronRight);
      expect({
        for (var i = 0; i < arrows.evaluate().length; i++) tester.getCenter(arrows.at(i)).dx
      }, hasLength(1));
      semantics.dispose();
      await drain(tester);
    });

    testWidgets('no data yet → only the label', (tester) async {
      await pumpAccount(tester, AccountApi(), overrides: [
        currentMeProvider.overrideWithValue(null),
      ]);
      final row = find.ancestor(
          of: find.text(_l.settings_email), matching: find.byType(InkWell)).first;
      expect(find.descendant(of: row, matching: find.byType(Text)), findsOneWidget);
      expect(tester.getSize(row).height, 56);
      await drain(tester);
    });
  });
}

const _resendBtn = 'Kodu yenidən göndər';
const _deleteBtn = 'Hesabı həmişəlik sil';
const _codePath = '/v1/me/deletion-code';

Finder _countdown([int? s]) => s == null
    ? find.textContaining('sonra yenidən göndərmək olar')
    : find.text(_l.code_resend_in(s));

Finder get _spinner => find.byType(CircularProgressIndicator);
Pinput _pin(WidgetTester t) => t.widget<Pinput>(find.byType(Pinput));
bool _enabled<T extends ButtonStyleButton>(WidgetTester t, String text) =>
    t.widget<T>(find.widgetWithText(T, text)).onPressed != null;

Future<(int, Object)?> Function(RequestOptions) _on(
        String path, Future<(int, Object)?> Function(RequestOptions o) f) =>
    (o) async => o.path == path ? f(o) : null;

/// Warning screen → «Kodu göndər».
Future<void> _openCode(WidgetTester tester, AccountApi api) async {
  await pumpAccount(tester, api, home: const DeleteAccountScreen());
  await tapText(tester, 'Kodu göndər');
}

Future<void> _wait(WidgetTester tester, int seconds) async {
  await tester.pump(Duration(seconds: seconds));
  await settle(tester, 2);
}

/// Two taps before the next frame.
Future<void> _doubleTap(WidgetTester tester, [String text = _resendBtn]) async {
  await tester.tap(find.text(text));
  await tester.tap(find.text(text));
  await settle(tester);
}

Future<List<String>> _logged(Future<void> Function() act) async {
  final logs = <String>[];
  final old = debugPrint;
  debugPrint = (m, {wrapWidth}) => logs.add(m ?? '');
  try {
    await act();
  } finally {
    debugPrint = old;
  }
  return logs;
}

void resendTests() {
  group('delete account', () {
    testWidgets('AC1: hint and a 60 s countdown, then the button; one request',
        (tester) async {
      final api = AccountApi();
      await _openCode(tester, api);
      expect(find.text(_l.code_check_spam), findsOneWidget);
      expect(find.textContaining(RegExp(r'^(60|59)\u00a0san sonra')), findsOneWidget);
      expect(find.text(_resendBtn), findsNothing);
      await _wait(tester, 60);
      expect(_countdown(), findsNothing);
      expect(find.text(_resendBtn), findsOneWidget);
      await _wait(tester, 600);
      expect(api.fake.count(_codePath), 1);
      await drain(tester);
    });

    testWidgets('AC2: resend → empty focused field, new countdown, new id '
        'deletes', (tester) async {
      var n = 0;
      final api = AccountApi();
      api.answer =
          _on(_codePath, (_) async => (202, _challenge('d${++n}')));
      await _openCode(tester, api);
      await _wait(tester, 61);
      await enterCode(tester, '1234');
      _pin(tester).focusNode!.unfocus();
      await tapText(tester, _resendBtn);
      expect(_pin(tester).controller!.text, isEmpty);
      expect(_pin(tester).focusNode!.hasFocus, isTrue);
      expect(_countdown(), findsOneWidget);
      expect(find.text(_resendBtn), findsNothing);
      await enterCode(tester, '123456');
      await tapText(tester, _deleteBtn);
      expect(api.last('DELETE', '/v1/me').data,
          {'challengeId': 'd2', 'code': '123456'});
      await drain(tester);
    });

    testWidgets('AC3: while the resend is in flight', (tester) async {
      final hold = Completer<void>();
      var n = 0;
      final api = AccountApi();
      api.answer = _on(_codePath, (_) async {
        if (++n == 1) return null;
        await hold.future;
        return (503, err('EMAIL_SEND_FAILED'));
      });
      await _openCode(tester, api);
      await enterCode(tester, '123456');
      await _wait(tester, 61);
      await tapText(tester, _resendBtn);
      expect(_spinner, findsOneWidget);
      expect(find.text(_resendBtn), findsNothing);
      expect(_enabled<FilledButton>(tester, _deleteBtn), isFalse);
      expect(_pin(tester).focusNode!.hasFocus, isTrue);
      tester.testTextInput.enterText('999999');
      await settle(tester, 2);
      expect(_pin(tester).controller!.text, '123456');
      hold.complete();
      await settle(tester);
      expect(_spinner, findsNothing);
      expect(_enabled<FilledButton>(tester, _deleteBtn), isTrue);
      await drain(tester);
    });

    testWidgets('AC4: two taps in one frame → one request', (tester) async {
      final api = AccountApi();
      await _openCode(tester, api);
      await _wait(tester, 61);
      await _doubleTap(tester);
      expect(api.fake.count(_codePath), 2);
      await drain(tester);
    });

    testWidgets('AC4: first step, two taps in one frame → one request',
        (tester) async {
      final api = AccountApi();
      await pumpAccount(tester, api, home: const DeleteAccountScreen());
      await _doubleTap(tester, 'Kodu göndər');
      expect(api.fake.count(_codePath), 1);
      expect(find.byType(Pinput), findsOneWidget);
      await drain(tester);
    });

    testWidgets('rule 20: errors are announced, ticking countdowns are not',
        (tester) async {
      final semantics = tester.ensureSemantics();
      final api = AccountApi();
      await _openCode(tester, api);
      expect(tester.getSemantics(_countdown()),
          isNot(containsSemantics(isLiveRegion: true)));
      await enterCode(tester, '111111');
      await tapText(tester, _deleteBtn);
      expect(tester.getSemantics(find.text(_l.err_otp_attempts_left(2))),
          containsSemantics(isLiveRegion: true));
      expect(tester.getSemantics(_countdown()),
          isNot(containsSemantics(isLiveRegion: true)));
      api.answer = (o) async =>
          o.method == 'DELETE' ? (429, err('OTP_ATTEMPTS_EXCEEDED')) : null;
      await enterCode(tester, '123456');
      await tapText(tester, _deleteBtn);
      expect(
          tester.getSemantics(find.text(_l.limit_attempts)),
          containsSemantics(
              label: _l.limit_attempts, isLiveRegion: true));
      final ticking = tester.getSemantics(find.textContaining(RegExp(r'^\d+:')));
      expect(ticking.label, matches(r'^\d+:\d\d sonra yenidən cəhd edin$'));
      expect(ticking, isNot(containsSemantics(isLiveRegion: true)));
      semantics.dispose();
      await drain(tester);
    });

    testWidgets('AC4: resend and delete in one frame → only the resend',
        (tester) async {
      final api = AccountApi();
      await _openCode(tester, api);
      await enterCode(tester, '123456');
      await _wait(tester, 61);
      await tester.tap(find.text(_resendBtn));
      await tester.tap(find.text(_deleteBtn));
      await settle(tester);
      expect(api.fake.count(_codePath), 2);
      expect(api.called('DELETE', '/v1/me'), isFalse);
      await drain(tester);
    });

    testWidgets('AC4: the resend is inactive while deleting', (tester) async {
      final api = AccountApi()..hold = Completer<void>();
      await _openCode(tester, api);
      await enterCode(tester, '111111');
      await _wait(tester, 61);
      await tapText(tester, _deleteBtn);
      expect(_enabled<TextButton>(tester, _resendBtn), isFalse);
      api.hold!.complete();
      await settle(tester);
      expect(_enabled<TextButton>(tester, _resendBtn), isTrue);
      await drain(tester);
    });

    testWidgets('AC5: offline → digits and id stay; online → a new code',
        (tester) async {
      var offline = false;
      var n = 0;
      final api = AccountApi();
      api.answer = _on(_codePath, (o) async {
        if (offline) {
          throw DioException.connectionError(
              requestOptions: o, reason: 'offline');
        }
        return (202, _challenge('d${++n}'));
      });
      await _openCode(tester, api);
      await enterCode(tester, '123456');
      await _wait(tester, 61);
      offline = true;
      await tapText(tester, _resendBtn);
      expect(find.text(_l.err_network), findsOneWidget);
      expect(_pin(tester).controller!.text, '123456');
      expect(_enabled<TextButton>(tester, _resendBtn), isTrue);
      await tapText(tester, _deleteBtn);
      expect((api.last('DELETE', '/v1/me').data as Map)['challengeId'], 'd1');
      await drain(tester);
    });

    testWidgets('AC5: after the network is back the resend works',
        (tester) async {
      var offline = false;
      final api = AccountApi();
      api.answer = _on(_codePath, (o) async => offline
          ? throw DioException.connectionError(
              requestOptions: o, reason: 'offline')
          : null);
      await _openCode(tester, api);
      await enterCode(tester, '123456');
      await _wait(tester, 61);
      offline = true;
      await tapText(tester, _resendBtn);
      offline = false;
      await tapText(tester, _resendBtn);
      expect(find.text(_l.err_network), findsNothing);
      expect(_pin(tester).controller!.text, isEmpty);
      expect(_countdown(), findsOneWidget);
      await drain(tester);
    });

    for (final (header, seconds) in [('42', 42), (null, 60)]) {
      testWidgets('AC6: 429 OTP_RESEND_TOO_EARLY, Retry-After $header → only '
          'a countdown', (tester) async {
        var n = 0;
        final api = AccountApi();
        api.answer = _on(_codePath, (_) async {
          if (++n == 1) return null;
          if (header != null) api.fake.headers['retry-after'] = header;
          return (429, err('OTP_RESEND_TOO_EARLY'));
        });
        await _openCode(tester, api);
        await _wait(tester, 61);
        await tester.tap(find.text(_resendBtn));
        await settle(tester, 3);
        expect(_countdown(seconds), findsOneWidget);
        expect(find.byIcon(LucideIcons.circleAlert), findsNothing);
        await drain(tester);
      });
    }

    for (final (name, status, body, text) in <(String, int, Object, String)>[
      ('OTP_SEND_LIMIT', 429, err('OTP_SEND_LIMIT'), _l.limit_codes),
      ('RATE_LIMITED', 429, err('RATE_LIMITED'), _l.limit_requests),
      ('503', 503, err('EMAIL_SEND_FAILED'), _l.err_email_send_failed),
      (
        '409 with date',
        409,
        {
          ...err('DELETE_LOCKED_RECENT_EMAIL_CHANGE'),
          'details': {'lockedUntil': '2026-12-29T22:00:00Z'}
        },
        _l.err_delete_locked_email_until('30 dekabr, 02:00')
      ),
      (
        '409 no date',
        409,
        err('DELETE_LOCKED_RECENT_EMAIL_CHANGE'),
        _l.err_delete_locked_email
      ),
      ('500', 500, <String, Object>{}, _l.error_generic),
      ('202 off contract', 202, <String, Object>{}, _l.error_generic),
    ]) {
      testWidgets('AC7: resend answers $name → its text, digits stay',
          (tester) async {
        var n = 0;
        final api = AccountApi();
        api.answer =
            _on(_codePath, (_) async => ++n == 1 ? null : (status, body));
        await _openCode(tester, api);
        await enterCode(tester, '123456');
        await _wait(tester, 61);
        await tapText(tester, _resendBtn);
        expect(find.text(text), findsOneWidget);
        expect(_pin(tester).controller!.text, '123456');
        expect(_spinner, findsNothing);
        // TECH-175 item 11 replaces AC7 for the two limits: no resend until
        // the wait ends.
        if (name == 'OTP_SEND_LIMIT' || name == 'RATE_LIMITED') {
          expect(find.text(_resendBtn), findsNothing);
        } else {
          expect(_enabled<TextButton>(tester, _resendBtn), isTrue);
        }
        expect(_enabled<FilledButton>(tester, _deleteBtn), isTrue);
        await drain(tester);
      });
    }

    testWidgets('AC8: OTP_EXPIRED → empty cells, message, resend at once',
        (tester) async {
      final api = AccountApi();
      api.answer = (o) async =>
          o.method == 'DELETE' ? (400, err('OTP_EXPIRED')) : null;
      await _openCode(tester, api);
      await enterCode(tester, '123456');
      await tapText(tester, _deleteBtn);
      expect(_pin(tester).controller!.text, isEmpty);
      expect(_pin(tester).enabled, isTrue);
      expect(_pin(tester).focusNode!.hasFocus, isFalse);
      expect(find.text(_l.err_otp_expired), findsOneWidget);
      expect(_enabled<TextButton>(tester, _resendBtn), isTrue);
      expect(_countdown(), findsNothing);
      await drain(tester);
    });

    for (final onResend in [false, true]) {
      testWidgets('AC9: attempts exceeded on ${onResend ? 'resend' : 'delete'} '
          '→ locked for 10:00, then expired', (tester) async {
        var n = 0;
        final api = AccountApi();
        api.answer = (o) async {
          final exceeded = onResend
              ? o.path == _codePath && ++n == 2
              : o.method == 'DELETE';
          if (!exceeded) return null;
          api.fake.headers['retry-after'] = '600';
          return (429, err('OTP_ATTEMPTS_EXCEEDED'));
        };
        await _openCode(tester, api);
        await enterCode(tester, '123456');
        await _wait(tester, 61);
        await tester.tap(find.text(onResend ? _resendBtn : _deleteBtn));
        await settle(tester, 3);
        api.fake.headers.clear();
        expect(find.text(_l.retry_in('10:00')), findsOneWidget);
        expect(find.text(_l.limit_attempts), findsOneWidget);
        expect(_pin(tester).controller!.text, isEmpty);
        expect(_pin(tester).enabled, isFalse);
        expect(_pin(tester).focusNode!.hasFocus, isFalse);
        expect(_enabled<FilledButton>(tester, _deleteBtn), isFalse);
        expect(find.text(_resendBtn), findsNothing);
        expect(find.text(_l.code_check_spam), findsNothing);
        expect(_spinner, findsNothing);
        await _wait(tester, 600);
        expect(find.text(_l.err_otp_expired), findsOneWidget);
        expect(_pin(tester).enabled, isTrue);
        final sent = api.fake.count(_codePath);
        await tapText(tester, _resendBtn);
        expect(api.fake.count(_codePath), sent + 1);
        expect(find.text(_l.err_otp_expired), findsNothing);
        await drain(tester);
      });
    }

    testWidgets('AC9: no Retry-After → 10:00', (tester) async {
      final api = AccountApi();
      api.answer = (o) async =>
          o.method == 'DELETE' ? (429, err('OTP_ATTEMPTS_EXCEEDED')) : null;
      await _openCode(tester, api);
      await enterCode(tester, '123456');
      await tester.tap(find.text(_deleteBtn));
      await settle(tester, 3);
      expect(find.text(_l.retry_in('10:00')), findsOneWidget);
      await drain(tester);
    });

    testWidgets('AC10: wrong code → attempts left, countdown goes on, nothing '
        'wiped', (tester) async {
      final api = AccountApi();
      final cache = await pumpAccount(tester, api,
          home: const DeleteAccountScreen());
      await tapText(tester, 'Kodu göndər');
      await _wait(tester, 30);
      await enterCode(tester, '111111');
      await tapText(tester, _deleteBtn);
      expect(find.text(_l.err_otp_attempts_left(2)), findsOneWidget);
      expect(find.textContaining(RegExp(r'^(2\d)\u00a0san sonra')), findsOneWidget);
      expect(cache.wipes, 0);
      expect(await _stored('sheasy_refresh_token'), 'ref-1');
      await drain(tester);
    });

    testWidgets('AC11: leave and come back → first step, countdown instead of '
        'an error', (tester) async {
      var n = 0;
      final api = AccountApi();
      api.answer = _on(_codePath, (_) async {
        if (++n == 1) return null;
        api.fake.headers['retry-after'] = '50';
        return (429, err('OTP_RESEND_TOO_EARLY'));
      });
      await pumpAccount(tester, api);
      await tapText(tester, 'Hesabı sil');
      await tapText(tester, 'Kodu göndər');
      await _wait(tester, 10);
      await tester.tap(find.byType(BackButton));
      await settle(tester);
      await tapText(tester, 'Hesabı sil');
      expect(find.byType(Pinput), findsNothing);
      expect(_countdown(), findsNothing);
      await tester.tap(find.text('Kodu göndər'));
      await settle(tester, 3);
      expect(_countdown(50), findsOneWidget);
      expect(find.text(_l.limit_requests), findsNothing);
      expect(_enabled<FilledButton>(tester, 'Kodu göndər'), isFalse);
      await _wait(tester, 50);
      expect(_countdown(), findsNothing);
      expect(_enabled<FilledButton>(tester, 'Kodu göndər'), isTrue);
      await drain(tester);
    });

    for (final dark in [false, true]) {
      testWidgets('TECH-117 AC7: the inactive label is readable, dark: $dark',
          (tester) async {
        final t = dark ? AppTokens.dark : AppTokens.light;
        final api = AccountApi();
        api.answer = _on(_codePath, (_) async {
          api.fake.headers['retry-after'] = '50';
          return (429, err('OTP_RESEND_TOO_EARLY'));
        });
        Color? fill() => tester
            .widget<Material>(find
                .descendant(
                    of: find.byType(FilledButton),
                    matching: find.byType(Material))
                .first)
            .color;
        void expectInactive(String text) {
          final c = Theme.of(tester.element(find.text(text))).colorScheme;
          expect(textColor(tester, find.text(text)), t.textOnAccentDisabled);
          expect(fill()!.toARGB32(), c.onSurface.withValues(alpha: 0.12).toARGB32());
        }

        await pumpAccount(tester, api,
            home: const DeleteAccountScreen(), dark: dark);
        await tapText(tester, 'Kodu göndər');
        expect(_countdown(50), findsOneWidget);
        expectInactive('Kodu göndər');
        api.answer = null;
        await _wait(tester, 50);
        await tapText(tester, 'Kodu göndər');
        await enterCode(tester, '12345');
        expectInactive(_deleteBtn);
        await enterCode(tester, '123456');
        expect(fill(), AppStatusFill.error);
        expect(textColor(tester, find.text(_deleteBtn)), AppStatusFill.onFill);
        await drain(tester);
      });
    }

    testWidgets('AC12: closed during the resend → no errors', (tester) async {
      final hold = Completer<void>();
      var n = 0;
      final api = AccountApi();
      api.answer = _on(_codePath, (_) async {
        if (++n == 1) return null;
        await hold.future;
        return (429, err('OTP_ATTEMPTS_EXCEEDED'));
      });
      await pumpAccount(tester, api);
      await tapText(tester, 'Hesabı sil');
      await tapText(tester, 'Kodu göndər');
      await _wait(tester, 61);
      await tapText(tester, _resendBtn);
      await tester.tap(find.byType(BackButton));
      await settle(tester);
      hold.complete();
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text(_l.limit_attempts), findsNothing);
      await drain(tester);
    });

    testWidgets('AC13: the sixth digit sends nothing', (tester) async {
      final api = AccountApi();
      await _openCode(tester, api);
      await enterCode(tester, '123456');
      await _wait(tester, 61);
      expect(api.called('DELETE', '/v1/me'), isFalse);
      expect(api.fake.count(_codePath), 1);
      await drain(tester);
    });

    testWidgets('AC20: no code, id, e-mail or token in the logs',
        (tester) async {
      var offline = false;
      var n = 0;
      final api = AccountApi();
      api.answer = (o) async {
        if (o.method == 'DELETE') return (429, err('OTP_ATTEMPTS_EXCEEDED'));
        if (o.path != _codePath) return null;
        if (offline) {
          throw DioException.connectionError(
              requestOptions: o, reason: 'offline');
        }
        return (202, _challenge('secret-id-${++n}'));
      };
      final logs = await _logged(() async {
        await _openCode(tester, api);
        await _wait(tester, 61);
        await tapText(tester, _resendBtn); // AC2
        await _wait(tester, 61);
        await enterCode(tester, '123456');
        offline = true;
        await tapText(tester, _resendBtn); // AC5
        await tapText(tester, _deleteBtn); // AC9
      });
      final all = logs.join('\n');
      for (final secret in ['123456', 'secret-id', 'ali@', 'acc-1', 'ref-1']) {
        expect(all.contains(secret), isFalse, reason: secret);
      }
      await drain(tester);
    });

    for (final locale in ['az', 'ru', 'en']) {
      for (final dark in [false, true]) {
        for (final state in ['AC1', 'AC8', 'AC9']) {
          testWidgets('AC19: $state fits at 320, text ×2, $locale, dark: $dark',
              (tester) async {
            tester.platformDispatcher.textScaleFactorTestValue = 2;
            addTearDown(
                tester.platformDispatcher.clearTextScaleFactorTestValue);
            final l = lookupAppLocalizations(Locale(locale));
            final api = AccountApi();
            api.answer = (o) async => o.method != 'DELETE'
                ? null
                : state == 'AC8'
                    ? (400, err('OTP_EXPIRED'))
                    : (429, err('OTP_ATTEMPTS_EXCEEDED'));
            await pumpAccount(tester, api,
                home: const DeleteAccountScreen(),
                dark: dark,
                locale: Locale(locale));
            tester.view.physicalSize = const Size(320, 568);
            await settle(tester);
            await loadInter(tester);
            await tapText(tester, l.delete_send_code);
            if (state != 'AC1') {
              await enterCode(tester, '123456');
              await tapText(tester, l.delete_confirm_btn);
            }
            final last = switch (state) {
              'AC9' => find.text(l.limit_attempts),
              'AC8' => find.text(l.code_resend),
              _ => find.byType(ResendCountdown),
            };
            await tester.scrollUntilVisible(last, 100,
                scrollable: find
                    .descendant(
                        of: find.byType(ListView),
                        matching: find.byType(Scrollable))
                    .first);
            expectNotCut(tester, find.byType(Scaffold));
            if (state == 'AC8') {
              expect(
                  tester
                      .getSize(find.widgetWithText(TextButton, l.code_resend))
                      .height,
                  greaterThanOrEqualTo(44));
            }
            expect(tester.takeException(), isNull);
            await drain(tester);
          });
        }
      }
    }
  });

  group('email change', () {
    Future<AccountApi> openStep(WidgetTester tester,
        {bool second = false, AccountApi? api}) async {
      final a = api ?? AccountApi();
      await pumpAccount(tester, a, home: const EmailChangeScreen());
      await tester.enterText(find.byType(TextField), 'yeni@salon.az');
      await tester.pump();
      await tapText(tester, 'Kodu göndər');
      if (second) await enterCode(tester, '123456');
      return a;
    }

    const changePath = '/v1/me/email/change';

    testWidgets('TECH-119 AC5: the example is refused before any tap; other '
        'wrong addresses after it', (tester) async {
      final semantics = tester.ensureSemantics();
      final api = AccountApi();
      await pumpAccount(tester, api, home: const EmailChangeScreen());
      final field = find.byType(TextField);
      for (final typed in [exampleEmail, 'Tural@Sheasy.AZ']) {
        await tester.enterText(field, typed);
        await tester.pump();
        expect(tester.getSemantics(find.text(_l.email_is_example)),
            containsSemantics(isLiveRegion: true)); // AC8
        await tapText(tester, 'Kodu göndər');
        expect(find.text(_l.email_is_example), findsOneWidget);
        expect(find.text(_l.err_email_invalid), findsNothing);
        expect(find.byType(Pinput), findsNothing);
      }
      await tester.enterText(field, '$exampleEmail.com');
      await tester.pump();
      expect(find.text(_l.email_is_example), findsNothing);
      expect(find.text(_l.err_email_invalid), findsNothing);

      // TECH-175 item 4: the hint names what is wrong, red after a tap.
      await tester.enterText(field, 'aynur@gmail');
      await tester.pump();
      await tapText(tester, 'Kodu göndər');
      final t = tester.element(field).tokens;
      expect(tester.widget<Text>(find.text(_l.email_need_domain)).style!.color,
          t.statusError);
      expect(api.fake.count(changePath), 0);
      semantics.dispose();
      await drain(tester);
    });

    for (final locale in ['az', 'ru', 'en']) {
      for (final dark in [false, true]) {
        testWidgets('TECH-119 AC7: 320, text ×2, $locale, dark: $dark',
            (tester) async {
          useTextScale(tester, 2);
          final l = lookupAppLocalizations(Locale(locale));
          await pumpAccount(tester, AccountApi(),
              home: const EmailChangeScreen(),
              dark: dark,
              locale: Locale(locale));
          tester.view.physicalSize = const Size(320, 568);
          await settle(tester);
          await loadInter(tester);
          await tester.enterText(find.byType(TextField), exampleEmail);
          await settle(tester, 2);
          expect(find.text(l.email_is_example), findsOneWidget);
          await tester.ensureVisible(find.byType(FilledButton));
          await settle(tester, 2);
          expectNotCut(tester, find.byType(ListView));
          expect(find.byType(FilledButton).hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
          await drain(tester);
        });
      }
    }

    testWidgets('TECH-119 AC9: the current address is the example: codes for '
        'it are still sent', (tester) async {
      final api = AccountApi();
      api.me = {...api.me, 'email': exampleEmail};
      await openStep(tester, api: api);
      expect(api.fake.count(changePath), 1);
      expect(find.text(_l.email_change_code_current(exampleEmail)),
          findsOneWidget);
      await drain(tester);

      await _openCode(tester, api);
      expect(api.fake.count(_codePath), 1);
      expect(find.byType(Pinput), findsOneWidget);
      await drain(tester);
    });

    testWidgets('AC4: address step, two taps in one frame → one request',
        (tester) async {
      final api = AccountApi();
      await pumpAccount(tester, api, home: const EmailChangeScreen());
      await tester.enterText(find.byType(TextField), 'yeni@salon.az');
      await tester.pump();
      await _doubleTap(tester, 'Kodu göndər');
      expect(api.fake.count('/v1/me/email/change'), 1);
      await drain(tester);
    });

    testWidgets('current step: Back waits for the answer of a resend',
        (tester) async {
      final api = await openStep(tester);
      await _wait(tester, 61);
      final hold = api.holdCodes = Completer<void>();
      await tapText(tester, _resendBtn);
      await tester.binding.handlePopRoute(); // the system «Back»
      await settle(tester, 2);
      expect(find.byType(Pinput), findsOneWidget);
      expect(find.byType(BackButton), findsNothing); // greyed, no action
      hold.complete();
      await settle(tester);
      await tester.tap(find.byType(BackButton));
      await settle(tester);
      expect(find.byType(Pinput), findsNothing);
      await drain(tester);
    });

    for (final second in [false, true]) {
      final step = second ? 'new' : 'current';
      final path = second ? '/v1/me/email/resend-new' : '/v1/me/email/change';

      testWidgets('AC4: $step step, two taps in one frame → one request',
          (tester) async {
        final api = await openStep(tester, second: second);
        await _wait(tester, 61);
        final sent = api.fake.count(path);
        await _doubleTap(tester);
        expect(api.fake.count(path), sent + 1);
        await drain(tester);
      });

      testWidgets('AC14: $step step, resend too early → only a countdown',
          (tester) async {
        final api = await openStep(tester, second: second);
        await _wait(tester, 61);
        api.answer = _on(path, (_) async {
          api.fake.headers['retry-after'] = '42';
          return (429, err('OTP_RESEND_TOO_EARLY'));
        });
        await enterCode(tester, '12');
        await tester.tap(find.text(_resendBtn));
        await settle(tester, 3);
        expect(_countdown(42), findsOneWidget);
        expect(find.text(_l.limit_requests), findsNothing);
        expect(_pin(tester).controller!.text, '12');
        await drain(tester);
      });

      testWidgets('AC17: $step step, the hint and a spinner while resending',
          (tester) async {
        final api = await openStep(tester, second: second);
        expect(find.text(_l.code_check_spam), findsOneWidget);
        await _wait(tester, 61);
        final hold = api.holdCodes = Completer<void>();
        await tapText(tester, _resendBtn);
        expect(_spinner, findsOneWidget);
        expect(find.text(_resendBtn), findsNothing);
        hold.complete();
        await settle(tester);
        expect(_spinner, findsNothing);
        await drain(tester);
      });
    }

    testWidgets('AC14: too early on verify-current → the reason and the wait',
        (tester) async {
      final api = await openStep(tester);
      api.answer = _on('/v1/me/email/verify-current',
          (_) async => (429, err('OTP_RESEND_TOO_EARLY')));
      await enterCode(tester, '123456');
      expect(find.text(_l.limit_requests), findsOneWidget);
      await drain(tester);
    });

    testWidgets('AC15: verify-current expired → empty cells, resend at once',
        (tester) async {
      final api = await openStep(tester);
      api.answer = _on('/v1/me/email/verify-current',
          (_) async => (400, err('OTP_EXPIRED')));
      await enterCode(tester, '123456');
      expect(_pin(tester).controller!.text, isEmpty);
      expect(_pin(tester).focusNode!.hasFocus, isFalse);
      expect(find.text(_l.err_otp_expired), findsOneWidget);
      expect(find.text(_resendBtn), findsOneWidget);
      await drain(tester);
    });

    for (final path in ['/v1/me/email/confirm', '/v1/me/email/resend-new']) {
      testWidgets('AC16: ${path.split('/').last} expired → address step, send '
          'again', (tester) async {
        final api = await openStep(tester, second: true);
        api.answer = _on(path, (_) async => (400, err('OTP_EXPIRED')));
        if (path.endsWith('confirm')) {
          await enterCode(tester, '123456');
        } else {
          await _wait(tester, 61);
          await tapText(tester, _resendBtn);
        }
        expect(find.byType(Pinput), findsNothing);
        expect(
            tester.widget<TextField>(find.byType(TextField)).controller!.text,
            'yeni@salon.az');
        expect(find.text(_l.err_otp_expired), findsOneWidget);
        expect(find.byType(EmailMaybeChangedHint), findsNothing);
        await tapText(tester, 'Kodu göndər');
        expect((api.last('POST', '/v1/me/email/change').data as Map)['newEmail'],
            'yeni@salon.az');
        expect(api.fake.count('/v1/me/email/change'), 2);
        expect(find.byType(Pinput), findsOneWidget);
        await drain(tester);
      });
    }
  });
}
