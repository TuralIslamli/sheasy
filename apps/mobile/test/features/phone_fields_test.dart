// TECH-75 rules 33–42: the same number rule in all four phone fields.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart' show Client;
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/phone_field.dart';
import 'package:sheasy/features/clients/presentation/client_edit_sheet.dart';
import 'package:sheasy/features/onboarding/presentation/name_step.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../core/api/fake_backend.dart';
import '../test_me.dart';
import '../core/widgets/visual_check.dart';
import 'appointment_form/appointment_form_test.dart' as form;
import 'auth/auth_harness.dart';
import 'phone_input.dart';

const notAz = 'Azərbaycan nömrəsi lazımdır: +994 və 9 rəqəm';
const hint994 = 'Ölkə kodu +994 artıq yazılıb. Nömrəni yoxlayın';
const format = '9 rəqəm yazın. Nümunə: 50\u00a0123-45-67';
const incomplete = 'Nömrə tam deyil. Nümunə: 50\u00a0123-45-67';

/// The example number in [text] is on one line.
void expectNumberWhole(WidgetTester t, String text) {
  const number = '50\u00a0123-45-67';
  final at = text.indexOf(number);
  final boxes = t
      .renderObject<RenderParagraph>(find.descendant(
          of: find.text(text), matching: find.byType(RichText)))
      .getBoxesForSelection(
          TextSelection(baseOffset: at, extentOffset: at + number.length));
  expect(boxes.map((b) => b.top.round()).toSet(), hasLength(1), reason: text);
}

typedef Open = Future<void> Function(WidgetTester t, FakeBackend fake,
    {Locale locale, Size size, bool dark});

final fields = <(String, Open)>[
  (
    'new client card',
    (t, fake, {locale = const Locale('az'), size = const Size(390, 1200), dark = true}) async {
      await form.pumpForm(t, fake, locale: locale, size: size, dark: dark);
      await t.enterText(find.byType(TextField).first, 'Kamran');
      await settle(t, 6);
      final l = lookupAppLocalizations(locale);
      await form.tap(t, find.text(l.appt_new_client_q('Kamran')));
    }
  ),
  (
    'client sheet',
    (t, fake, {locale = const Locale('az'), size = const Size(390, 1200), dark = true}) async {
      await pumpAuth(t, fake,
          locale: locale,
          size: size,
          dark: dark,
          home: Scaffold(
              body: ClientEditSheet(
                  onGone: () async {},
                  client: Client.fromJson((form.clientPage([
            {'id': 'c1', 'name': 'Leyla'}
          ])['items'] as List)
                      .single as Map<String, dynamic>))));
    }
  ),
  (
    'onboarding',
    (t, fake, {locale = const Locale('az'), size = const Size(390, 1200), dark = true}) async {
      await pumpAuth(t, fake,
          locale: locale,
          size: size,
          dark: dark,
          home: NameStep(onDone: (_) {}, onBack: () {}, initialName: 'Leyla'));
    }
  ),
  (
    'profile',
    (t, fake, {locale = const Locale('az'), size = const Size(390, 1200), dark = true}) async {
      await pumpAuth(t, fake,
          locale: locale, size: size, dark: dark, home: const ProfileEditScreen());
      await t.enterText(find.byType(TextField).at(1), '');
      await t.pump();
    }
  ),
];

/// Name first, phone second on every screen.
final phone = find.byType(TextField).at(1);

/// The baseline of the text on the screen.
double baseline(WidgetTester t, Finder f) {
  final box = t.renderObject<RenderBox>(f);
  return box.localToGlobal(Offset.zero).dy +
      box.getDryBaseline(box.constraints, TextBaseline.alphabetic)!;
}

final digitsBox = find.descendant(
    of: phone,
    matching: find.byElementPredicate(
        (e) => e is RenderObjectElement && e.renderObject is RenderEditable));

/// The 1 px line after «+994».
final divider = find.byWidgetPredicate(
    (w) => w is Container && w.constraints?.maxWidth == 1);

/// The one «+994» of the field.
Finder code(WidgetTester t) {
  final f = find.descendant(
      of: find.descendant(
          of: find.byType(PhoneField), matching: find.text('+994')),
      matching: find.byType(RichText));
  expect(f, findsOneWidget);
  return f;
}

