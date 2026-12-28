// TECH-175, QA: what the other tests of items 3, 6 and 11 leave out: the other
// languages, the other screens, a real background, the conflicts sheet offline.
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pinput/pinput.dart';
import 'package:sheasy/core/widgets/confirm_dialog.dart';
import 'package:sheasy/features/auth/presentation/email_entry_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/schedule/presentation/schedule_conflicts_sheet.dart';
import 'package:sheasy/features/settings/presentation/delete_account_screen.dart';
import 'package:sheasy/features/settings/presentation/email_change_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../core/api/fake_backend.dart';
import 'auth/auth_harness.dart';
import 'calendar/appointments_harness.dart' show appt;
import 'schedule/conflicts_test.dart' show saveDayOff31;
import 'schedule/schedule_harness.dart' hide tapText;
import 'settings/account_test.dart' show AccountApi, pumpAccount;

final _az = lookupAppLocalizations(const Locale('az'));

enum _Screen { signIn, change, deletion }

/// The code step of a screen; [answer] replaces the server's next answers.
class _Step {
  _Step(this.fake, this._set);

  final FakeBackend fake;
  final void Function((int, Object)?) _set;

  void refuse(String? code, [int? after]) {
    fake.headers.clear();
    if (after != null) fake.headers['retry-after'] = '$after';
    _set(code == null ? null : (429, err(code)));
  }
}

Future<_Step> _code(WidgetTester t, _Screen screen, [String lang = 'az']) async {
  final l = lookupAppLocalizations(Locale(lang));
  (int, Object)? next;
  if (screen == _Screen.signIn) {
    final fake = backend(
        start: (_) async => next ?? (202, challenge),
        verify: (_) async => next ?? (200, session()));
    await pumpAuth(t, fake,
        home: const EmailEntryScreen(initialEmail: 'aynur@salon.az'),
        locale: Locale(lang));
    await t.tap(find.text(l.email_send_code));
    await settle(t, 8);
    return _Step(fake, (r) => next = r);
  }
  final api = AccountApi();
  final change = screen == _Screen.change;
  await pumpAccount(t, api,
      home: change ? const EmailChangeScreen() : const DeleteAccountScreen(),
      locale: Locale(lang));
  if (change) {
    await t.enterText(find.byType(TextField), 'yeni@salon.az');
    await t.pump();
  }
  await t.tap(find.text(change ? l.email_send_code : l.delete_send_code));
  await settle(t, 8);
  api.answer = (o) async => o.method == 'GET' ? null : next;
  return _Step(api.fake, (r) => next = r);
}

TextEditingController _digits(WidgetTester t) =>
    t.widget<Pinput>(find.byType(Pinput)).controller!;

Future<void> _enter(WidgetTester t, String code) async {
  await t.enterText(find.byType(Pinput), code);
  await settle(t, 8);
}

Future<void> _resend(WidgetTester t, [AppLocalizations? l]) async {
  await t.pump(const Duration(seconds: 61));
  await settle(t, 3);
  await t.tap(find.text((l ?? _az).code_resend));
  await settle(t, 8);
}

