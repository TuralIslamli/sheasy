// TECH-153: client rows, initials, search hints and the icon of the error and
// note lines with large text.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/widgets/info_line.dart';
import 'package:sheasy/core/widgets/labeled_text_field.dart';
import 'package:sheasy/core/widgets/phone_field.dart';
import 'package:sheasy/features/appointment_form/presentation/client_picker.dart';
import 'package:sheasy/features/clients/presentation/client_detail_screen.dart';
import 'package:sheasy/features/clients/presentation/clients_screen.dart';
import 'package:sheasy/features/clients/presentation/widgets/client_avatar.dart';
import 'package:sheasy/features/clients/presentation/widgets/client_list_item.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../core/api/fake_backend.dart';
import '../core/widgets/visual_check.dart';
import 'appointment_form/appointment_form_test.dart' as form;
import 'auth/auth_harness.dart';
import 'clients/clients_test.dart' show client;

const _sixty = 'Abcdefghij Klmnopqrst Uvwxyzabcd Efghijklmn Opqrstuvwx Yzabc';
const _names = ['Leyla Məmmədova', 'Məhəmmədəli Əliağazadə', _sixty];

/// Height of the «Müştərilər» search field: empty on 320 / 375 / 393, and with
/// text (measured by the designer).
double _emptyHeight(String lang, double width, double scale) => switch (scale) {
      1.0 => 56,
      1.5 => switch ((lang, width)) {
          (_, 320.0) || ('ru', _) => 88,
          ('en', 375.0) => 88,
          _ => 58,
        },
      _ => width == 320 && lang != 'az' ? 148 : 108,
    };

double _typedHeight(double scale) => switch (scale) {
      1.0 => 56,
      1.5 => 58,
      _ => 68,
    };

FakeBackend _clients() => FakeBackend((o) async => (
      200,
      {
        'items': [
          for (final (i, n) in _names.indexed) client('c$i', n),
        ],
        'page': 0,
        'size': 20,
        'totalItems': _names.length,
      }
    ));

/// The hint is drawn whole: at most 3 lines and no «…».
void _expectWholeHint(WidgetTester t, String hint) {
  final p = t.renderObject<RenderParagraph>(
      find.descendant(of: find.text(hint), matching: find.byType(RichText)));
  expect(p.didExceedMaxLines, isFalse);
  expect(p.maxLines, 3);
  expectNotCut(t, find.text(hint));
  final field = t.getRect(find.byType(TextField).first);
  final r = t.getRect(find.text(hint));
  expect(r.top, greaterThanOrEqualTo(field.top));
  expect(r.bottom, lessThanOrEqualTo(field.bottom));
}

