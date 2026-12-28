// TECH-181: a limit shown with its countdown names one wait: the reason, then
// «try again in …», on all seven steps.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/features/auth/presentation/email_entry_screen.dart';
import 'package:sheasy/features/settings/presentation/delete_account_screen.dart';
import 'package:sheasy/features/settings/presentation/email_change_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../core/api/fake_backend.dart';
import '../core/widgets/visual_check.dart';
import 'auth/auth_harness.dart';
import 'settings/account_test.dart' show AccountApi, enterCode, pumpAccount;

enum _Step {
  signInAddress,
  signInCode,
  changeAddress,
  changeCurrent,
  changeNew,
  deletionStart,
  deletionCode,
}

const _limits = [
  ('OTP_ATTEMPTS_EXCEEDED', 240),
  ('OTP_SEND_LIMIT', 86399),
  ('RATE_LIMITED', 120),
];

/// Literal texts of the spec: the reason, then the second line.
const _texts = {
  'az': {
    'OTP_ATTEMPTS_EXCEEDED': ('Çox sayda cəhd', '4:00 sonra yenidən cəhd edin'),
    'OTP_SEND_LIMIT': (
      'Çox sayda kod istənilib',
      '23 saat 59 dəq sonra yenidən cəhd edin'
    ),
    'RATE_LIMITED': ('Çox sayda sorğu', '2:00 sonra yenidən cəhd edin'),
  },
  'ru': {
    'OTP_ATTEMPTS_EXCEEDED': ('Слишком много попыток', 'Повторите через 4:00'),
    'OTP_SEND_LIMIT': (
      'Запрошено слишком много кодов',
      'Повторите через 23 ч 59 мин'
    ),
    'RATE_LIMITED': ('Слишком много запросов', 'Повторите через 2:00'),
  },
  'en': {
    'OTP_ATTEMPTS_EXCEEDED': ('Too many attempts', 'Try again in 4:00'),
    'OTP_SEND_LIMIT': ('Too many codes requested', 'Try again in 23 h 59 min'),
    'RATE_LIMITED': ('Too many requests', 'Try again in 2:00'),
  },
};

const _oldWaits = [
  '10 dəqiqə', 'Bir az sonra', 'Sonra yenidən', //
  'через 10 минут', 'позже', 'in 10 minutes', 'later',
];

/// A `ListView` builds only what is near: scrolls until [f] is there.
Future<void> _show(WidgetTester t, Finder f) async {
  if (f.evaluate().isEmpty) {
    await t.scrollUntilVisible(f, 100,
        scrollable: find
            .descendant(
                of: find.byType(ListView), matching: find.byType(Scrollable))
            .first);
  }
  await t.ensureVisible(f);
  await t.pump();
}

/// Opens [step]; its request for a code is refused with [code].
Future<void> _refused(
    WidgetTester t, _Step step, String lang, String code, int after,
    {bool small = false}) async {
  final l = lookupAppLocalizations(Locale(lang));
  (int, Object)? next;
  final FakeBackend fake;
  final signIn = step == _Step.signInAddress || step == _Step.signInCode;
  final deletion = step == _Step.deletionStart || step == _Step.deletionCode;
  if (small) useTextScale(t, 2);
  if (signIn) {
    fake = backend(start: (_) async => next ?? (202, challenge));
    await pumpAuth(t, fake,
        home: const EmailEntryScreen(initialEmail: 'aynur@salon.az'),
        locale: Locale(lang));
  } else {
    final api = AccountApi();
    fake = api.fake;
    api.answer = (o) async => o.method == 'GET' ? null : next;
    await pumpAccount(t, api,
        home: deletion ? const DeleteAccountScreen() : const EmailChangeScreen(),
        locale: Locale(lang));
    if (!deletion) await t.enterText(find.byType(TextField), 'yeni@salon.az');
  }
  if (small) {
    t.view.physicalSize = const Size(320, 568);
    await loadInter(t);
  }
  await settle(t, 2);

  Future<void> tap(String text) async {
    await _show(t, find.text(text));
    await t.tap(find.text(text));
    await settle(t, 6);
  }

  void refuse() {
    fake.headers['retry-after'] = '$after';
    next = (429, err(code));
  }

  final send = deletion ? l.delete_send_code : l.email_send_code;
  if (step == _Step.signInAddress ||
      step == _Step.changeAddress ||
      step == _Step.deletionStart) {
    refuse();
    return tap(send);
  }
  await tap(send);
  if (step == _Step.changeNew) await enterCode(t, '123456');
  await t.pump(const Duration(seconds: 61));
  await settle(t, 2);
  refuse();
  await tap(l.code_resend);
}

void main() {
  for (final step in _Step.values) {
    for (final lang in ['az', 'ru', 'en']) {
      for (final (code, after) in _limits) {
        final (reason, wait) = _texts[lang]![code]!;

        testWidgets('181-AC1, AC2, AC5: ${step.name}, $lang, $code', (t) async {
          final semantics = t.ensureSemantics();
          await _refused(t, step, lang, code, after);
          expect(find.text(reason), findsOneWidget);
          expect(find.text(wait), findsOneWidget);
          for (final old in _oldWaits) {
            expect(find.textContaining(old), findsNothing, reason: old);
          }
          expect(t.getSemantics(find.text(reason)),
              containsSemantics(label: reason, isLiveRegion: true));
          expect(t.getSemantics(find.text(wait)),
              isNot(containsSemantics(isLiveRegion: true)));
          await t.pump(const Duration(seconds: 1));
          if (code == 'OTP_ATTEMPTS_EXCEEDED') {
            expect(find.text(wait.replaceFirst('4:00', '3:59')), findsOneWidget);
          }
          // The live node did not change with the tick: nothing to say again.
          expect(t.getSemantics(find.text(reason)),
              containsSemantics(label: reason, isLiveRegion: true));
          semantics.dispose();
          await drain(t);
        });

        testWidgets('181-AC4: ${step.name}, $lang, $code: 320 pt, text ×2',
            (t) async {
          await _refused(t, step, lang, code, after, small: true);
          for (final text in [reason, wait]) {
            final line = find.text(text);
            await _show(t, line);
            final view = t.getRect(
                find.ancestor(of: line, matching: find.byType(Scrollable)).first);
            final r = t.getRect(line);
            expect(view.contains(r.topLeft), isTrue, reason: '$text $r $view');
            expect(view.inflate(.01).contains(r.bottomRight), isTrue,
                reason: '$text $r $view');
            expectNotCut(t, line);
          }
          expect(t.takeException(), isNull);
          await drain(t);
        });
      }
    }
  }

  test('181-AC3: without a countdown the full text stays', () {
    for (final (lang, texts) in [
      ('az', [
        'Çox sayda cəhd. 10 dəqiqə sonra yenidən cəhd edin',
        'Çox sayda kod istənilib. Bir az sonra yenidən cəhd edin',
        'Çox sayda sorğu. Sonra yenidən cəhd edin',
      ]),
      ('ru', [
        'Слишком много попыток. Повторите через 10 минут',
        'Запрошено слишком много кодов. Попробуйте позже',
        'Слишком много запросов. Попробуйте позже',
      ]),
      ('en', [
        'Too many attempts. Try again in 10 minutes',
        'Too many codes requested. Try again later',
        'Too many requests. Try again later',
      ]),
    ]) {
      final l = lookupAppLocalizations(Locale(lang));
      expect([
        for (final (code, _) in _limits)
          apiErrorText(l, ApiError(code).messageKey)
      ], texts);
    }
  });
}