void main() {
  for (final screen in _Screen.values) {
    for (final (lang, time) in [
      if (screen != _Screen.signIn) ...[
        ('ru', '23 ч 59 мин'),
        ('en', '23 h 59 min'),
      ],
    ]) {
      testWidgets('175-AC15, AC61: ${screen.name}, $lang: the wait of the daily '
          'limit; an edit does not remove it', (t) async {
        final l = lookupAppLocalizations(Locale(lang));
        final step = await _code(t, screen, lang);
        await _enter(t, '123');
        step.refuse('OTP_SEND_LIMIT', 86399);
        await _resend(t, l);
        for (final digits in ['123', '12']) {
          if (digits == '12') await _enter(t, digits);
          expect(_digits(t).text, digits);
          expect(find.text(l.limit_codes), findsOneWidget);
          expect(find.text(l.retry_in(time)), findsOneWidget);
          expect(find.text(l.code_resend), findsNothing);
        }
        await drain(t);
      });
    }

    // Timers do not run in the background: only the clock moves.
    if (screen != _Screen.change) {
    testWidgets('175-AC19: ${screen.name}: five minutes in the background',
        (t) async {
      final from = t.binding.clock.now();
      var asleep = Duration.zero;
      await withClock(
          Clock(() => testStart.add(t.binding.clock.now().difference(from) + asleep)),
          () async {
        final step = await _code(t, screen);
        step.refuse('OTP_ATTEMPTS_EXCEEDED', 600);
        await _enter(t, '111111');
        if (screen == _Screen.deletion) {
          await t.tap(find.text(_az.delete_confirm_btn));
          await settle(t, 6);
        }
        Future<void> sleep(Duration d) async {
          for (final s in [
            AppLifecycleState.inactive,
            AppLifecycleState.hidden,
            AppLifecycleState.paused,
          ]) {
            t.binding.handleAppLifecycleStateChanged(s);
          }
          asleep += d;
          for (final s in [
            AppLifecycleState.hidden,
            AppLifecycleState.inactive,
            AppLifecycleState.resumed,
          ]) {
            t.binding.handleAppLifecycleStateChanged(s);
          }
          await t.pump(const Duration(seconds: 1));
          await settle(t, 2);
        }

        expect(find.textContaining(RegExp(r'^(10:00|9:5\d) sonra yenidən cəhd edin$')), findsOneWidget);
        await sleep(const Duration(minutes: 5));
        expect(find.textContaining(RegExp(r'^4:5\d sonra yenidən cəhd edin$')), findsOneWidget);
        expect(t.widget<Pinput>(find.byType(Pinput)).enabled, isFalse);
        await sleep(const Duration(minutes: 5));
        expect(find.text(_az.err_otp_expired), findsOneWidget);
        expect(t.widget<Pinput>(find.byType(Pinput)).enabled, isTrue);
        expect(find.text(_az.code_resend), findsOneWidget);
        await drain(t);
      });
    });
    }

    testWidgets('175-AC20, AC66: ${screen.name}: too early: only its countdown; '
        'no refusal leaves the address, the code or the challenge in the log',
        (t) async {
      final logs = <String>[];
      final old = debugPrint;
      debugPrint = (m, {wrapWidth}) => logs.add(m ?? '');
      addTearDown(() => debugPrint = old);
      final step = await _code(t, screen);
      await _enter(t, '123');
      step.refuse('OTP_RESEND_TOO_EARLY', 40);
      await _resend(t);
      expect(find.textContaining('sonra yenidən göndərmək olar'), findsOneWidget);
      expect(find.text(_az.limit_requests), findsNothing);
      expect(find.textContaining('yenidən cəhd edin'), findsNothing);
      for (final code in ['OTP_SEND_LIMIT', 'RATE_LIMITED', 'OTP_ATTEMPTS_EXCEEDED']) {
        step.refuse(code, 30);
        await _resend(t);
        await t.pump(const Duration(seconds: 30));
        await settle(t, 3);
      }
      final log = logs.join('\n');
      for (final secret in ['yeni@salon.az', 'aynur@salon.az', '123', 'c1']) {
        expect(log, isNot(contains(secret)));
      }
      debugPrint = old;
      await drain(t);
    });
  }

  // D-352 and the PO's decision C on item 6: the list of conflicts fails to load
  // while the late error comes. The master is not left with a wrong belief.
  for (final early in [true, false]) {
    testWidgets('175-AC36: the conflicts cannot be read, the late error comes '
        '${early ? 'before' : 'after'} that: the row is still there after '
        '«retry»', (t) async {
      final api = ScheduleApi(
          conflicts: conflictsBody([conflict('a1')]),
          appointments: [
            appt(
                id: 'a1',
                startsAt: '2026-12-15T08:00:00Z',
                endsAt: '2026-12-15T08:45:00Z'),
          ]);
      await pumpSchedule(t, api);
      await saveDayOff31(t);
      await t.tap(find.textContaining('Səbinə Quliyeva'));
      await settle(t, 10);
      final hold = api.fake.write = Completer();
      await t.tap(find.text(_az.appt_cancel));
      await settle(t, 6);
      await t.tap(find.descendant(
          of: find.byType(ConfirmDialog), matching: find.text(_az.appt_cancel)));
      await settle(t, 6);
      api.conflictsStatus = 500;
      Navigator.of(t.element(find.byType(AppointmentDetailSheet))).pop();
      if (early) hold.complete((500, err('INTERNAL')));
      await settle(t, 6);
      if (!early) hold.complete((500, err('INTERNAL')));
      await settle(t, 6);
      final sheet = find.byType(ScheduleConflictsSheet);
      expect(find.descendant(of: sheet, matching: find.text(_az.retry)),
          findsOneWidget);
      expect(find.textContaining('Səbinə Quliyeva'), findsNothing);
      api.conflictsStatus = 200;
      await t.tap(find.text(_az.retry));
      await settle(t, 6);
      expect(find.descendant(of: sheet, matching: find.textContaining('Səbinə Quliyeva')),
          findsOneWidget);
      expect(api.appointments.single['status'], 'scheduled');
      await drain(t);
    });
  }
}

final testStart = DateTime.utc(2026, 12, 28, 8);
