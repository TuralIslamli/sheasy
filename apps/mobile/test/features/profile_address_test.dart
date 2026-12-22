// FB-11: the master's address in «Ayarlar → Profil».
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/profile/domain/address.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../core/api/fake_backend.dart';
import '../test_me.dart';
import 'auth/auth_harness.dart';

const hint =
    'Evdə işləyirsinizsə, yalnız nişangah yazın, dəqiq ünvanı müştəriyə özünüz göndərin';
const after =
    'Ünvanı online qeyd edən hər kəs görəcək. Adı və nömrəni yoxlamırıq';
const public = 'Ünvan qeyd səhifənizdə hamıya görünür. Axtarış sistemləri onu '
    'sonradan gizlətsəniz də bir müddət saxlaya bilər';
const short = 'Ünvan ən azı 5 simvol olmalıdır';
const long = 'Ünvan ən çox 200 simvol ola bilər';
const link = 'Ünvanda link, @ işarəsi və ya telefon nömrəsi ola bilməz';
const format = 'Ünvanı hərf və ya rəqəmlə yazın, görünməyən simvol olmasın';
const home = 'Təbriz küç. 12';

MeResponse me({String? address, String visibility = 'after_booking'}) =>
    testMe.copyWith(
        profile: testMe.profile
            .copyWith(address: address, addressVisibility: visibility));

Future<FakeBackend> pumpProfile(
  WidgetTester tester, {
  MeResponse? user,
  Future<(int, Object)> Function()? patch,
  Size size = const Size(390, 1400),
  bool dark = true,
  Locale locale = const Locale('az'),
}) async {
  final fake = FakeBackend((o) async =>
      patch != null ? await patch() : (200, (user ?? me()).toJson()));
  await pumpAuth(tester, fake,
      home: const ProfileEditScreen(),
      me: user ?? me(),
      size: size,
      dark: dark,
      locale: locale);
  await settle(tester, 4);
  return fake;
}

Finder get address => find.byType(TextField).at(2);

Future<void> type(WidgetTester tester, String text) async {
  await tester.enterText(address, text);
  await settle(tester, 2);
}

Future<void> leave(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await settle(tester, 2);
}

Future<void> save(WidgetTester tester) async {
  await tester.tap(find.text('Saxla'));
  await settle(tester, 6);
}

bool saveEnabled(WidgetTester t) =>
    t.widget<FilledButton>(find.byType(FilledButton)).onPressed != null;

Switch card(WidgetTester t) => t.widget<Switch>(find.byType(Switch));

Future<void> toggle(WidgetTester tester) async {
  await tester.tap(find.text('Hamı görsün'));
  await settle(tester, 3);
}

Object? bodyOf(FakeBackend f) =>
    f.requests.singleWhere((r) => r.method == 'PATCH').data;

