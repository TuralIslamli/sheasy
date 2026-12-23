import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/auth/domain/email_format.dart';
import 'package:sheasy/features/auth/presentation/email_entry_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/api/fake_backend.dart';
import '../../core/widgets/visual_check.dart';
import '../phone_input.dart';
import 'auth_harness.dart';

const sendBtn = 'Kodu göndər';
const needInput = 'E\u2011poçt ünvanınızı yazın. Nümunə: tural@sheasy.az';
const example = 'Nümunə: tural@sheasy.az';
const needAt = 'Ünvanda @ işarəsi olmalıdır';
const needName = '@ işarəsindən əvvəl adı yazın';
const needDomain = '@ işarəsindən sonra domeni yazın, məsələn: gmail.com';
const oneAt = 'Ünvanda yalnız bir @ ola bilər';
const invalid = 'E\u2011poçt ünvanı düzgün deyil';
const isExample = 'Bu ünvan nümunədir. Öz e\u2011poçtunuzu yazın';
String badChar(String c) =>
    '«$c» simvolu ünvanda ola bilməz. Yalnız latın hərfləri, rəqəmlər və . _ - +';

/// Spec «Edge cases», row by row.
final edgeCases = <(String, EmailIssueKind?, String)>[
  ('', EmailIssueKind.empty, needInput),
  ('aynur', EmailIssueKind.noAt, needAt),
  ('aynur@', EmailIssueKind.noDomain, needDomain),
  ('aynur@gmail', EmailIssueKind.noDomain, needDomain),
  ('aynur@gmail.c', EmailIssueKind.noDomain, needDomain),
  ('aynur@gmail.com', null, example),
  ('Aynur@Gmail.COM ', null, example),
  ('aynur məmmədova@gmail.com', EmailIssueKind.badChar, badChar('boşluq')),
  ('aynur@gmaıl.com', EmailIssueKind.badChar, badChar('ı')),
  ('aynur@@gmail.com', EmailIssueKind.manyAt, oneAt),
  ('@gmail.com', EmailIssueKind.noName, needName),
  ('aynur@gmail..com', EmailIssueKind.invalid, invalid),
  // TECH-119: only the whole address of the example.
  ('tural@sheasy.az', EmailIssueKind.example, isExample),
  ('Tural@Sheasy.AZ', EmailIssueKind.example, isExample),
  (' tural@sheasy.az ', EmailIssueKind.example, isExample),
  ('tural@sheasy.az.com', null, example),
  ('xtural@sheasy.az', null, example),
  ('tural+1@sheasy.az', null, example),
];

Future<void> pumpEmail(WidgetTester tester, FakeBackend fake,
        {String initial = '',
        bool dark = true,
        Locale locale = const Locale('az'),
        Size size = const Size(390, 844)}) =>
    pumpAuth(tester, fake,
        home: EmailEntryScreen(initialEmail: initial),
        dark: dark,
        locale: locale,
        size: size);

Future<void> type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
}

bool enabled(WidgetTester t) =>
    t.widget<FilledButton>(find.byType(FilledButton)).onPressed != null;

TextField field(WidgetTester t) => t.widget<TextField>(find.byType(TextField));

/// Colour of the hint text and icon, the icon and the resting/focused border.
void expectLook(WidgetTester tester, String hint, {required bool error}) {
  final t = tester.element(find.byType(TextField)).tokens;
  final color = error ? t.statusError : t.textSecondary;
  expect(tester.widget<Text>(find.text(hint)).style!.color, color);
  final icon = tester.widget<Icon>(
      find.byIcon(error ? LucideIcons.circleAlert : LucideIcons.info));
  expect(icon.color, color);
  final d = field(tester).decoration!;
  expect((d.enabledBorder! as OutlineInputBorder).borderSide.color,
      error ? t.statusError : t.borderStrong);
  expect((d.focusedBorder! as OutlineInputBorder).borderSide.color,
      error ? t.statusError : t.borderFocus);
}

