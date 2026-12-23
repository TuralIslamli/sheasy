import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pinput/pinput.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/session_store.dart';
import 'package:sheasy/features/auth/domain/email_format.dart';
import 'package:sheasy/features/auth/domain/sign_in_providers.dart';
import 'package:sheasy/features/auth/presentation/widgets/email_maybe_changed_hint.dart';
import 'package:sheasy/features/auth/presentation/email_code_screen.dart';
import 'package:sheasy/features/auth/presentation/email_entry_screen.dart';
import 'package:sheasy/features/auth/presentation/sign_in_screen.dart';
import 'package:sheasy/features/auth/presentation/widgets/social_sign_in_button.dart';
import 'package:sheasy/features/legal/legal_versions.dart';
import 'package:sheasy/features/onboarding/presentation/sector_step.dart';
import 'package:sheasy/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api/fake_backend.dart';
import '../../test_me.dart';
import 'auth_harness.dart';

const emailBtn = 'E\u2011poçt ilə davam et';
const sendBtn = 'Kodu göndər';
const legalUpdated =
    'Şərtlər yeniləndi. Yeni hesab yaratmaq üçün tətbiqi yeniləyin';

/// The disk refuses to delete the previous account's cache.
class _BrokenCache extends NoDiskCache {
  @override
  Future<void> wipe() async => throw HiveError('disk');
}

bool emailButtonEnabled(WidgetTester t) =>
    t.widget<SocialSignInButton>(find.byType(SocialSignInButton)).onPressed != null;

bool sendEnabled(WidgetTester t) =>
    t.widget<FilledButton>(find.widgetWithText(FilledButton, sendBtn)).onPressed !=
    null;

Future<void> openEmail(WidgetTester tester) async {
  await tester.tap(find.text(emailBtn));
  await settle(tester);
}

Future<void> sendCode(WidgetTester tester, String email) async {
  await tester.enterText(find.byType(TextField), email);
  await tester.pump();
  await tester.tap(find.text(sendBtn));
  await settle(tester);
}

Future<void> typeCode(WidgetTester tester, String code) async {
  await tester.enterText(find.byType(Pinput), code);
  await settle(tester, 8);
}

