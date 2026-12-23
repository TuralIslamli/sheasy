// TECH-75 rules 33–42: the same number rule in all four phone fields.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart' show Client;
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/clients/presentation/client_edit_sheet.dart';
import 'package:sheasy/features/onboarding/presentation/name_step.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../core/api/fake_backend.dart';
import '../core/widgets/visual_check.dart';
import 'appointment_form/appointment_form_test.dart' as form;
import 'auth/auth_harness.dart';
import 'phone_input.dart';

const notAz = 'Azərbaycan nömrəsi lazımdır: +994 və 9 rəqəm';
const hint994 = 'Ölkə kodu +994 artıq yazılıb. Nömrəni yoxlayın';
const incomplete = 'Nömrə 9 rəqəmdən ibarət olmalıdır';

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

void main() {
  for (final (name, open) in fields) {
    group(name, () {
      for (final scale in [1.0, 1.3, 2.0]) {
        for (final dark in [false, true]) {
          testWidgets(
              '«+994» on the line of the digits, ×$scale ${dark ? 'dark' : 'light'}',
              (t) async {
            useTextScale(t, scale);
            await open(t, form.api(), dark: dark);
            await loadInter(t);
            await insertAt(t, phone, '501234567');
            final prefix = find.descendant(
                of: find.descendant(of: phone, matching: find.text('+994')),
                matching: find.byType(RichText));
            final digits = find.descendant(
                of: phone,
                matching: find.byElementPredicate((e) =>
                    e is RenderObjectElement &&
                    e.renderObject is RenderEditable));
            expect(baseline(t, prefix), closeTo(baseline(t, digits), .5));
            await drain(t);
          });
        }
      }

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
        // In the form it is shown by «Saxla».
        if (name != 'new client card') {
          expect(find.text(incomplete), findsOneWidget);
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
          testWidgets('AC37: the text fits 320, ×2, $lang, dark: $dark', (t) async {
            useTextScale(t, 2);
            await open(t, form.api(),
                locale: Locale(lang), size: const Size(320, 568), dark: dark);
            final l = lookupAppLocalizations(Locale(lang));
            for (final (typed, says) in [
              ('+7 912 345 67 89', l.err_phone_not_az),
              ('994', l.phone_starts_994_hint),
            ]) {
              await insertAt(t, phone, typed);
              final p = t.renderObject<RenderParagraph>(find.descendant(
                  of: find.text(says), matching: find.byType(RichText)));
              expect(p.didExceedMaxLines, isFalse);
              expect(p.size.height,
                  greaterThanOrEqualTo(p.getMaxIntrinsicHeight(p.size.width)));
              expect(t.takeException(), isNull);
            }
            await drain(t);
          });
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