bool inline(WidgetTester t) =>
    t.getRect(phone).contains(t.getCenter(code(t)));

double fontSize(WidgetTester t) {
  final r = t.renderObject<RenderEditable>(digitsBox);
  return r.textScaler.scale(r.text!.style!.fontSize!);
}

/// The number is on one line inside its box and is not scrolled.
void expectWholeNumber(WidgetTester t) {
  final r = t.renderObject<RenderEditable>(digitsBox);
  expect(r.maxScrollExtent, 0);
  expect(r.offset.pixels, 0);
  expect(r.getMaxIntrinsicWidth(double.infinity),
      lessThanOrEqualTo(r.size.width));
}

/// The line of an empty field and of a complete number.
String? usual(String name) => switch (name) {
      'new client card' => null,
      'client sheet' => 'İstəyə görə',
      _ => 'Müştərilər qeydiyyatdan sonra bu nömrəyə zəng edəcək',
    };

/// [line] is the only one under the phone (nothing if null).
void expectLine(WidgetTester t, String? line, {bool error = false}) {
  final texts = [
    for (final e in find
        .descendant(of: find.byType(PhoneField), matching: find.byType(Text))
        .evaluate())
      if (t.getTopLeft(find.byWidget(e.widget)).dy > t.getRect(phone).bottom)
        (e.widget as Text).data
  ];
  expect(texts, [if (line != null) line]);
  final tokens = t.element(phone).tokens;
  final border =
      t.widget<TextField>(phone).decoration!.enabledBorder!.borderSide;
  expect(border.color == tokens.statusError, error);
  if (error) expect(border.width, 2);
  if (line == format) {
    expect(textColor(t, find.text(format)), tokens.textSecondary);
  }
}

