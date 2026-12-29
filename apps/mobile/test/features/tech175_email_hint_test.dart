// TECH-175 item 4: the address step of the e-mail change names what is wrong,
// with the same texts as sign-in.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/auth/presentation/email_entry_screen.dart';
import 'package:sheasy/features/settings/presentation/email_change_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../core/api/fake_backend.dart';
import 'auth/auth_harness.dart';
import 'settings/account_test.dart' show AccountApi, pumpAccount;

const _start = '/v1/me/email/change';

List<(String, String)> _cases(AppLocalizations l) => [
      ('', l.email_need_input('tural@sheasy.az')),
      ('yeni', l.email_need_at),
      ('yeni@', l.email_need_domain),
      ('yeni@gmail', l.email_need_domain),
      ('ye ni@gmail.com', l.email_bad_char(l.email_char_space)),
      ('новый@gmail.com', l.email_bad_char('н')),
      ('a@@gmail.com', l.email_one_at),
      ('@gmail.com', l.email_need_name),
      ('${'a' * 65}@gmail.com', l.email_too_long),
      ('a@gmail..com', l.err_email_invalid),
      ('tural@sheasy.az', l.email_is_example),
    ];

bool _enabled(WidgetTester t) =>
    t.widget<FilledButton>(find.byType(FilledButton)).onPressed != null;
TextField _field(WidgetTester t) =>
    t.widget<TextField>(find.byType(TextField));
Color _color(WidgetTester t, String text) =>
    t.widget<Text>(find.text(text)).style!.color!;

Future<void> _enter(WidgetTester t, String typed) async {
  await t.enterText(find.byType(TextField), typed);
  await settle(t, 2);
}

Future<AccountApi> _open(WidgetTester t, [String lang = 'az']) async {
  final api = AccountApi();
  await pumpAccount(t, api,
      home: const EmailChangeScreen(), dark: false, locale: Locale(lang));
  return api;
}

void main() {
  for (final lang in ['az', 'ru', 'en']) {
    testWidgets('175-AC21 $lang: the reason for each address', (t) async {
      final l = lookupAppLocalizations(Locale(lang));
      await _open(t, lang);
      // The field starts empty; type something first so that '' is an edit.
      await _enter(t, 'x');
      for (final (typed, reason) in _cases(l)) {
        await _enter(t, typed);
        expect(find.text(reason), findsOneWidget, reason: typed);
        expect(_enabled(t), isFalse, reason: typed);
      }
      await drain(t);
    });

    testWidgets('175-AC22 $lang: sign-in shows the same', (t) async {
      final l = lookupAppLocalizations(Locale(lang));
      await pumpAuth(t, backend(),
          home: const EmailEntryScreen(initialEmail: 'x'),
          locale: Locale(lang));
      for (final (typed, reason) in _cases(l)) {
        await _enter(t, typed);
        expect(find.text(reason), findsOneWidget, reason: typed);
      }
      await drain(t);
    });
  }

  final l = lookupAppLocalizations(const Locale('az'));

  testWidgets('175-AC23 red only after a tap on the inactive button',
      (t) async {
    Color border() => _field(t).decoration!.enabledBorder!.borderSide.color;
    await _open(t);
    await _enter(t, 'yeni');
    expect(_color(t, l.email_need_at), AppTokens.light.textSecondary);
    _field(t).focusNode!.unfocus();
    await settle(t, 2);
    // Leaving the field turns it red too; start over for the tap.
    expect(_color(t, l.email_need_at), AppTokens.light.statusError);
    await drain(t);

    final api = await _open(t);
    await _enter(t, 'yeni');
    expect(_color(t, l.email_need_at), AppTokens.light.textSecondary);
    expect(border(), AppTokens.light.borderStrong);
    await t.tap(find.text(l.email_send_code));
    await settle(t, 3);
    expect(_color(t, l.email_need_at), AppTokens.light.statusError);
    expect(border(), AppTokens.light.statusError);
    expect(_field(t).focusNode!.hasFocus, isTrue);
    expect(api.fake.count(_start), 0);
    await drain(t);
  });

  testWidgets('175-AC24 the example, then the server: the same address',
      (t) async {
    final api = await _open(t);
    api.answer = (o) async => o.path == _start
        ? (
            400,
            {
              ...err('VALIDATION_ERROR'),
              'details': {
                'fields': [
                  {'field': 'newEmail', 'code': 'same_as_current'}
                ]
              }
            }
          )
        : null;
    await _enter(t, 'ali@sheasy.az');
    final example = l.email_example('tural@sheasy.az');
    expect(_color(t, example), AppTokens.light.textSecondary);
    expect(_enabled(t), isTrue);
    await t.tap(find.text(l.email_send_code));
    await settle(t, 6);
    expect(_color(t, l.err_email_same), AppTokens.light.statusError);
    await _enter(t, 'yeni@salon.az');
    expect(find.text(l.err_email_same), findsNothing);
    expect(find.text(example), findsOneWidget);
    await drain(t);
  });

  testWidgets('175-AC25 taken under the field, no network above it',
      (t) async {
    final api = await _open(t);
    api.takenEmail = 'yeni@salon.az';
    await _enter(t, 'yeni@salon.az');
    await t.tap(find.text(l.email_send_code));
    await settle(t, 6);
    expect(_color(t, l.err_email_taken), AppTokens.light.statusError);

    api.answer = (o) async => o.path == _start ? throw StateError('net') : null;
    await _enter(t, 'basqa@salon.az');
    await t.tap(find.text(l.email_send_code));
    await settle(t, 6);
    final example = l.email_example('tural@sheasy.az');
    expect(_color(t, example), AppTokens.light.textSecondary);
    expect(t.getTopLeft(find.text(l.err_network)).dy,
        lessThan(t.getTopLeft(find.byType(TextField)).dy));
    await drain(t);
  });
}
