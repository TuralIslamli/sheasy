// TECH-175 items 3 and 11: the limits of the emailed-code requests name the
// real wait, on sign-in, e-mail change and account deletion.
import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pinput/pinput.dart';
import 'package:sheasy/features/auth/presentation/email_entry_screen.dart';
import 'package:sheasy/features/settings/presentation/delete_account_screen.dart';
import 'package:sheasy/features/settings/presentation/email_change_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../core/api/fake_backend.dart';
import 'auth/auth_harness.dart';
import 'settings/account_test.dart' show AccountApi, pumpAccount;

final _l = lookupAppLocalizations(const Locale('az'));

const _start = '/v1/me/email/change';
const _verifyCurrent = '/v1/me/email/verify-current';
const _confirm = '/v1/me/email/confirm';
const _resendNew = '/v1/me/email/resend-new';
const _deletionCode = '/v1/me/deletion-code';
const _send = 'Kodu göndər';
const _resend = 'Kodu yenidən göndər';

final _resendIn = find.textContaining('sonra yenidən göndərmək olar');
final _retry = find.textContaining('yenidən cəhd edin');

Pinput _pin(WidgetTester t) => t.widget<Pinput>(find.byType(Pinput));
bool _filled(WidgetTester t, String text) =>
    t.widget<FilledButton>(find.widgetWithText(FilledButton, text)).onPressed !=
    null;

bool _resendActive(WidgetTester t) =>
    t.widget<TextButton>(find.widgetWithText(TextButton, _resend)).onPressed !=
    null;

Future<void> _tap(WidgetTester t, String text) async {
  await t.tap(find.text(text));
  await settle(t, 8);
}

Future<void> _type(WidgetTester t, String code) async {
  await t.enterText(find.byType(Pinput), code);
  await settle(t, 8);
}

Future<void> _wait(WidgetTester t, int seconds) async {
  await t.pump(Duration(seconds: seconds));
  await settle(t, 3);
}

/// From now on [path] is refused with [code]; [after] is `Retry-After`.
void _refuse(AccountApi api, String path, String code, int? after) {
  api.fake.headers.clear();
  if (after != null) api.fake.headers['retry-after'] = '$after';
  api.answer = (o) async => o.path == path ? (429, err(code)) : null;
}

/// E-mail change: the address step, or the code step of the current / new one.
Future<AccountApi> _change(WidgetTester t,
    {int step = 1, String lang = 'az'}) async {
  final api = AccountApi();
  await pumpAccount(t, api,
      home: const EmailChangeScreen(), locale: Locale(lang));
  if (step == 0) return api;
  await t.enterText(find.byType(TextField), 'yeni@salon.az');
  await t.pump();
  await _tap(t, lookupAppLocalizations(Locale(lang)).email_send_code);
  if (step == 2) await _type(t, '123456');
  return api;
}

Future<AccountApi> _delete(WidgetTester t) async {
  final api = AccountApi();
  await pumpAccount(t, api, home: const DeleteAccountScreen());
  await _tap(t, _send);
  return api;
}

Future<FakeBackend> _signIn(WidgetTester t, List<(int, Object)?> verify,
    List<(int, Object)?> start,
    {String lang = 'az'}) async {
  final fake = backend(
    start: (_) async => start.firstOrNull ?? (202, challenge),
    verify: (_) async => verify.firstOrNull ?? (200, session()),
  );
  await pumpAuth(t, fake,
      locale: Locale(lang),
      home: const EmailEntryScreen(initialEmail: 'aynur@salon.az'));
  await _tap(t, lookupAppLocalizations(Locale(lang)).email_send_code);
  return fake;
}

/// The code field is closed, the digits are gone, nothing to resend.
void _expectLocked(WidgetTester t, String text, String time) {
  expect(_pin(t).enabled, isFalse);
  expect(_pin(t).controller!.text, isEmpty);
  expect(find.text(text), findsOneWidget);
  expect(find.textContaining(time), findsOneWidget);
  expect(find.text(_resend), findsNothing);
  expect(_resendIn, findsNothing);
}