void main() {
  for (final (name, open) in fields) {
    group(name, () {
      for (final (width, scale) in [(320.0, 1.0), (393.0, 1.0), (393.0, 1.3)]) {
        for (final dark in [false, true]) {
          testWidgets(
              'AC1: «+994», divider and number in one line, ${width.toInt()} ×$scale '
              '${dark ? 'dark' : 'light'}', (t) async {
            useTextScale(t, scale);
            await open(t, form.api(), size: Size(width, 1200), dark: dark);
            await loadInter(t);
            await insertAt(t, phone, '501234567');
            expect(inline(t), isTrue);
            expect(find.descendant(of: phone, matching: divider), findsOneWidget);
            expect(baseline(t, code(t)), closeTo(baseline(t, digitsBox), .5));
            expect(t.getRect(code(t)).right, lessThan(t.getRect(digitsBox).left));
            await drain(t);
          });
        }
      }

      for (final number in ['501234567', '444444444', '888888888']) {
        testWidgets('AC2: 320 ×2: «+994» above, $number whole', (t) async {
          useTextScale(t, 2);
          await open(t, form.api(), size: const Size(320, 1200));
          await loadInter(t);
          await insertAt(t, phone, number);
          expect(inline(t), isFalse);
          expect(find.descendant(of: phone, matching: divider), findsNothing);
          expect(fontSize(t), 28);
          expectWholeNumber(t);
          final above = t.getRect(code(t)), box = t.getRect(phone);
          expect(box.top - above.bottom, 4);
          expect(above.left - box.left, 16);
          expect(above.left, closeTo(t.getRect(digitsBox).left, .5));
          await drain(t);
        });
      }

      for (final (width, scale) in [
        (320.0, 1.0), (320.0, 1.3), (320.0, 1.6), (320.0, 2.0), (320.0, 3.0), //
        (360.0, 2.0), (393.0, 1.8), (393.0, 2.0), (393.0, 3.0),
      ]) {
        testWidgets('AC3: «+994» stays while typing, ${width.toInt()} ×$scale',
            (t) async {
          useTextScale(t, scale);
          await open(t, form.api(), size: Size(width, 1600));
          await loadInter(t);
          Offset at() =>
              t.getTopLeft(code(t)) - t.getTopLeft(find.byType(PhoneField));
          final (line, start) = (inline(t), at());
          for (var n = 1; n <= 9; n++) {
            await t.enterText(phone, '444444444'.substring(0, n));
            await t.pump();
            expect((inline(t), at()), (line, start), reason: '$n digits');
          }
          expectWholeNumber(t);
          for (var n = 8; n >= 0; n--) {
            await t.enterText(phone, '444444444'.substring(0, n));
            await t.pump();
            expect((inline(t), at()), (line, start), reason: 'back to $n');
          }
          await drain(t);
        });
      }

      testWidgets('AC4: 320 ×3: the number shrinks just enough', (t) async {
        useTextScale(t, 3);
        await open(t, form.api(), size: const Size(320, 2400));
        await loadInter(t);
        await insertAt(t, phone, '444444444');
        expectWholeNumber(t);
        expect(fontSize(t), inInclusiveRange(28, 42));
        final label = t.renderObject<RenderParagraph>(find
            .descendant(of: find.byType(PhoneField), matching: find.byType(RichText))
            .first);
        expect(label.textScaler.scale(12), 36);
        await drain(t);
      });

      testWidgets('AC5, AC9: the hint of the format from the first digit to the '
          'eighth', (t) async {
        await open(t, form.api());
        await t.enterText(phone, '');
        await t.pump();
        expectLine(t, usual(name));
        for (var n = 1; n <= 8; n++) {
          await insertAt(t, phone, '501234567'[n - 1]);
          expectLine(t, format);
        }
        await insertAt(t, phone, '7');
        expectLine(t, usual(name));
        await drain(t);
      });

      testWidgets('AC6, AC9: left unfinished: the error; back: the hint',
          (t) async {
        await open(t, form.api());
        await insertAt(t, phone, '501234');
        expectLine(t, format);
        FocusManager.instance.primaryFocus?.unfocus();
        await settle(t, 2);
        expectLine(t, incomplete, error: true);
        await t.showKeyboard(phone);
        await settle(t, 2);
        expectLine(t, format);
        await drain(t);
      });

      testWidgets('AC7: nine digits from 0 are unfinished', (t) async {
        await open(t, form.api());
        await t.enterText(phone, '050123456');
        await t.pump();
        expectLine(t, format);
        FocusManager.instance.primaryFocus?.unfocus();
        await settle(t, 2);
        expectLine(t, incomplete, error: true);
        await drain(t);
      });

      testWidgets('AC8, AC9: from 994: only its hint; left: the error',
          (t) async {
        await open(t, form.api());
        await insertAt(t, phone, '994');
        expectLine(t, hint994);
        FocusManager.instance.primaryFocus?.unfocus();
        await settle(t, 2);
        expectLine(t, incomplete, error: true);
        await insertAt(t, phone, '501234');
        expectLine(t, hint994);
        await drain(t);
      });

      testWidgets('AC9: a refused paste: one line', (t) async {
        await open(t, form.api());
        await insertAt(t, phone, '5012');
        await insertAt(t, phone, '+7 912 345 67 89');
        expectLine(t, notAz, error: true);
        await drain(t);
      });

      testWidgets('AC12: the button puts the unfinished error over the refused '
          'paste', (t) async {
        await open(t, form.api());
        await insertAt(t, phone, '5012');
        await insertAt(t, phone, '+7 912 345 67 89');
        if (name == 'new client card') {
          await form.tap(t, find.text('Manikür'));
        }
        await form.tap(t, find.byType(FilledButton).last);
        expectLine(t, incomplete, error: true);
        await drain(t);
      });

      testWidgets('AC21: one name for the field, notes in it, errors live',
          (t) async {
        final semantics = t.ensureSemantics();
        await open(t, form.api());
        final label = switch (name) {
          'new client card' => 'Telefon (istəyə görə)',
          'client sheet' => 'Telefon',
          _ => 'Telefon nömrəniz',
        };
        final node = find.byWidgetPredicate((w) =>
            w is Semantics && w.properties.label == '$label, +994');
        SemanticsNode read() => t.getSemantics(node);
        await t.enterText(phone, '');
        await t.pump();
        expect(read().label, startsWith('$label, +994'));
        expect(read().getSemanticsData().flagsCollection.isTextField, isTrue);
        expect(find.bySemanticsLabel('+994'), findsNothing);
        if (usual(name) case final help?) expect(read().hint, contains(help));
        for (final (typed, says) in [('5', format), ('994', hint994)]) {
          await t.enterText(phone, typed);
          await t.pump();
          expect(read().hint, contains(says));
          expect(read().getSemanticsData().flagsCollection.isLiveRegion, isFalse);
          expect(find.bySemanticsLabel(says), findsNothing, reason: 'read once');
        }
        FocusManager.instance.primaryFocus?.unfocus();
        await settle(t, 2);
        expect(t.getSemantics(find.text(incomplete)),
            containsSemantics(label: incomplete, isLiveRegion: true));
        expect(read().hint, isNot(contains(incomplete)));
        semantics.dispose();
        await drain(t);
      });

      for (final full in ['00994501234567', '00994 50 123 45 67', '+994501234567']) {
        testWidgets('AC44: «$full» pasted', (t) async {
          await open(t, form.api());
          await insertAt(t, phone, full);
          expect(withCursor(t, phone), '50 123-45-67|');
          expect(find.text(notAz), findsNothing);
          await drain(t);
        });
      }

      testWidgets('AC45, AC48: a refused paste says why, until the next edit',
          (t) async {
        final semantics = t.ensureSemantics();
        await open(t, form.api());
        for (final bad in ['+7 912 345 67 89', '+49 30 12345', '0049 30 12345', 'Leyla']) {
          await insertAt(t, phone, bad);
          expect(withCursor(t, phone), '|', reason: bad);
          expect(find.text(notAz), findsOneWidget, reason: bad);
          // AC50: one live node.
          expect(t.getSemantics(find.text(notAz)),
              containsSemantics(label: notAz, isLiveRegion: true));
          await insertAt(t, phone, '5');
          expect(find.text(notAz), findsNothing, reason: bad);
          await insertAt(t, phone, '012');
          await insertAt(t, phone, bad, at: 2);
          expect(withCursor(t, phone), '50| 12', reason: bad);
          expect(find.text(notAz), findsOneWidget, reason: bad);
          await t.enterText(phone, '');
          await t.pump();
          expect(find.text(notAz), findsNothing, reason: bad);
        }
        final border = t.widget<TextField>(phone).decoration!;
        expect(border.enabledBorder!.borderSide.width, 1);
        semantics.dispose();
        await drain(t);
      });

      testWidgets('AC46, AC47, AC48: a full number does not change', (t) async {
        await open(t, form.api());
        await insertAt(t, phone, '501234567');
        for (final key in ['8', '+']) {
          for (final at in [0, 5, 12]) {
            await insertAt(t, phone, key, at: at);
            expect(withCursor(t, phone), '50 123-45-67'.replaceRange(at, at, '|'));
            expect(find.text(notAz), findsNothing);
          }
        }
        await t.enterText(phone, '');
        await insertAt(t, phone, '994501234');
        expect(withCursor(t, phone), '99 450-12-34|');
        await insertAt(t, phone, '5');
        expect(find.text(notAz), findsNothing);
        await insertAt(t, phone, '567');
        expect(withCursor(t, phone), '99 450-12-34|');
        expect(find.text(notAz), findsOneWidget);
        await insertAt(t, phone, '5');
        expect(find.text(notAz), findsOneWidget);
        await drain(t);
      });

      testWidgets('TECH-140: a pasted full number replaces the one in the field '
          'and takes the refusal off', (t) async {
        await open(t, form.api());
        await insertAt(t, phone, '501234567');
        for (final at in [0, 5, 12]) {
          await insertAt(t, phone, '+7 916 123 45 67', at: at);
          expect(withCursor(t, phone), '50 123-45-67'.replaceRange(at, at, '|'));
          expectLine(t, notAz, error: true);
          for (final (paste, shown) in [
            ('+994 55 999 88 77', '55 999-88-77|'),
            ('0501234567', '50 123-45-67|'),
          ]) {
            await insertAt(t, phone, paste, at: at);
            expect(withCursor(t, phone), shown);
            expectLine(t, usual(name));
          }
        }
        // The same number again: the text does not change, the refusal goes.
        await insertAt(t, phone, '567');
        expectLine(t, notAz, error: true);
        await insertAt(t, phone, '+994501234567');
        expect(withCursor(t, phone), '50 123-45-67|');
        expectLine(t, usual(name));
        await drain(t);
      });

      testWidgets('TECH-161: a number with dashes pasted over another one',
          (t) async {
        await open(t, form.api());
        await insertAt(t, phone, '501112233');
        await insertAt(t, phone, '+7 916 123\u201345\u201367');
        expect(withCursor(t, phone), '50 111-22-33|');
        expectLine(t, notAz, error: true);
        await insertAt(t, phone, '+994 50 123\u201345\u201367');
        expect(withCursor(t, phone), '50 123-45-67|');
        expect(find.text(notAz), findsNothing);
        await drain(t);
      });

      testWidgets('TECH-140: «+994…» typed by one digit', (t) async {
        await open(t, form.api());
        for (final d in '+99450123456'.split('')) {
          await insertAt(t, phone, d);
        }
        expectLine(t, hint994);
        FocusManager.instance.primaryFocus?.unfocus();
        await settle(t, 2);
        expectLine(t, incomplete, error: true);
        await insertAt(t, phone, '7');
        expect(withCursor(t, phone), '50 123-45-67|');
        expectLine(t, usual(name));
        await drain(t);
      });

      testWidgets('AC51: typed with «0»; 9 digits from 0 are unfinished', (t) async {
        final fake = form.api();
        await open(t, fake);
        final before = fake.requests.length;
        for (final d in '050123456'.split('')) {
          await insertAt(t, phone, d);
        }
        expect(withCursor(t, phone), '05 012-34-56|');
        await settle(t, 6);
        expect(fake.requests, hasLength(before));
        FocusManager.instance.primaryFocus?.unfocus();
        await settle(t, 2);
        expect(find.text(incomplete), findsOneWidget);
        // In the form «Saxla» stays active.
        if (name != 'new client card') {
          expect(t.widgetList<FilledButton>(find.byType(FilledButton)).last.onPressed, isNull);
        }
        await insertAt(t, phone, '7');
        expect(withCursor(t, phone), '50 123-45-67|');
        await drain(t);
      });

      testWidgets('AC56, AC57: a number from 994: a hint, saved all the same',
          (t) async {
        final api = form.api(clients: const []);
        final fake = FakeBackend((o) async => o.path == '/v1/me/profile'
            ? (500, err('INTERNAL'))
            : await api.handler(o));
        await open(t, fake);
        final before = fake.requests.length;
        await insertAt(t, phone, '99');
        expect(find.text(hint994), findsNothing);
        await insertAt(t, phone, '4');
        expect(find.text(hint994), findsOneWidget);
        expect(textColor(t, find.text(hint994)),
            t.element(phone).tokens.textPrimary);
        await insertAt(t, phone, '5');
        await t.enterText(phone, '99');
        await t.pump();
        expect(find.text(hint994), findsNothing);
        await insertAt(t, phone, '+7 912 345 67 89');
        expect(find.text(hint994), findsNothing);
        await t.enterText(phone, '50 123-45-67');
        await t.pump();
        expect(find.text(hint994), findsNothing);
        await t.enterText(phone, '');
        await insertAt(t, phone, '994501234');
        await settle(t, 6);
        expect(find.text(hint994), findsOneWidget);
        if (name == 'new client card') await form.tap(t, find.text('Manikür'));
        await form.tap(t, find.byType(FilledButton).last);
        final writes = [
          for (final r in fake.requests.skip(before))
            if (r.method != 'GET') '${r.data}'
        ];
        expect(writes.single, contains('+994994501234'));
        await drain(t);
      });

      if (!name.contains('client')) {
        testWidgets('AC57: an unfinished 994… left: the error, no hint', (t) async {
          await open(t, form.api());
          await insertAt(t, phone, '9945');
          FocusManager.instance.primaryFocus?.unfocus();
          await settle(t, 2);
          expect(find.text(incomplete), findsOneWidget);
          expect(find.text(hint994), findsNothing);
          await drain(t);
        });
      } else {
        testWidgets('AC57: a taken 994… number: «taken», no hint', (t) async {
          await open(
              t,
              form.api(clients: [
                {'id': 'c9', 'name': 'Aysel', 'phoneNumber': '+994994501234'}
              ]));
          await insertAt(t, phone, '994501234');
          expect(find.text(hint994), findsOneWidget);
          await settle(t, 6);
          expect(find.text('Bu nömrə ilə başqa müştəri var: Aysel'), findsOneWidget);
          expect(find.text(hint994), findsNothing);
          await drain(t);
        });
      }

      for (final lang in ['az', 'ru', 'en']) {
        for (final dark in [true, false]) {
          for (final (width, scale) in [
            (320.0, 1.0), (320.0, 2.0), (393.0, 1.0), (393.0, 2.0), //
          ]) {
            testWidgets(
                'AC20, TECH-75 AC37: every line fits ${width.toInt()} ×$scale, '
                '$lang, dark: $dark', (t) async {
              useTextScale(t, scale);
              await open(t, form.api(),
                  locale: Locale(lang), size: Size(width, 568), dark: dark);
              final l = lookupAppLocalizations(Locale(lang));
              for (final (typed, says) in [
                ('+7 912 345 67 89', l.err_phone_not_az),
                ('994', l.phone_starts_994_hint),
                ('5', l.phone_format_hint),
                ('', switch (name) {
                  'new client card' => null,
                  'client sheet' => l.client_phone_help,
                  _ => l.onb_phone_hint,
                }),
                ('501', l.err_phone_incomplete),
              ]) {
                await t.enterText(phone, '');
                if (typed.isNotEmpty) await insertAt(t, phone, typed);
                if (says == l.err_phone_incomplete) {
                  FocusManager.instance.primaryFocus?.unfocus();
                  await settle(t, 2);
                }
                await t.pump();
                if (says != null) expect(find.text(says), findsOneWidget);
                if (says case final text? when text.contains('123-45-67')) {
                  expectNumberWhole(t, text);
                }
                expectNotCut(t, find.byType(PhoneField));
                expect(t.takeException(), isNull);
              }
              await drain(t);
            });
          }
        }
      }
    });
  }

  testWidgets('AC49: «Davam et» with a refused paste sends no number', (t) async {
    final fake = FakeBackend((o) async => (500, err('INTERNAL')));
    await fields[2].$2(t, fake);
    await insertAt(t, phone, '+7 912 345 67 89');
    await form.tap(t, find.text('Davam et'));
    expect(fake.requests.last.data, {'displayName': 'Leyla'});
    await drain(t);
  });

  for (final (name, screen) in <(String, Widget)>[
    (
      'client sheet',
      Scaffold(
          body: ClientEditSheet(
              onGone: () async {},
              client: Client.fromJson((form.clientPage([
                {'id': 'c1', 'name': 'Leyla', 'phoneNumber': '+994994501234'}
              ])['items'] as List)
                  .single as Map<String, dynamic>)))
    ),
    ('profile', const ProfileEditScreen()),
  ]) {
    testWidgets('TECH-140: $name: a pasted full number replaces the saved one',
        (t) async {
      await pumpAuth(t, form.api(),
          home: screen,
          me: testMe.copyWith(
              profile: testMe.profile.copyWith(contactPhone: '+994501234567')));
      final saved = t.widget<TextField>(phone).controller!.text;
      expect(saved, hasLength(12));
      await insertAt(t, phone, '567');
      expect(withCursor(t, phone), '$saved|');
      await insertAt(t, phone, '+994 55 999 88 77', at: 0);
      expect(withCursor(t, phone), '55 999-88-77|');
      expect(find.text(notAz), findsNothing);
      await drain(t);
    });
  }

  testWidgets('a saved number that starts with 0 does not lock the name', (t) async {
    await pumpAuth(t, form.api(),
        home: Scaffold(
            body: ClientEditSheet(
                onGone: () async {},
                client: Client.fromJson((form.clientPage([
          {'id': 'c1', 'name': 'Leyla', 'phoneNumber': '+994050123456'}
        ])['items'] as List)
                    .single as Map<String, dynamic>))));
    await t.enterText(find.byType(TextField).first, 'Leyla M.');
    await t.pump();
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNotNull);
    await drain(t);
  });
}