void main() {
  test('emailIssue: every row of the edge cases table', () {
    for (final (input, kind, _) in edgeCases) {
      expect(emailIssue(input)?.kind, kind, reason: input);
    }
    expect(emailIssue('aynur@gmaıl.com')!.char, 'ı');
    expect(emailIssue('a😀@gmail.com')!.char, '😀');
    expect(emailIssue('${'a' * 64}@gmail.com'), isNull);
    expect(emailIssue('${'a' * 65}@gmail.com')!.kind, EmailIssueKind.tooLong);
    expect(emailIssue('a@${'b' * 250}.com')!.kind, EmailIssueKind.tooLong);
  });

  for (final (input, _, hint) in edgeCases) {
    testWidgets('edge case «$input»', (tester) async {
      await pumpEmail(tester, backend());
      await type(tester, input);
      expect(find.text(hint), findsOneWidget);
      expect(enabled(tester), hint == example);
      await drain(tester);
    });
  }

  testWidgets('a long hint wraps, never truncates (320 pt, text scale 1.3)',
      (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpEmail(tester, backend(), size: const Size(320, 568));
    await type(tester, 'ay nur@gmail.com');
    final hint =
        tester.renderObject<RenderParagraph>(find.text(badChar('boşluq')));
    expect(hint.didExceedMaxLines, isFalse);
    expect(tester.takeException(), isNull);
    await drain(tester);
  });

  for (final dark in [false, true]) {
    testWidgets('look: neutral → error on blur → valid (dark: $dark)',
        (tester) async {
      await pumpEmail(tester, backend(), dark: dark);
      expect(field(tester).decoration!.hintText, 'tural@sheasy.az');
      expectLook(tester, needInput, error: false);
      expect(enabled(tester), isFalse);

      await type(tester, 'aynur');
      expectLook(tester, needAt, error: false);

      FocusManager.instance.primaryFocus!.unfocus();
      await settle(tester, 2);
      expectLook(tester, needAt, error: true);

      await type(tester, 'aynur@gmail.com');
      expectLook(tester, example, error: false);
      expect(enabled(tester), isTrue);
      await drain(tester);
    });
  }

  for (final (how, input, reason) in [
    ('tap on the disabled button', 'aynur', needAt),
    ('keyboard «Send»', 'aynur', needAt),
    ('tap on the disabled button', exampleEmail, isExample),
    ('keyboard «Send»', exampleEmail, isExample),
  ]) {
    testWidgets('$how, «$input»: focus, error look, haptic, no request', (tester) async {
      final haptics = <Object?>[];
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add(call.arguments);
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
      final fake = backend();
      await pumpEmail(tester, fake);
      await type(tester, input);
      expectLook(tester, reason, error: false);
      expect(enabled(tester), isFalse);
      if (how.startsWith('tap')) {
        // Leave the field first, so that the focus is taken back by the tap.
        FocusManager.instance.primaryFocus!.unfocus();
        await settle(tester, 2);
        await tester.tap(find.text(sendBtn));
      } else {
        await tester.testTextInput.receiveAction(TextInputAction.send);
      }
      await settle(tester, 2);

      expect(field(tester).focusNode!.hasFocus, isTrue);
      expectLook(tester, reason, error: true);
      expect(haptics, ['HapticFeedbackType.selectionClick']);
      expect(fake.requests.where((r) => r.path == '/v1/auth/email/start'),
          isEmpty);
      await drain(tester);
    });
  }

  for (final pasted in [true, false]) {
    testWidgets('TECH-119 AC3: the example ${pasted ? 'pasted' : 'pre-filled'}',
        (tester) async {
      final fake = backend();
      await pumpEmail(tester, fake, initial: pasted ? '' : exampleEmail);
      if (pasted) await insertAt(tester, find.byType(TextField), exampleEmail);
      expectLook(tester, isExample, error: false);
      expect(enabled(tester), isFalse);
      await tester.tap(find.text(sendBtn));
      await settle(tester, 2);
      expect(field(tester).focusNode!.hasFocus, isTrue);
      expectLook(tester, isExample, error: true);
      expect(fake.count('/v1/auth/email/start'), 0);
      await drain(tester);
    });
  }

  testWidgets('TECH-119 AC4: one more part of the domain → accepted',
      (tester) async {
    final fake = backend();
    await pumpEmail(tester, fake);
    await type(tester, exampleEmail);
    expect(find.text(isExample), findsOneWidget);
    await insertAt(tester, find.byType(TextField), '.com');
    expect(find.text(isExample), findsNothing);
    expect(enabled(tester), isTrue);
    await tester.tap(find.text(sendBtn));
    await settle(tester);
    final sent =
        fake.requests.where((r) => r.path == '/v1/auth/email/start').toList();
    expect(sent, hasLength(1));
    expect((sent.single.data as Map)['email'], 'tural@sheasy.az.com');
    await drain(tester);
  });

  for (final lang in ['az', 'ru', 'en']) {
    final l = lookupAppLocalizations(Locale(lang));

    testWidgets('TECH-119 AC6: the hints show the constant, $lang',
        (tester) async {
      await pumpEmail(tester, backend(), locale: Locale(lang));
      expect(field(tester).decoration!.hintText, exampleEmail);
      expect(l.email_need_input(exampleEmail), endsWith(exampleEmail));
      expect(find.text(l.email_need_input(exampleEmail)), findsOneWidget);
      await type(tester, 'aynur@gmail.com');
      expect(l.email_example(exampleEmail), endsWith(exampleEmail));
      expect(find.text(l.email_example(exampleEmail)), findsOneWidget);
      expect(File('lib/l10n/intl_$lang.arb').readAsStringSync(),
          isNot(contains(exampleEmail)));
      await drain(tester);
    });

    for (final dark in [false, true]) {
      testWidgets('TECH-119 AC7: 320, text ×2, $lang, dark: $dark',
          (tester) async {
        useTextScale(tester, 2);
        await pumpEmail(tester, backend(),
            locale: Locale(lang), dark: dark, size: const Size(320, 568));
        await loadInter(tester);
        await type(tester, exampleEmail);
        await tester.ensureVisible(find.text(l.email_is_example));
        await settle(tester, 2);
        expectNotCut(tester, find.byType(Scaffold));
        expect(find.text(l.email_is_example).hitTestable(), findsOneWidget);
        expect(find.byType(FilledButton).hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        await drain(tester);
      });
    }
  }

  testWidgets('TECH-119 AC8: the reason is live and read with the button',
      (tester) async {
    final handle = tester.ensureSemantics();
    await pumpEmail(tester, backend());
    await type(tester, exampleEmail);
    expect(tester.getSemantics(find.text(isExample)),
        containsSemantics(label: isExample, isLiveRegion: true));
    expect(tester.getSemantics(find.text(sendBtn)),
        containsSemantics(label: sendBtn, hint: isExample, isEnabled: false));
    handle.dispose();
    await drain(tester);
  });

  testWidgets('400 VALIDATION_ERROR on email → err_email_invalid at the field',
      (tester) async {
    await pumpEmail(
        tester,
        backend(
            start: (_) async => (
                  400,
                  {
                    ...err('VALIDATION_ERROR'),
                    'details': {
                      'fields': [
                        {'field': 'email', 'code': 'invalid'}
                      ]
                    }
                  }
                )));
    await type(tester, 'aynur@gmail.com');
    await tester.tap(find.text(sendBtn));
    await settle(tester);
    expect(find.text(invalid), findsOneWidget); // no banner next to it
    expectLook(tester, invalid, error: true);

    await type(tester, 'leyla@gmail.com');
    expectLook(tester, example, error: false);
    await drain(tester);
  });

  // M-12: an invisible character gets its own text and is never shown.
  const invisible = 'Ünvanda görünməyən simvol var. Silib yenidən yazın';
  for (final (name, input, hint) in [
    ('U+200B', 'aynur\u200B@gmail.com', invisible),
    ('U+202E', 'aynur\u202E@gmail.com', invisible),
    ('combining U+0301', 'aynu\u0301r@gmail.com', invisible),
    ('U+3164', 'aynur\u3164@gmail.com', invisible),
    ('U+2800', 'aynur\u2800@gmail.com', invisible),
    ('space', 'aynur məmmədova@gmail.com', badChar('boşluq')),
    ('U+00A0', 'aynur\u00A0məmmədova@gmail.com', badChar('boşluq')),
    ('dotless ı', 'aynur@gmaıl.com', badChar('ı')),
  ]) {
    testWidgets('M-12: $name', (tester) async {
      await pumpEmail(tester, backend());
      await type(tester, input);
      expect(find.text(hint), findsOneWidget);
      expect(enabled(tester), isFalse);
      await drain(tester);
    });
  }

  testWidgets('M-12: screen reader: a new reason changes the live text once',
      (tester) async {
    final handle = tester.ensureSemantics();
    await pumpEmail(tester, backend());
    var changes = 0;
    var wasExample = false;
    const full = 'aynur@gmail.com';
    for (var i = 2; i <= full.length; i++) {
      await type(tester, full.substring(0, i));
      final isExample = find.text(example).evaluate().isNotEmpty;
      if (isExample && !wasExample) changes++;
      wasExample = isExample;
      if (i <= 5) {
        expect(tester.getSemantics(find.text(needAt)),
            containsSemantics(label: needAt, isLiveRegion: true));
      }
    }
    expect(tester.getSemantics(find.text(example)),
        containsSemantics(label: example, isLiveRegion: true));
    expect(changes, 1);
    handle.dispose();
    await drain(tester);
  });

  testWidgets('semantics: live hint; disabled button says why', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpEmail(tester, backend());
    await type(tester, 'ay');
    expect(tester.getSemantics(find.text(needAt)),
        containsSemantics(label: needAt, isLiveRegion: true));
    // Same reason while typing → same label, nothing new to announce.
    await type(tester, 'aynur');
    expect(tester.getSemantics(find.text(needAt)),
        containsSemantics(label: needAt, isLiveRegion: true));
    expect(
        tester.getSemantics(find.text(sendBtn)),
        containsSemantics(
            label: sendBtn,
            hint: needAt,
            isButton: true,
            hasEnabledState: true,
            isEnabled: false,
            hasTapAction: true));
    await type(tester, 'aynur@gmail.com');
    expect(tester.getSemantics(find.text(sendBtn)),
        containsSemantics(label: sendBtn, hint: '', isEnabled: true));
    handle.dispose();
    await drain(tester);
  });

  testWidgets('space and hints in RU and EN', (tester) async {
    for (final (locale, hint) in [
      (
        'ru',
        'Символ «пробел» нельзя использовать. '
            'Только латинские буквы, цифры и . _ - +'
      ),
      ('en', "«space» can't be used. Only Latin letters, digits and . _ - +"),
    ]) {
      await pumpEmail(tester, backend(), locale: Locale(locale));
      await type(tester, 'ay nur@gmail.com');
      expect(find.text(hint), findsOneWidget);
      await drain(tester);
    }
  });
}