void main() {
  group('SignInScreen', () {
    for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
      testWidgets('only «E-poçt ilə davam et» before AUTH-02 (D-89) on '
          '${platform.name}', (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        await pumpAuth(tester, backend());
        expect(find.byType(SocialSignInButton), findsOneWidget);
        expect(find.text(emailBtn), findsOneWidget);
        expect(find.textContaining('Apple'), findsNothing);
        expect(find.textContaining('Google'), findsNothing);
        debugDefaultTargetPlatformOverride = null;
        await drain(tester);
      });
    }

    testWidgets('legal loading → disabled; failure → banner, retry reloads',
        (tester) async {
      var calls = 0;
      final gate = Completer<void>();
      await pumpAuth(
          tester,
          backend(legal: (_) async {
            calls++;
            if (calls == 1) await gate.future; // fails: no response
            return (200, legalV1);
          }));
      expect(emailButtonEnabled(tester), isFalse, reason: 'loading');
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      gate.completeError(StateError('offline'));
      await settle(tester);
      expect(find.text('İnternet bağlantısı yoxdur'), findsOneWidget);
      expect(emailButtonEnabled(tester), isFalse, reason: 'failed');

      await tester.tap(find.text('Yenidən cəhd et'));
      await settle(tester);
      expect(calls, 2);
      expect(find.text('İnternet bağlantısı yoxdur'), findsNothing);
      expect(emailButtonEnabled(tester), isTrue);
      await drain(tester);
    });

    testWidgets('AC-V4: server versions = bundled → no banner', (tester) async {
      await pumpAuth(tester, backend());
      expect(find.text(legalUpdated), findsNothing);
      expect(emailButtonEnabled(tester), isTrue);
      await drain(tester);
    });

    testWidgets('AC-V2/AC-V1: server versions differ → banner, buttons enabled, '
        'verify sends the bundled versions', (tester) async {
      final fake = backend(
          legal: (_) async => (
                200,
                {'termsVersion': '2027-01-01', 'privacyPolicyVersion': '2026-12-01'}
              ),
          verify: (_) async => (200, session(isNewUser: true)));
      // The Sector step after sign-in needs a tall surface.
      await pumpAuth(tester, fake,
          secure: {SessionStore.lastEmailKey: 'aynur@salon.az'},
          size: const Size(430, 1400));
      expect(find.text(legalUpdated), findsOneWidget);
      expect(emailButtonEnabled(tester), isTrue);

      await openEmail(tester);
      await tester.tap(find.text(sendBtn));
      await settle(tester);
      await typeCode(tester, '123456');
      await settle(tester);
      final body = fake.requests
          .firstWhere((r) => r.path == '/v1/auth/email/verify')
          .data as Map;
      expect(body['acceptedTermsVersion'], kTermsVersion);
      expect(body['acceptedPrivacyPolicyVersion'], kPrivacyPolicyVersion);
      await drain(tester);
    });

    testWidgets('session expired → Email pre-filled with the last email',
        (tester) async {
      await pumpAuth(tester, backend(),
          secure: {SessionStore.lastEmailKey: 'aynur@salon.az'});
      await openEmail(tester);
      expect(find.byType(EmailEntryScreen), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'aynur@salon.az');
      expect(sendEnabled(tester), isTrue);
      expect(find.byType(EmailMaybeChangedHint), findsNothing);
      await drain(tester);
    });

    testWidgets('after an unclear email change: empty field and the hint; a '
        'sign-in ends it', (tester) async {
      final semantics = tester.ensureSemantics();
      final c = await pumpAuth(tester,
          backend(verify: (_) async => (200, session(isNewUser: true))),
          secure: {SessionStore.lastEmailKey: 'aynur@salon.az'},
          size: const Size(430, 1400));
      c.read(emailChangeUncertainProvider.notifier).state = true;
      await openEmail(tester);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '');
      const hint = 'E\u2011poçt artıq dəyişdirilmiş ola bilər. Tətbiq yenidən giriş '
          'istəsə, yeni ünvanla daxil olun';
      expect(tester.getSemantics(find.text(hint)),
          containsSemantics(label: hint, isLiveRegion: true));
      semantics.dispose();

      await tester.enterText(find.byType(TextField), 'yeni@salon.az');
      await settle(tester, 2);
      await tester.tap(find.text(sendBtn));
      await settle(tester);
      await typeCode(tester, '123456');
      await settle(tester);
      expect(c.read(emailChangeUncertainProvider), isFalse);
      await drain(tester);
    });
  });

  group('EmailEntryScreen', () {
    testWidgets('aynur@ → «Kodu göndər» disabled with email_need_domain',
        (tester) async {
      await pumpAuth(tester, backend());
      await openEmail(tester);
      expect(sendEnabled(tester), isFalse, reason: 'empty');

      await tester.enterText(find.byType(TextField), 'aynur@');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await settle(tester);

      expect(
          find.text('@ işarəsindən sonra domeni yazın, məsələn: gmail.com'),
          findsOneWidget);
      expect(sendEnabled(tester), isFalse);
      await drain(tester);
    });

    testWidgets('send normalizes the email; Code screen shows it and a 60 s '
        'countdown, then «Kodu yenidən göndər»', (tester) async {
      final fake = backend();
      await pumpAuth(tester, fake);
      await openEmail(tester);
      await sendCode(tester, '  Aynur@Salon.AZ ');

      final start = fake.requests.firstWhere((r) => r.path == '/v1/auth/email/start');
      expect(start.data, {'email': 'aynur@salon.az', 'locale': 'az'});
      expect(find.byType(EmailCodeScreen), findsOneWidget);
      expect(textContaining('aynur@salon.az'), findsOneWidget);
      expect(textContaining('sonra yenidən göndərmək olar'), findsOneWidget);
      expect(find.text('Kodu yenidən göndər'), findsNothing);

      await tester.pump(const Duration(seconds: 61));
      await settle(tester, 2);
      expect(find.text('Kodu yenidən göndər'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('OTP_SEND_LIMIT → banner with countdown, button disabled',
        (tester) async {
      await pumpAuth(
          tester,
          backend(start: (_) async => (429, err('OTP_SEND_LIMIT'))),
          secure: {SessionStore.lastEmailKey: 'aynur@salon.az'});
      await openEmail(tester);
      await tester.tap(find.text(sendBtn));
      await settle(tester);
      expect(find.text('Çox sayda kod istənilib. Bir az sonra yenidən cəhd edin'),
          findsOneWidget);
      expect(textContaining('sonra yenidən cəhd edin'), findsWidgets);
      expect(sendEnabled(tester), isFalse);
      await drain(tester);
    });

    testWidgets('OTP_ATTEMPTS_EXCEEDED on start: editing the email clears it; '
        'RATE_LIMITED stays', (tester) async {
      var code = 'OTP_ATTEMPTS_EXCEEDED';
      await pumpAuth(tester, backend(start: (_) async => (429, err(code))),
          secure: {SessionStore.lastEmailKey: 'aynur@salon.az'});
      await openEmail(tester);
      await tester.tap(find.text(sendBtn));
      await settle(tester);
      const attempts = 'Çox sayda cəhd. 10 dəqiqə sonra yenidən cəhd edin';
      expect(find.text(attempts), findsOneWidget);
      expect(textContaining('10:00 sonra'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'leyla@salon.az');
      await settle(tester, 2);
      expect(find.text(attempts), findsNothing);
      expect(sendEnabled(tester), isTrue);

      code = 'RATE_LIMITED';
      await tester.tap(find.text(sendBtn));
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'aynur@salon.az');
      await settle(tester, 2);
      expect(find.text('Çox sayda sorğu. Sonra yenidən cəhd edin'), findsOneWidget);
      expect(sendEnabled(tester), isFalse);
      await drain(tester);
    });

    testWidgets('EMAIL_SEND_FAILED → banner, button stays enabled',
        (tester) async {
      await pumpAuth(tester, backend(start: (_) async => (503, err('EMAIL_SEND_FAILED'))),
          secure: {SessionStore.lastEmailKey: 'aynur@salon.az'});
      await openEmail(tester);
      await tester.tap(find.text(sendBtn));
      await settle(tester);
      expect(find.text('Məktubu göndərmək alınmadı. Yenidən cəhd edin'),
          findsOneWidget);
      expect(sendEnabled(tester), isTrue);
      await drain(tester);
    });
  });

  group('EmailCodeScreen', () {
    Future<FakeBackend> toCode(WidgetTester tester,
        {required Future<(int, Object)> Function(RequestOptions o) verify,
        Future<(int, Object)> Function(RequestOptions o)? start,
        MeResponse? me,
        List<Override> overrides = const []}) async {
      final fake = backend(verify: verify, start: start);
      // The current Sector step (UI-22 reworks it) needs a tall surface.
      await pumpAuth(tester, fake,
          secure: {SessionStore.lastEmailKey: 'aynur@salon.az'},
          me: me,
          overrides: overrides,
          size: const Size(430, 1400));
      await openEmail(tester);
      await tester.tap(find.text(sendBtn));
      await settle(tester);
      return fake;
    }

    int verifies(FakeBackend f) => f.count('/v1/auth/email/verify');

    testWidgets('6 digits → verify sent once; wrong code shakes and shows '
        'attempts left', (tester) async {
      final fake = await toCode(tester,
          verify: (_) async => (
                400,
                {...err('OTP_INVALID'), 'details': {'attemptsLeft': 2}}
              ));
      await typeCode(tester, '000000');

      expect(verifies(fake), 1);
      final body = fake.requests.last.data as Map;
      expect(body['code'], '000000');
      expect(body['challengeId'], challenge['challengeId']);
      expect(body['acceptedTermsVersion'], '2026-12-01');
      expect(body['acceptedPrivacyPolicyVersion'], '2026-12-01');
      expect(find.text('Kod yanlışdır. 2 cəhd qaldı'), findsOneWidget);

      await settle(tester, 6); // shake 400 ms, then the cells are cleared
      expect(tester.widget<Pinput>(find.byType(Pinput)).controller!.text, isEmpty);
      expect(verifies(fake), 1);
      await drain(tester);
    });

    testWidgets('TECH-81: the keyboard stays during verify and resend; typing '
        'then sends nothing', (tester) async {
      Completer<void>? hold;
      final fake = await toCode(tester, start: (_) async {
        await hold?.future;
        return (202, challenge);
      }, verify: (_) async {
        await hold?.future;
        return (400, {...err('OTP_INVALID'), 'details': {'attemptsLeft': 2}});
      });
      final pin = tester.widget<Pinput>(find.byType(Pinput));
      Future<void> check(Future<void> Function() act) async {
        final wait = hold = Completer<void>();
        tester.testTextInput.log.clear();
        await act();
        final (sent, code) = (fake.requests.length, pin.controller!.text);
        for (final typed in ['9', '999999']) {
          tester.testTextInput.enterText(typed);
          await settle(tester, 2);
        }
        expect(pin.controller!.text, code);
        expect(fake.requests.length, sent);
        expect(pin.focusNode!.hasFocus, isTrue);
        wait.complete();
        await settle(tester, 12);
        expect(pin.controller!.text, isEmpty);
        expect(pin.focusNode!.hasFocus, isTrue);
        expect(tester.testTextInput.isVisible, isTrue);
        expect(
            tester.testTextInput.log.map((c) => c.method),
            isNot(anyOf(contains('TextInput.hide'),
                contains('TextInput.clearClient'))));
      }

      await check(() => typeCode(tester, '000000'));
      await tester.pump(const Duration(seconds: 61));
      await tester.pump();
      await check(() async {
        await tester.tap(find.text('Kodu yenidən göndər'));
        await settle(tester, 2);
      });
      await drain(tester);
    });

    testWidgets('3 wrong codes → input disabled, 10:00 countdown, '
        'err_otp_attempts', (tester) async {
      var wrong = 0;
      final fake = await toCode(tester, verify: (_) async {
        wrong++;
        return wrong < 3
            ? (400, {...err('OTP_INVALID'), 'details': {'attemptsLeft': 3 - wrong}})
            : (429, err('OTP_ATTEMPTS_EXCEEDED'));
      });
      for (final c in ['000000', '111110', '222220']) {
        await typeCode(tester, c);
        await settle(tester, 6);
      }

      expect(verifies(fake), 3);
      expect(find.text('Çox sayda cəhd. 10 dəqiqə sonra yenidən cəhd edin'),
          findsOneWidget);
      // Started at 10:00; about a second has passed while the test settled.
      expect(find.textContaining(RegExp(r'^(10:00|9:5\d)$')), findsOneWidget);
      expect(tester.widget<Pinput>(find.byType(Pinput)).enabled, isFalse);
      expect(find.text('Kodu yenidən göndər'), findsNothing);
      await drain(tester);
    });

    testWidgets('lockout: after 10:00 the state is Expired, resend is back',
        (tester) async {
      await toCode(tester,
          verify: (_) async => (429, err('OTP_ATTEMPTS_EXCEEDED')));
      await typeCode(tester, '000000');
      final l = lookupAppLocalizations(const Locale('az'));
      expect(find.text(l.err_otp_attempts), findsOneWidget);

      await tester.pump(const Duration(minutes: 10));
      await settle(tester, 3);
      expect(find.text(l.err_otp_attempts), findsNothing);
      expect(find.text(l.err_otp_expired), findsOneWidget);
      expect(find.text(l.code_resend), findsOneWidget);
      expect(tester.widget<Pinput>(find.byType(Pinput)).enabled, isTrue);
      await drain(tester);
    });

    testWidgets('isNewUser = true → onboarding at the Sector step; tokens and '
        'email stored only in secure storage', (tester) async {
      // Any box the flow opened would leave a file here.
      final hive = Directory.systemTemp.createTempSync('hive');
      addTearDown(() => hive.deleteSync(recursive: true));
      Hive.init(hive.path);
      await toCode(tester, verify: (_) async => (200, session(isNewUser: true)));
      await typeCode(tester, '111111');
      await settle(tester);

      expect(find.byType(SectorStep), findsOneWidget);
      final all = await const FlutterSecureStorage().readAll();
      expect(all[SessionStore.accessTokenKey], 'acc-1');
      expect(all[SessionStore.refreshTokenKey], 'ref-1');
      expect(all[SessionStore.lastEmailKey], 'aynur@salon.az');
      // UI-21: nothing of the session in SharedPreferences or Hive.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), {'sheasy_dark'});
      expect(hive.listSync(), isEmpty);
      await drain(tester);
    });

    testWidgets('TECH-55: the cache wipe fails → error_generic, the screen '
        'works, nobody is signed in', (tester) async {
      await toCode(tester,
          verify: (_) async => (200, session()),
          overrides: [secureCacheProvider.overrideWithValue(_BrokenCache())]);
      await typeCode(tester, '123456');

      expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(tester.widget<Pinput>(find.byType(Pinput)).enabled, isTrue);
      expect(await SessionStore().refreshToken(), isNull);
      await drain(tester);
    });

    testWidgets('isNewUser = false and onboarding completed → Home',
        (tester) async {
      await toCode(tester, verify: (_) async => (200, session()));
      await typeCode(tester, '123456');
      await settle(tester);
      expect(find.byType(MainShell), findsOneWidget);
      await drain(tester);
    });

    testWidgets('existing user without onboarding → onboarding', (tester) async {
      await toCode(tester, verify: (_) async => (200, session()), me: testMe);
      await typeCode(tester, '123456');
      await settle(tester);
      expect(find.byType(SectorStep), findsOneWidget);
      await drain(tester);
    });

    testWidgets('AC-V3: LEGAL_VERSION_MISMATCH → Sign-in with err_legal_version; '
        'the next attempt uses the same challenge and the bundled versions, '
        'not details (FB-02)', (tester) async {
      var first = true;
      final fake = await toCode(tester, verify: (_) async {
        if (first) {
          first = false;
          return (
            400,
            {
              ...err('LEGAL_VERSION_MISMATCH'),
              'details': {
                'termsVersion': '2027-01-01',
                'privacyPolicyVersion': '2027-01-01',
              },
            }
          );
        }
        return (200, session(isNewUser: true));
      });
      await typeCode(tester, '123456');
      await settle(tester);

      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.text(legalUpdated), findsOneWidget);
      expect(emailButtonEnabled(tester), isTrue);

      await openEmail(tester);
      expect(find.byType(EmailCodeScreen), findsOneWidget);
      await typeCode(tester, '123456');
      await settle(tester);

      expect(fake.count('/v1/auth/email/start'), 1, reason: 'same challenge');
      final calls =
          fake.requests.where((r) => r.path == '/v1/auth/email/verify');
      expect(calls, hasLength(2));
      for (final r in calls) {
        final body = r.data as Map;
        expect(body['acceptedTermsVersion'], kTermsVersion);
        expect(body['acceptedPrivacyPolicyVersion'], kPrivacyPolicyVersion);
      }
      expect(find.byType(SectorStep), findsOneWidget);
      await drain(tester);
    });

    testWidgets('OTP_RESEND_TOO_EARLY on resend → no message, countdown from '
        'Retry-After (D-90)', (tester) async {
      var starts = 0;
      final fake = await toCode(tester,
          verify: (_) async => (200, session()),
          start: (_) async => ++starts == 1
              ? (202, challenge)
              : (429, err('OTP_RESEND_TOO_EARLY')));
      await tester.pump(const Duration(seconds: 61));
      await settle(tester, 2);
      await tester.tap(find.text('Kodu yenidən göndər'));
      await settle(tester);

      expect(fake.count('/v1/auth/email/start'), 2);
      expect(textContaining('Çox sayda'), findsNothing);
      expect(textContaining('sonra yenidən göndərmək olar'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('TECH-101 AC4: two taps on «Kodu göndər» in one frame → one '
        'request', (tester) async {
      final fake = backend();
      await pumpAuth(tester, fake,
          secure: {SessionStore.lastEmailKey: 'aynur@salon.az'});
      await openEmail(tester);
      await tester.tap(find.text(sendBtn));
      await tester.tap(find.text(sendBtn));
      await settle(tester);
      expect(fake.count('/v1/auth/email/start'), 1);
      expect(find.byType(EmailCodeScreen), findsOneWidget);
      await drain(tester);
    });

    for (final onEntry in [true, false]) {
      testWidgets('TECH-101 rule 20: attempts exceeded on '
          '${onEntry ? 'the address' : 'the code'} → the error is announced, '
          'its countdown is not', (tester) async {
        final semantics = tester.ensureSemantics();
        final exceeded = (429, err('OTP_ATTEMPTS_EXCEEDED'));
        await toCode(tester,
            start: (_) async => onEntry ? exceeded : (202, challenge),
            verify: (_) async => exceeded);
        if (!onEntry) await typeCode(tester, '123456');
        final text =
            lookupAppLocalizations(const Locale('az')).err_otp_attempts;
        expect(tester.getSemantics(find.text(text)),
            containsSemantics(label: text, isLiveRegion: true));
        expect(tester.getSemantics(find.textContaining(RegExp(r'\d+:\d\d'))),
            isNot(containsSemantics(isLiveRegion: true)));
        semantics.dispose();
        await drain(tester);
      });
    }

    testWidgets('TECH-101 AC4: two taps on resend in one frame → one request',
        (tester) async {
      final fake = await toCode(tester, verify: (_) async => (200, session()));
      await tester.pump(const Duration(seconds: 61));
      await settle(tester, 2);
      await tester.tap(find.text('Kodu yenidən göndər'));
      await tester.tap(find.text('Kodu yenidən göndər'));
      await settle(tester);
      expect(fake.count('/v1/auth/email/start'), 2);
      await drain(tester);
    });

    for (final offline in [false, true]) {
      testWidgets('TECH-101 AC24: no resend while the code is checked; then '
          '${offline ? 'no network' : 'a wrong code'} → active again',
          (tester) async {
        final hold = Completer<void>();
        final fake = await toCode(tester, verify: (o) async {
          await hold.future;
          if (offline) {
            throw DioException.connectionError(
                requestOptions: o, reason: 'offline');
          }
          return (400, err('OTP_INVALID'));
        });
        final resend = find.widgetWithText(TextButton, 'Kodu yenidən göndər');
        bool active() => tester.widget<TextButton>(resend).onPressed != null;
        await tester.pump(const Duration(seconds: 61));
        await settle(tester, 2);
        expect(active(), isTrue);
        await typeCode(tester, '111111');
        expect(active(), isFalse);
        await tester.tap(resend);
        await settle(tester);
        expect(fake.count('/v1/auth/email/start'), 1);
        hold.complete();
        await settle(tester, 6);
        expect(active(), isTrue);
        await tester.tap(resend);
        await settle(tester);
        expect(fake.count('/v1/auth/email/start'), 2);
        await drain(tester);
      });
    }

    testWidgets('«Change email» is centred when it wraps', (tester) async {
      await toCode(tester, verify: (_) async => (200, session()));
      final l = lookupAppLocalizations(const Locale('az'));
      expect(tester.widget<Text>(find.text(l.code_change_email)).textAlign,
          TextAlign.center);
      await drain(tester);
    });

    testWidgets('TECH-101 AC18: resend gets a body off contract → '
        'error_generic, no spinner', (tester) async {
      var starts = 0;
      final fake = await toCode(tester,
          verify: (_) async => (200, session()),
          start: (_) async =>
              ++starts == 1 ? (202, challenge) : (202, <String, Object>{}));
      await tester.pump(const Duration(seconds: 61));
      await settle(tester, 2);
      await tester.tap(find.text('Kodu yenidən göndər'));
      await settle(tester);
      expect(fake.count('/v1/auth/email/start'), 2);
      expect(
          find.text(lookupAppLocalizations(const Locale('az')).error_generic),
          findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
          tester
              .widget<TextButton>(find.widgetWithText(
                  TextButton, 'Kodu yenidən göndər'))
              .onPressed,
          isNotNull);
      await drain(tester);
    });

    testWidgets('OTP_EXPIRED → err_otp_expired, resend available at once',
        (tester) async {
      await toCode(tester, verify: (_) async => (400, err('OTP_EXPIRED')));
      await typeCode(tester, '123456');
      expect(find.text('Kodun vaxtı bitib. Yenidən göndərin'), findsOneWidget);
      expect(find.text('Kodu yenidən göndər'), findsOneWidget);
      await drain(tester);
    });
  });

  testWidgets('no auth screen has a password or phone field', (tester) async {
    await pumpAuth(tester, backend(),
        secure: {SessionStore.lastEmailKey: 'aynur@salon.az'});
    void check() {
      for (final e in tester.widgetList<EditableText>(find.byType(EditableText))) {
        expect(e.obscureText, isFalse);
        expect(e.keyboardType, isNot(TextInputType.phone));
      }
    }

    check();
    await openEmail(tester);
    check();
    await tester.tap(find.text(sendBtn));
    await settle(tester);
    expect(find.byType(EmailCodeScreen), findsOneWidget);
    check();
    await drain(tester);
  });

  test('email format check (release-1 §6.2 rule 1)', () {
    expect(isEmailFormatValid(' Aynur@Gmail.com '), isTrue);
    expect(isEmailFormatValid('aynur+tag@salon.az'), isTrue);
    for (final bad in ['aynur@', '@salon.az', 'aynur@salon', 'ay nur@salon.az', 'ə@salon.az']) {
      expect(isEmailFormatValid(bad), isFalse, reason: bad);
    }
  });
}