void main() {
  for (final lang in ['az', 'ru', 'en']) {
    for (final width in [320.0, 375.0, 393.0]) {
      for (final scale in [1.0, 1.5, 2.0]) {
        for (final dark in [false, true]) {
          final what = '$lang, $width, ${scale}x, dark: $dark';

          testWidgets('153-AC1–AC5, AC7: «Müştərilər», $what', (t) async {
            useTextScale(t, scale);
            await pumpAuth(t, _clients(),
                home: const Scaffold(body: ClientsScreen()),
                locale: Locale(lang),
                dark: dark,
                size: Size(width, 1600));
            await loadInter(t);
            await settle(t, 2);
            final l = lookupAppLocalizations(Locale(lang));

            for (final (i, name) in _names.indexed) {
              final row = find.byType(ClientListItem).at(i);
              expectNotCut(t, row);
              final chevron = find.descendant(
                  of: row, matching: find.byIcon(LucideIcons.chevronRight));
              expect(chevron, scale > 1.3 ? findsNothing : findsOneWidget);
              if (scale > 1.3) {
                final column = find
                    .descendant(of: row, matching: find.byType(Column))
                    .first;
                expect(t.getRect(row).right - t.getRect(column).right, 16);
              }
              expect(find.text(name), findsOneWidget);
            }
            if (width == 320 && scale == 2) {
              expectOneLine(t, find.text(_names.first), 'Məmmədova');
            }

            // The hint and the height of the field.
            final field = find.byType(TextField);
            _expectWholeHint(t, l.clients_search);
            expect(t.getSize(field).height,
                closeTo(_emptyHeight(lang, width, scale), 1));
            await t.enterText(field, 'L');
            await t.pump();
            expect(find.byIcon(LucideIcons.x), findsOneWidget);
            expect(
                t.getSize(field).height, closeTo(_typedHeight(scale), 1));
            await t.tap(find.byIcon(LucideIcons.x));
            await settle(t, 5);
            _expectWholeHint(t, l.clients_search);

            // The right edge of a row opens the card.
            final r = t.getRect(find.byType(ClientListItem).first);
            await t.tapAt(Offset(r.right - 1, r.center.dy));
            await settle(t, 5);
            expect(find.byType(ClientDetailScreen), findsOneWidget);
            expect(t.takeException(), isNull);
            await drain(t);
          });

          testWidgets('153-AC4, AC5: the search of the form, $what', (t) async {
            useTextScale(t, scale);
            await form.pumpForm(t, form.api(),
                locale: Locale(lang), dark: dark, size: Size(width, 1600));
            await loadInter(t);
            await settle(t, 2);
            final l = lookupAppLocalizations(Locale(lang));
            final field = find.byType(TextField).first;
            _expectWholeHint(t, l.appt_client_search);
            final empty = t.getSize(field).height;
            await t.enterText(field, 'L');
            await t.pump();
            expect(t.getSize(field).height, lessThanOrEqualTo(empty));
            await t.enterText(field, '');
            await settle(t, 5);
            _expectWholeHint(t, l.appt_client_search);
            expect(t.takeException(), isNull);
            await drain(t);
          });

          testWidgets('153-AC6: the icon of the four shared lines, $what',
              (t) async {
            useTextScale(t, scale);
            const short = 'Xəta';
            const long = 'Bu nömrə ilə başqa müştəri var və bu sətir bir neçə '
                'sətrə keçəcək qədər uzundur';
            final controllers = [PhoneController(), PhoneController()];
            final text = TextEditingController();
            await pumpAuth(t, form.api(),
                locale: Locale(lang),
                dark: dark,
                size: Size(width, 4000),
                home: Scaffold(
                    body: ListView(children: [
                  for (final (i, s) in [short, long].indexed) ...[
                    FieldError('a $s'),
                    InfoLine('b $s'),
                    LabeledTextField(
                        label: 'x',
                        controller: text,
                        onChanged: (_) {},
                        error: 'c $s'),
                    PhoneField(
                        label: 'x',
                        controller: controllers[i],
                        onChanged: () {},
                        error: 'd $s'),
                  ],
                ])));
            await loadInter(t);
            await settle(t, 2);
            for (final s in [short, long]) {
              for (final p in ['a', 'b', 'c', 'd']) {
                final line = find.text('$p $s');
                expectIconOnFirstLine(
                    t,
                    find.descendant(
                        of: find
                            .ancestor(of: line, matching: find.byType(Row))
                            .first,
                        matching: find.byType(Icon)),
                    line,
                    size: 16 * scale);
              }
            }
            expect(t.takeException(), isNull);
            await drain(t);
          });
        }
      }
    }
  }

  testWidgets('153-AC2: the chevron stays at exactly 130 %', (t) async {
    useTextScale(t, 1.3);
    await pumpAuth(t, _clients(), home: const Scaffold(body: ClientsScreen()));
    expect(
        find.descendant(
            of: find.byType(ClientListItem),
            matching: find.byIcon(LucideIcons.chevronRight)),
        findsNWidgets(_names.length));
    await drain(t);
  });

  for (final large in [false, true]) {
    for (final scale in [1.5, 2.0]) {
      testWidgets('153-AC7: initials stop at 130 %, large: $large, ${scale}x',
          (t) async {
        Future<Size> initials(double s) async {
          useTextScale(t, s);
          await pumpAuth(t, form.api(),
              home: Scaffold(
                  body: Center(
                      child: ClientAvatar(
                          name: 'Məryəm Məmmədova', large: large))));
          await loadInter(t);
          return t.getSize(find.text('MM'));
        }

        final at130 = await initials(1.3);
        await drain(t);
        final size = await initials(scale);
        expect(size, at130);
        final circle = t.getRect(find.byType(ClientAvatar));
        expect(circle.size, Size.square(large ? 80 : 48));
        final box = t.getRect(find.text('MM'));
        for (final corner in [box.topLeft, box.bottomRight]) {
          expect((corner - circle.center).distance,
              lessThanOrEqualTo(circle.width / 2));
        }
        await drain(t);
      });
    }
  }
}
