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
import 'package:sheasy/features/auth/domain/sign_in_providers.dart';
import 'package:sheasy/features/auth/presentation/sign_in_screen.dart';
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

  late final fake = FakeBackend((o) async {
    final body = o.data is Map ? o.data as Map : const {};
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
      await tapText(tester, 'E-poçtu dəyiş');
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
        await tapText(tester, 'E-poçtu dəyiş');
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
      await tapText(tester, 'E-poçtu dəyiş');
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
        await tapText(tester, 'E-poçtu dəyiş');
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
        expect(find.text(apiErrorText(_l, apiErrorMessageKey(code))), findsOneWidget);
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
      expect(hint, findsOneWidget);

      await tester.pump(const Duration(seconds: 61));
      await tapText(tester, 'Kodu yenidən göndər');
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
      expect(find.text('Yeni e-poçt'), findsOneWidget);
      expect(find.byType(Pinput), findsNothing);
      await drain(tester);
    });
  });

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