void main() {
  group('e-mail change, code steps', () {
    for (final (step, path) in [(1, _verifyCurrent), (2, _confirm)]) {
      testWidgets('175-AC10 step $step: the 3rd wrong code', (t) async {
        final api = await _change(t, step: step);
        var n = 0;
        api.fake.headers['retry-after'] = '600';
        api.answer = (o) async => o.path == path && ++n == 3
            ? (429, err('OTP_ATTEMPTS_EXCEEDED'))
            : null;
        for (final code in ['111111', '222222', '333333']) {
          await _type(t, code);
        }
        _expectLocked(t, _l.err_otp_attempts, '10:00');
        expect(find.byIcon(LucideIcons.lock), findsOneWidget);
        final sent = api.fake.requests.length;
        await t.pump(const Duration(seconds: 1));
        expect(find.text('9:59'), findsOneWidget);
        await _wait(t, 61);
        expect(find.text(_resend), findsNothing);
        expect(_resendIn, findsNothing);
        expect(api.fake.requests, hasLength(sent));
        await drain(t);
      });
    }

    testWidgets('175-AC11 the block ends on the current-address step', (t) async {
      final api = await _change(t);
      _refuse(api, _verifyCurrent, 'OTP_ATTEMPTS_EXCEEDED', 600);
      await _type(t, '111111');
      await _wait(t, 600);
      expect(find.text(_l.err_otp_expired), findsOneWidget);
      expect(_pin(t).enabled, isTrue);
      expect(_pin(t).controller!.text, isEmpty);
      expect(_resendActive(t), isTrue);
      api.answer = null;
      await _tap(t, _resend);
      expect(api.fake.count(_start), 2);
      expect((api.last('POST', _start).data as Map)['newEmail'], 'yeni@salon.az');
      await drain(t);
    });

    testWidgets('175-AC12 the block ends on the new-address step', (t) async {
      final api = await _change(t, step: 2);
      _refuse(api, _confirm, 'OTP_ATTEMPTS_EXCEEDED', 600);
      await _type(t, '111111');
      await _wait(t, 600);
      expect(find.byType(Pinput), findsNothing);
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text,
          'yeni@salon.az');
      expect(find.text(_l.err_otp_expired), findsOneWidget);
      expect(_filled(t, _send), isTrue);
      await drain(t);
    });

    for (final (after, time) in [(240, '4:00'), (null, '10:00')]) {
      testWidgets('175-AC13 Retry-After $after → $time', (t) async {
        final api = await _change(t);
        _refuse(api, _verifyCurrent, 'OTP_ATTEMPTS_EXCEEDED', after);
        await _type(t, '111111');
        _expectLocked(t, _l.err_otp_attempts, time);
        await drain(t);
      });
    }

    testWidgets('175-AC15 resend hits the daily limit: the digits stay',
        (t) async {
      final api = await _change(t);
      await _type(t, '123');
      await _wait(t, 61);
      _refuse(api, _start, 'OTP_SEND_LIMIT', 3630);
      await _tap(t, _resend);
      void expectWaiting() {
        expect(_pin(t).enabled, isTrue);
        expect(find.text(_l.err_otp_send_limit), findsOneWidget);
        expect(find.text(_l.retry_in('1 saat 0 dəq')), findsOneWidget);
        expect(find.text(_resend), findsNothing);
      }

      expectWaiting();
      expect(_pin(t).controller!.text, '123');
      await _type(t, '12');
      expectWaiting();
      await _wait(t, 3630);
      expect(find.text(_l.err_otp_send_limit), findsNothing);
      expect(find.text(_resend), findsOneWidget);
      await drain(t);
    });

    testWidgets('175-AC16 verify is rate limited', (t) async {
      final api = await _change(t);
      _refuse(api, _verifyCurrent, 'RATE_LIMITED', 120);
      await _type(t, '111111');
      _expectLocked(t, _l.err_rate_limited, '2:00');
      final sent = api.fake.requests.length;
      await _wait(t, 120);
      expect(_pin(t).enabled, isTrue);
      expect(find.text(_l.err_rate_limited), findsNothing);
      expect(api.fake.requests, hasLength(sent));
      await drain(t);
    });

    // D-354: the limits of the current address and of the phone's network
    // follow; those of the new address and the early resend do not. The check
    // of the current code answers OTP_SEND_LIMIT about the NEW address.
    for (final (step, path, code, text) in [
      (1, _verifyCurrent, 'OTP_ATTEMPTS_EXCEEDED', _l.err_otp_attempts),
      (1, _verifyCurrent, 'OTP_SEND_LIMIT', null),
      (1, _verifyCurrent, 'RATE_LIMITED', _l.err_rate_limited),
      (1, _verifyCurrent, 'OTP_RESEND_TOO_EARLY', null),
      (1, _start, 'OTP_SEND_LIMIT', _l.err_otp_send_limit),
      (1, _start, 'RATE_LIMITED', _l.err_rate_limited),
      (2, _confirm, 'OTP_ATTEMPTS_EXCEEDED', null),
      (2, _confirm, 'RATE_LIMITED', null),
      (2, _resendNew, 'OTP_SEND_LIMIT', null),
    ]) {
      testWidgets('175-AC17 Back from step $step, $path: $code', (t) async {
        final api = await _change(t, step: step);
        final resend = path == _start || path == _resendNew;
        if (resend) await _wait(t, 61);
        _refuse(api, path, code, 600);
        resend ? await _tap(t, _resend) : await _type(t, '111111');
        expect(find.byType(Pinput), findsOneWidget);
        expect(find.textContaining('10:00'), findsOneWidget);
        await _wait(t, 60);
        await t.binding.handlePopRoute();
        await settle(t, 6);
        expect(find.byType(Pinput), findsNothing);
        if (text != null) {
          expect(find.text(text), findsOneWidget);
          expect(
              find.byIcon(code == 'OTP_ATTEMPTS_EXCEEDED'
                  ? LucideIcons.lock
                  : LucideIcons.clock),
              findsOneWidget);
          expect(find.textContaining(RegExp('(9:00|8:59)')), findsOneWidget);
          expect(_filled(t, _send), isFalse);
          await _wait(t, 540);
          expect(find.text(text), findsNothing);
        }
        expect(_retry, findsNothing);
        expect(find.byIcon(LucideIcons.lock), findsNothing);
        expect(_filled(t, _send), isTrue);
        await drain(t);
      });
    }

    testWidgets('175-AC18 resend too early: only the countdown', (t) async {
      final api = await _change(t);
      await _wait(t, 61);
      _refuse(api, _start, 'OTP_RESEND_TOO_EARLY', 40);
      await _tap(t, _resend);
      expect(find.text(_l.err_rate_limited), findsNothing);
      expect(_retry, findsNothing);
      expect(_resendIn, findsOneWidget);
      await drain(t);
    });

    testWidgets('175-AC19 back from the background: the clock went on, the '
        'timers did not', (t) async {
      final from = t.binding.clock.now();
      var asleep = Duration.zero;
      Future<void> background(Duration time) async {
        const down = [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
        ];
        down.forEach(t.binding.handleAppLifecycleStateChanged);
        asleep += time;
        [...down.reversed.skip(1), AppLifecycleState.resumed]
            .forEach(t.binding.handleAppLifecycleStateChanged);
        await t.pump(const Duration(seconds: 1));
        await settle(t, 3);
      }

      await withClock(
          Clock(() => from
              .add(t.binding.clock.now().difference(from) + asleep)), () async {
        final api = await _change(t);
        _refuse(api, _verifyCurrent, 'OTP_ATTEMPTS_EXCEEDED', 600);
        await _type(t, '111111');
        await background(const Duration(minutes: 5));
        expect(find.textContaining(RegExp('^4:5[89]')), findsOneWidget);
        await background(const Duration(hours: 1));
        expect(find.text(_l.err_otp_expired), findsOneWidget);
        expect(_pin(t).enabled, isTrue);
        expect(_resendActive(t), isTrue);
        await drain(t);
      });
    });

    testWidgets('175-AC20 refusals leave no address or code in the log',
        (t) async {
      final logs = <String>[];
      final old = debugPrint;
      debugPrint = (m, {wrapWidth}) => logs.add(m ?? '');
      addTearDown(() => debugPrint = old);
      final api = await _change(t);
      for (final code in ['RATE_LIMITED', 'OTP_ATTEMPTS_EXCEEDED']) {
        _refuse(api, _verifyCurrent, code, 60);
        await _type(t, '111111');
        await _wait(t, 60);
      }
      final log = logs.join('\n');
      for (final secret in ['yeni@salon.az', '111111', 'c1']) {
        expect(log, isNot(contains(secret)));
      }
      debugPrint = old;
      await drain(t);
    });
  });

  group('e-mail change, address step', () {
    for (final (lang, time) in [
      ('az', '23 saat 59 dəq'),
      ('ru', '23 ч 59 мин'),
      ('en', '23 h 59 min'),
    ]) {
      testWidgets('175-AC14 $lang: the daily limit', (t) async {
        final l = lookupAppLocalizations(Locale(lang));
        final api = await _change(t, step: 0, lang: lang);
        _refuse(api, _start, 'OTP_SEND_LIMIT', 86399);
        await t.enterText(find.byType(TextField), 'yeni@salon.az');
        await t.pump();
        await _tap(t, l.email_send_code);
        for (final typed in ['yeni@salon.az', 'basqa@salon.az']) {
          await t.enterText(find.byType(TextField), typed);
          await settle(t, 2);
          expect(find.text(l.err_otp_send_limit), findsOneWidget);
          expect(find.text(l.retry_in(time)), findsOneWidget);
          expect(_filled(t, l.email_send_code), isFalse);
        }
        await drain(t);
      });
    }
  });

  group('account deletion', () {
    testWidgets('175-AC61 resend hits the daily limit: the red button stays',
        (t) async {
      final api = await _delete(t);
      await _type(t, '123456');
      await _wait(t, 61);
      _refuse(api, _deletionCode, 'OTP_SEND_LIMIT', 86399);
      await _tap(t, _resend);
      expect(find.text(_l.err_otp_send_limit), findsOneWidget);
      expect(find.text(_l.retry_in('23 saat 59 dəq')), findsOneWidget);
      expect(_pin(t).controller!.text, '123456');
      expect(find.text(_resend), findsNothing);
      expect(_filled(t, 'Hesabı həmişəlik sil'), isTrue);
      await _type(t, '123457');
      expect(find.text(_l.err_otp_send_limit), findsOneWidget);
      expect(_filled(t, 'Hesabı həmişəlik sil'), isTrue);
      await drain(t);
    });

    testWidgets('175-AC61 the limit ends: resend, no request', (t) async {
      final api = await _delete(t);
      await _wait(t, 61);
      _refuse(api, _deletionCode, 'OTP_SEND_LIMIT', 120);
      await _tap(t, _resend);
      final sent = api.fake.requests.length;
      await _wait(t, 120);
      expect(find.text(_l.err_otp_send_limit), findsNothing);
      expect(_resendActive(t), isTrue);
      expect(api.fake.requests, hasLength(sent));
      await drain(t);
    });

    for (final (code, after, time) in [
      ('OTP_SEND_LIMIT', 86399, '23 saat 59 dəq'),
      ('OTP_ATTEMPTS_EXCEEDED', 240, '4:00'),
    ]) {
      testWidgets('175-AC62 first step: $code', (t) async {
        final api = AccountApi();
        await pumpAccount(t, api, home: const DeleteAccountScreen());
        _refuse(api, _deletionCode, code, after);
        await _tap(t, _send);
        final text = code == 'OTP_SEND_LIMIT'
            ? _l.err_otp_send_limit
            : _l.err_otp_attempts;
        expect(find.text(text), findsOneWidget);
        expect(find.textContaining(time), findsOneWidget);
        expect(_filled(t, _send), isFalse);
        expect(find.byType(Pinput), findsNothing);
        await _wait(t, after);
        expect(find.text(text), findsNothing);
        expect(find.text(_l.err_otp_expired), findsNothing);
        expect(_filled(t, _send), isTrue);
        await drain(t);
      });
    }

    testWidgets('175-AC63 deletion is rate limited', (t) async {
      final api = await _delete(t);
      api.fake.headers['retry-after'] = '120';
      // GET /v1/me shares the path.
      api.answer = (o) async =>
          o.method == 'DELETE' ? (429, err('RATE_LIMITED')) : null;
      await _type(t, '123456');
      await _tap(t, 'Hesabı həmişəlik sil');
      _expectLocked(t, _l.err_rate_limited, '2:00');
      final sent = api.fake.requests.length;
      await _wait(t, 120);
      expect(_pin(t).enabled, isTrue);
      expect(api.fake.requests, hasLength(sent));
      await drain(t);
    });
  });

  group('sign-in, code step', () {
    for (final (code, after, text, time) in [
      ('OTP_SEND_LIMIT', 86399, _l.err_otp_send_limit, '23 saat 59 dəq'),
      ('RATE_LIMITED', 120, _l.err_rate_limited, '2:00'),
    ]) {
      testWidgets('175-AC60/AC61 resend: $code', (t) async {
        final start = <(int, Object)?>[null];
        final fake = await _signIn(t, [], start);
        await _type(t, '123');
        await _wait(t, 61);
        fake.headers['retry-after'] = '$after';
        start[0] = (429, err(code));
        await _tap(t, _resend);
        expect(find.text(text), findsOneWidget);
        expect(find.text(_l.retry_in(time)), findsOneWidget);
        expect(_pin(t).enabled, isTrue);
        expect(_pin(t).controller!.text, '123');
        expect(find.text(_resend), findsNothing);
        await _type(t, '12');
        expect(find.text(text), findsOneWidget);
        final sent = fake.requests.length;
        await _wait(t, after);
        expect(find.text(text), findsNothing);
        expect(_resendActive(t), isTrue);
        expect(fake.requests, hasLength(sent));
        await drain(t);
      });
    }

    for (final (lang, time) in [('ru', '23 ч 59 мин'), ('en', '23 h 59 min')]) {
      testWidgets('175-AC60 $lang: the daily limit', (t) async {
        final l = lookupAppLocalizations(Locale(lang));
        final start = <(int, Object)?>[null];
        final fake = await _signIn(t, [], start, lang: lang);
        await _wait(t, 61);
        fake.headers['retry-after'] = '86399';
        start[0] = (429, err('OTP_SEND_LIMIT'));
        await _tap(t, l.code_resend);
        expect(find.text(l.err_otp_send_limit), findsOneWidget);
        expect(find.text(l.retry_in(time)), findsOneWidget);
        expect(find.text(l.code_resend), findsNothing);
        await drain(t);
      });
    }

    testWidgets('175-AC63 verify is rate limited', (t) async {
      final verify = <(int, Object)?>[(429, err('RATE_LIMITED'))];
      final fake = await _signIn(t, verify, []);
      fake.headers['retry-after'] = '120';
      await _type(t, '123456');
      _expectLocked(t, _l.err_rate_limited, '2:00');
      final sent = fake.requests.length;
      await _wait(t, 120);
      expect(_pin(t).enabled, isTrue);
      expect(find.text(_l.err_rate_limited), findsNothing);
      expect(fake.requests, hasLength(sent));
      // The same code may be sent again by hand.
      verify[0] = null;
      await t.enterText(find.byType(Pinput), '123456');
      await t.pump();
      expect(fake.count('/v1/auth/email/verify'), 2);
      await drain(t);
    });

    testWidgets('175-AC64 resend during the block', (t) async {
      final start = <(int, Object)?>[null];
      final fake = await _signIn(t, [], start);
      await _wait(t, 61);
      fake.headers['retry-after'] = '240';
      start[0] = (429, err('OTP_ATTEMPTS_EXCEEDED'));
      await _tap(t, _resend);
      _expectLocked(t, _l.err_otp_attempts, '4:00');
      await _wait(t, 240);
      expect(find.text(_l.err_otp_expired), findsOneWidget);
      expect(_resendActive(t), isTrue);
      await drain(t);
    });

  });

  for (final screen in ['sign-in', 'deletion']) {
    testWidgets('175-AC66 $screen, too early: only the countdown, nothing in '
        'the log', (t) async {
      final logs = <String>[];
      final old = debugPrint;
      debugPrint = (m, {wrapWidth}) => logs.add(m ?? '');
      addTearDown(() => debugPrint = old);
      final start = <(int, Object)?>[null];
      final early = (429, err('OTP_RESEND_TOO_EARLY'));
      if (screen == 'sign-in') {
        await _signIn(t, [], start);
      } else {
        final api = await _delete(t);
        api.answer = (o) async => o.path == _deletionCode ? early : null;
      }
      await _type(t, '123');
      await _wait(t, 61);
      start[0] = early;
      await _tap(t, _resend);
      expect(_retry, findsNothing);
      expect(find.text(_l.err_rate_limited), findsNothing);
      expect(_resendIn, findsOneWidget);
      expect(_pin(t).controller!.text, '123');
      debugPrint = old;
      final log = logs.join('\n');
      for (final secret in ['aynur@salon.az', '123', 'd1']) {
        expect(log, isNot(contains(secret)));
      }
      await drain(t);
    });
  }

  group('175-AC65 no Retry-After: the same on the three screens', () {
    for (final screen in ['sign-in', 'e-mail change', 'deletion']) {
      for (final (code, text, time) in [
        ('OTP_SEND_LIMIT', _l.err_otp_send_limit, '1 saat 0 dəq'),
        ('RATE_LIMITED', _l.err_rate_limited, '1:00'),
      ]) {
        testWidgets('$screen: $code', (t) async {
          final start = <(int, Object)?>[null];
          AccountApi? api;
          if (screen == 'sign-in') {
            await _signIn(t, [], start);
          } else if (screen == 'deletion') {
            api = await _delete(t);
          } else {
            api = await _change(t);
          }
          await _wait(t, 61);
          start[0] = (429, err(code));
          if (api != null) {
            _refuse(api, screen == 'deletion' ? _deletionCode : _start, code,
                null);
          }
          await _tap(t, _resend);
          expect(find.byIcon(LucideIcons.clock), findsOneWidget);
          expect(find.text(text), findsOneWidget);
          expect(find.text(_l.retry_in(time)), findsOneWidget);
          await drain(t);
        });
      }
    }
  });
}