void main() {
  test('rules: the same as the server', () {
    String check(String raw) => addressError(raw)?.name ?? 'ok';
    for (final ok in [
      '',
      '   ',
      'Bakı 1',
      'Nümunə küç. 12, mənzil 58, 4-cü mərtəbə',
      '🏠 Gənclik',
      '№ ② — ⅣⅤ', // \p{N}, as on the server
      '👩\u200D🦰 salon',
      'ev 12 34 56 78', // 8 digits
      'a' * 200,
    ]) {
      expect(check(ok), 'ok', reason: ok);
    }
    for (final bad in [
      'http://x',
      'WWW.fake-bank.az',
      'WwW. salon',
      'ev a@b küçəsi',
      'zəng 055 123 45 67',
      '(055)-123-45-67',
      '123456789',
    ]) {
      expect(check(bad), 'link', reason: bad);
    }
    for (final bad in [
      'Bakı\u200B küçəsi',
      'Bakı\uFEFF',
      'ab\u200Dcd ef',
      'Bakı \u3164 şəhəri',
      '— ... —',
    ]) {
      expect(check(bad), 'format', reason: bad);
    }
    expect(check('Bakı'), 'tooShort');
    expect(check('a' * 201), 'tooLong');
    // Code points, not UTF-16 units: 200 emoji are 200.
    expect(check('a${'🏠' * 199}'), 'ok');
    // Priority: format → link → long.
    expect(check('www.\u200B'), 'format');
    expect(check('www.${'a' * 200}'), 'link');
    expect(normalizeAddress('  Təbriz küç.\n\u00A012  '), 'Təbriz küç. 12');
    // Before the field is left: «short» and «no letter» wait.
    expect(addressError('ab', left: false), isNull);
    expect(addressError('———', left: false), isNull);
  });

  test(
      'model: fields default when the server does not send them; no PII in '
      'toString', () {
    final json = testMe.profile.toJson()
      ..remove('address')
      ..remove('addressVisibility');
    final p = MasterProfile.fromJson(json);
    expect(p.address, isNull);
    expect(p.addressVisibility, 'after_booking');
    final full = me(address: 'Marker küç. 7');
    expect(full.toString(), isNot(contains('Marker')));
    expect(full.profile.toString(), isNot(contains('Marker')));
  });

  testWidgets(
      'empty: hint, switch disabled with a readable caption; no counter',
      (tester) async {
    await pumpProfile(tester);
    expect(find.text(hint), findsOneWidget);
    expect(find.text(after), findsOneWidget);
    expect(find.textContaining('/200'), findsNothing);
    await toggle(tester);
    expect(card(tester).value, isFalse);
    expect(find.text(public), findsNothing);
    await type(tester, '   ');
    await toggle(tester);
    expect(card(tester).value, isFalse);
    await drain(tester);
  });

  testWidgets('a new address is saved in one line; the switch stays off',
      (tester) async {
    final fake = await pumpProfile(tester);
    await type(tester, '  Təbriz küç.\n12  ');
    await save(tester);
    expect(bodyOf(fake), {'address': home});
    await drain(tester);
  });

  for (final dark in [false, true]) {
    testWidgets('«Hamı görsün»: warning look, sent as public (dark: $dark)',
        (tester) async {
      final fake =
          await pumpProfile(tester, user: me(address: home), dark: dark);
      await toggle(tester);
      final t = tester.element(find.byType(Switch)).tokens;
      final box = tester.widget<AnimatedContainer>(find.ancestor(
          of: find.byType(Switch), matching: find.byType(AnimatedContainer)));
      expect((box.decoration! as BoxDecoration).color, t.statusWarningSubtle);
      expect(find.text(public), findsOneWidget);
      expect(card(tester).value, isTrue);
      await save(tester);
      expect(bodyOf(fake), {'addressVisibility': 'public'});
      await drain(tester);
    });
  }

  testWidgets(
      'clearing the address turns the switch off and sends '
      'after_booking', (tester) async {
    final fake = await pumpProfile(tester,
        user: me(address: home, visibility: 'public'));
    expect(card(tester).value, isTrue);
    await type(tester, '');
    expect(card(tester).value, isFalse);
    await save(tester);
    expect(
        bodyOf(fake), {'address': null, 'addressVisibility': 'after_booking'});
    await drain(tester);
  });

  testWidgets(
      'public with no address: shown off; the first address goes with '
      'after_booking; nothing to discard on open', (tester) async {
    final fake = await pumpProfile(tester, user: me(visibility: 'public'));
    expect(card(tester).value, isFalse);
    expect(
        tester
            .widget<PopScope>(find.byWidgetPredicate((w) => w is PopScope))
            .canPop,
        isTrue);
    await type(tester, home);
    await save(tester);
    expect(
        bodyOf(fake), {'address': home, 'addressVisibility': 'after_booking'});
    await drain(tester);
  });

  testWidgets('unchanged address and switch are not sent', (tester) async {
    final fake = await pumpProfile(tester,
        user: me(address: home, visibility: 'public'));
    await tester.enterText(find.byType(TextField).first, 'Aynur');
    await settle(tester, 2);
    await save(tester);
    expect(bodyOf(fake), {'displayName': 'Aynur'});
    await drain(tester);
  });

  for (final (what, change) in [
    ('address', (WidgetTester t) => type(t, '$home A')),
    ('switch', toggle),
  ]) {
    testWidgets('back after changing the $what asks about unsaved changes',
        (tester) async {
      await pumpProfile(tester, user: me(address: home));
      await change(tester);
      await tester.binding.handlePopRoute();
      await settle(tester, 4);
      expect(find.byType(Dialog), findsOneWidget);
      await drain(tester);
    });
  }

  testWidgets(
      'short and letterless wait for blur; link and long are at once; '
      '«Saxla» disabled', (tester) async {
    await pumpProfile(tester);
    for (final (text, error) in [('Bakı', short), ('———————', format)]) {
      await tester.tap(address);
      await type(tester, '');
      await type(tester, text);
      expect(saveEnabled(tester), isFalse, reason: text);
      await leave(tester);
      expect(find.text(error), findsOneWidget);
      expect(find.text(hint), findsNothing);
    }
    for (final (text, error) in [
      ('www.salon.az', link),
      ('Ev 055 123 45 67', link),
      ('a' * 211, long),
      ('Bakı\u200B küçəsi', format),
    ]) {
      await type(tester, text);
      expect(find.text(error), findsOneWidget, reason: text);
      expect(saveEnabled(tester), isFalse);
    }
    await drain(tester);
  });

  testWidgets('counter from 180; above 200 in the error colour, nothing cut',
      (tester) async {
    await pumpProfile(tester);
    await type(tester, 'a' * 179);
    expect(find.text('179/200'), findsNothing);
    await type(tester, 'a' * 180);
    expect(find.text('180/200'), findsOneWidget);
    await type(tester, 'a' * 211);
    final t = tester.element(find.text('211/200')).tokens;
    expect(
        tester.widget<Text>(find.text('211/200')).style!.color, t.statusError);
    expect(tester.widget<TextField>(address).controller!.text, 'a' * 211);
    await drain(tester);
  });

  for (final (code, text) in [
    ('too_short', short),
    ('too_long', long),
    ('pattern', link),
    ('format', format),
    ('something_new', format),
  ]) {
    testWidgets('server address/$code → under the field until edited',
        (tester) async {
      await pumpProfile(tester,
          size: const Size(390, 600),
          patch: () async => (
                400,
                {
                  ...err('VALIDATION_ERROR'),
                  'details': {
                    'fields': [
                      {'field': 'address', 'code': code}
                    ]
                  },
                }
              ));
      await tester.ensureVisible(address);
      await type(tester, home);
      await leave(tester);
      await save(tester);
      expect(find.text(text), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(saveEnabled(tester), isFalse);
      expect(tester.widget<TextField>(address).controller!.text, home);
      await type(tester, '$home A');
      expect(find.text(text), findsNothing);
      expect(saveEnabled(tester), isTrue);
      await drain(tester);
    });
  }

  testWidgets('no network → snackbar, values stay, «Saxla» enabled',
      (tester) async {
    await pumpProfile(tester, patch: () async => throw StateError('offline'));
    await type(tester, home);
    await save(tester);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(tester.widget<TextField>(address).controller!.text, home);
    expect(saveEnabled(tester), isTrue);
    await drain(tester);
  });

  testWidgets('switch semantics: one node with its own label and the caption',
      (tester) async {
    final handle = tester.ensureSemantics();
    await pumpProfile(tester, user: me(address: home));
    expect(
        tester.getSemantics(find.text('Hamı görsün')),
        containsSemantics(
            label: 'Ünvanı hamı görsün',
            hint: after,
            hasToggledState: true,
            isToggled: false,
            hasTapAction: true));
    await toggle(tester);
    expect(tester.getSemantics(find.text('Hamı görsün')),
        containsSemantics(hint: public, isToggled: true));
    handle.dispose();
    await drain(tester);
  });

  testWidgets('screen reader: the hint or the error is linked to the field',
      (tester) async {
    final handle = tester.ensureSemantics();
    await pumpProfile(tester);
    final field = find.descendant(
        of: address, matching: find.byType(EditableText));
    expect(tester.getSemantics(field),
        containsSemantics(isTextField: true, hint: hint));
    await type(tester, 'www.salon.az');
    expect(tester.getSemantics(field),
        containsSemantics(isTextField: true, hint: link));
    handle.dispose();
    await drain(tester);
  });

  testWidgets('announcements: the caption once per toggle; the counter only '
      'when 180 and 200 are reached', (tester) async {
    List<String> said() =>
        [for (final a in tester.takeAnnouncements()) a.message];
    await pumpProfile(tester, user: me(address: 'a' * 190));
    await type(tester, 'a' * 191); // was above 180 on open
    expect(said(), isEmpty);
    await type(tester, 'a' * 200);
    expect(said(), ['200/200']);
    await type(tester, 'a' * 179);
    await type(tester, 'a' * 180);
    await type(tester, 'a' * 181);
    expect(said(), ['180/200']);
    await toggle(tester);
    expect(said(), [public]);
    await drain(tester);
  });

  testWidgets('a saved address: «short» also waits until the field is left',
      (tester) async {
    await pumpProfile(tester, user: me(address: home));
    await tester.tap(address);
    await type(tester, 'Tə');
    expect(find.text(short), findsNothing);
    expect(saveEnabled(tester), isFalse);
    await leave(tester);
    expect(find.text(short), findsOneWidget);
    await drain(tester);
  });

  for (final width in [320.0, 360.0, 390.0]) {
    for (final locale in ['az', 'ru', 'en']) {
      testWidgets('public caption wraps whole, the switch stays ($width $locale)',
          (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpProfile(tester,
            user: me(address: home),
            size: Size(width, 1400),
            locale: Locale(locale));
        final before = tester.getRect(find.byType(Switch));
        await tester.tap(find.byType(Switch), warnIfMissed: false);
        await settle(tester, 4);
        final l = AppLocalizations.of(tester.element(find.byType(Switch)));
        final caption = find.text(l.address_vis_public);
        final box = tester.getRect(find.ancestor(
            of: caption, matching: find.byType(AnimatedContainer)));
        expect(tester.getRect(find.byType(Switch)), before);
        expect(tester.getRect(caption).top, greaterThan(before.bottom));
        expect(box.contains(tester.getRect(caption).bottomRight), isTrue);
        expect(tester.renderObject<RenderParagraph>(caption).didExceedMaxLines,
            isFalse);
        expect(tester.takeException(), isNull);
        await drain(tester);
      });
    }
  }

  testWidgets('320 pt, text 1.3, 200 characters: no overflow', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpProfile(tester, size: const Size(320, 700));
    await tester.ensureVisible(address);
    await type(tester, 'Nümunə küç. ' * 17);
    expect(tester.takeException(), isNull);
    await drain(tester);
  });
}
