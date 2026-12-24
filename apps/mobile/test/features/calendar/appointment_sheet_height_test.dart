// TECH-134: the appointment card fits the screen and closes by a drag at any
// length of the note and any text size (audit 2: B-1, B-9, B-9b, B-9c).
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/appointment_form/presentation/client_picker.dart'
    show FieldError;
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/calendar/presentation/widgets/price_sheet.dart';

import '../../core/widgets/visual_check.dart';
import 'appointments_harness.dart';

const _note = 'Rəng: tünd qırmızı, forma badam. Əllərində allergiya var, '
    'asetonsuz təmizləyici istifadə etmək lazımdır. Keçən dəfə sol əlin iki '
    'dırnağı sınmışdı, möhkəmləndirici baza çəkmək. Uşaqla gələ bilər, '
    'ona görə 10 dəqiqə əlavə vaxt saxlamaq. Çay içmir, qəhvə istəyir. '
    'Növbəti dəfə pedikürlə birlikdə yazılmaq istəyir. ';

String _noteOf(int length) => (_note * 3).substring(0, length);

final _card = find.byType(AppointmentDetailSheet);
final _name =
    find.descendant(of: _card, matching: find.text('Könül Rəhimova'));

final _scroll =
    find.descendant(of: _card, matching: find.byType(SingleChildScrollView));
final _fadeTop = find.byKey(const ValueKey('fade_top'));
final _fadeBottom = find.byKey(const ValueKey('fade_bottom'));
final _chevron = find.byIcon(LucideIcons.chevronDown);

/// What stays free above a tall sheet.
double _gap(double top) => max(56, top + 44);

Future<AppointmentsApi> _open(WidgetTester t,
    {required Size size,
    required double top,
    double scale = 1,
    String? notes,
    String status = 'scheduled',
    bool dark = true}) async {
  final range = DateRange(DateTime(2026, 6, 1), DateTime(2026, 6, 7));
  useTextScale(t, scale);
  await loadInter(t);
  final api = AppointmentsApi([
    appt(
        id: 'a1',
        startsAt: '2026-06-05T06:00:00Z',
        endsAt: '2026-06-05T07:00:00Z',
        status: status,
        source: 'online',
        bookedName: 'Aysel',
        notes: notes),
  ]);
  await pumpScreen(t,
      api: api,
      dark: dark,
      size: size,
      home: Consumer(builder: (context, ref, _) {
        final list = ref.watch(appointmentsProvider(range)).valueOrNull;
        return TextButton(
            onPressed: () => showAppointmentDetail(context,
                appointment: list!.first,
                range: range,
                clock: DateTime.utc(2026, 6, 5, 9)),
            child: const Text('open'));
      }));
  final inset = FakeViewPadding(top: top, bottom: top > 20 ? 34 : 0);
  t.view
    ..padding = inset
    ..viewPadding = inset;
  await t.pumpAndSettle();
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
  return api;
}

Future<void> _scrollTo(WidgetTester t, double Function(ScrollPosition p) at) async {
  final p = Scrollable.of(t.element(
          find.descendant(of: _scroll, matching: find.byType(Column)).first))
      .position;
  p.jumpTo(at(p));
  await t.pumpAndSettle();
}

void _expectFades({required bool top, required bool bottom}) {
  expect(_fadeTop, top ? findsOneWidget : findsNothing);
  expect(_fadeBottom, bottom ? findsOneWidget : findsNothing);
}

/// The card leaves the gap above it; the name is above
/// the scrolling part; everything can be scrolled to.
Future<void> _expectFits(WidgetTester t, double top) async {
  expect(t.takeException(), isNull);
  expect(t.getRect(find.byType(BottomSheet)).top,
      greaterThanOrEqualTo(_gap(top)));
  final list = find.descendant(
      of: _card, matching: find.byType(SingleChildScrollView));
  expect(t.getRect(_name).bottom, lessThanOrEqualTo(t.getRect(list).top));
  final cancel = find.descendant(of: _card, matching: find.text('Ləğv et'));
  await t.ensureVisible(cancel);
  await t.pumpAndSettle();
  expect(cancel.hitTestable(), findsOneWidget);
  expect(_name.hitTestable(), findsOneWidget);
}

const _phones = [
  ('320 × 568', Size(320, 568), 20.0),
  ('iPhone SE', Size(375, 667), 20.0),
  ('iPhone 13 mini', Size(375, 812), 50.0),
  ('iPhone 15', Size(393, 852), 59.0),
  ('iPhone 15 Pro Max', Size(430, 932), 59.0),
];

void main() {
  setUpAll(initBakuTime);

  for (final (name, size, top) in _phones) {
    for (final scale in [1.0, 1.35, 2.0, 3.1]) {
      for (final notes in [null, _noteOf(500)]) {
        final note = notes == null ? 'no note' : '500 characters';
        final what = '$name, ×$scale, $note';
        for (final (by, from) in <(String, Offset Function(WidgetTester))>[
          ('the handle', (t) => t.getRect(find.byType(BottomSheet)).topCenter + const Offset(0, 14)),
          ('the name', (t) => t.getCenter(_name)),
        ]) {
          testWidgets('B-1 $what: fits and closes by $by', (t) async {
            await _open(t, size: size, top: top, scale: scale, notes: notes);
            await _expectFits(t, top); // scrolled to the end now
            await t.dragFrom(from(t), Offset(0, size.height * 0.6));
            await t.pumpAndSettle();
            expect(_card, findsNothing);
          });
        }
      }
    }
  }

  for (final (name, size, top, gap, y) in [
    ('320 × 568', const Size(320, 568), 20.0, 64.0, 40.0),
    ('393 × 852', const Size(393, 852), 59.0, 103.0, 80.0),
  ]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets(
          'criterion 6, $name, ×$scale: the card starts at $gap, a tap at $y '
          'closes it', (t) async {
        await _open(t, size: size, top: top, scale: scale, notes: _noteOf(500));
        expect(t.getRect(find.byType(BottomSheet)).top, gap);
        await t.tapAt(Offset(size.width / 2, y));
        await t.pumpAndSettle();
        expect(_card, findsNothing);
      });
    }
  }

  testWidgets('without a status bar the card starts at 56', (t) async {
    await _open(t, size: const Size(320, 568), top: 0, notes: _noteOf(500));
    expect(t.getRect(find.byType(BottomSheet)).top, 56);
  });

  for (final (name, size, top) in _phones) {
    testWidgets('B-9 $name: no length of the note takes the whole screen',
        (t) async {
      for (var n = 40; n <= 500; n += 60) {
        await _open(t, size: size, top: top, notes: _noteOf(n));
        await _expectFits(t, top);
        await t.pumpWidget(const SizedBox());
      }
    });

    testWidgets('B-9b, B-9c $name: no text size takes the whole screen',
        (t) async {
      for (final notes in [null, _noteOf(330)]) {
        for (final scale in [1.0, 1.12, 1.24, 1.35, 1.64, 1.94, 2.35, 2.76, 3.12]) {
          await _open(t, size: size, top: top, scale: scale, notes: notes);
          await _expectFits(t, top);
          await t.pumpWidget(const SizedBox());
        }
      }
    });
  }

  group('TECH-134 edge fades', () {
    for (final dark in [false, true]) {
      testWidgets(
          'criterion 7, dark: $dark: the bottom one before the first touch, '
          'both in the middle, the top one at the end', (t) async {
        await _open(t,
            size: const Size(320, 568), top: 20, notes: _noteOf(500), dark: dark);
        _expectFades(top: false, bottom: true);
        await t.drag(_scroll, const Offset(0, -100));
        await t.pumpAndSettle();
        _expectFades(top: true, bottom: true);

        final area = t.getRect(_scroll);
        final color = Color(dark ? 0xFF101828 : 0xFFFFFFFF);
        for (final (fade, top) in [(_fadeTop, true), (_fadeBottom, false)]) {
          expect(
              t.getRect(fade),
              Rect.fromLTWH(
                  area.left, top ? area.top : area.bottom - 24, area.width, 24));
          final box = t.widget<DecoratedBox>(
              find.descendant(of: fade, matching: find.byType(DecoratedBox)));
          final g = (box.decoration as BoxDecoration).gradient! as LinearGradient;
          expect(g.colors, [color.withAlpha(0), color]);
          expect(g.end, top ? Alignment.topCenter : Alignment.bottomCenter);
        }

        await _scrollTo(t, (p) => p.maxScrollExtent);
        _expectFades(top: true, bottom: false);
        await _scrollTo(t, (_) => 0);
        _expectFades(top: false, bottom: true);
      });
    }

    testWidgets('criterion 8: everything fits, no fades', (t) async {
      await _open(t, size: const Size(393, 852), top: 59, notes: 'Badam');
      _expectFades(top: false, bottom: false);
    });

    for (final below in [true, false]) {
      testWidgets(
          'criterion 9: «Qiymət» under the ${below ? 'bottom' : 'top'} fade '
          'takes a tap', (t) async {
        await _open(t,
            size: const Size(320, 568),
            top: 20,
            scale: below ? 2 : 1, // at ×1 the row is higher than the fade
            notes: _noteOf(500),
            status: 'completed');
        final price = find.text('Qiymət');
        final fade = below ? _fadeBottom : _fadeTop;
        final area = t.getRect(_scroll);
        final target = below ? area.bottom - 10 : area.top + 10;
        final shift = t.getCenter(price).dy - target;
        await _scrollTo(t, (p) => p.pixels + shift);
        final at = t.getCenter(price);
        expect(t.getRect(fade).contains(at), isTrue);
        await t.tapAt(at);
        await t.pumpAndSettle();
        expect(find.byType(PriceSheet), findsOneWidget);
      });
    }

    /// A screen on which the card just fits.
    Future<AppointmentsApi> openExact(WidgetTester t, String status) async {
      await _open(t, size: const Size(393, 1400), top: 20, status: status);
      final height = t.getSize(find.byType(BottomSheet)).height;
      await t.pumpWidget(const SizedBox());
      final api = await _open(t,
          size: Size(393, height.ceilToDouble() + 64), top: 20, status: status);
      _expectFades(top: false, bottom: false);
      return api;
    }

    testWidgets('criterion 10: an error leaves less room: the bottom fade',
        (t) async {
      final api = await openExact(t, 'scheduled');
      api.writeOffline = true;
      await t.tap(find.text('Gəlmədi'));
      await t.pumpAndSettle();
      _expectFades(top: false, bottom: true);
    });

    testWidgets('criterion 10: a status with more buttons: the bottom fade',
        (t) async {
      await openExact(t, 'completed');
      await t.tap(find.text('Gözlənilir et'));
      await t.pumpAndSettle();
      expect(find.text('Tamamlandı'), findsOneWidget);
      _expectFades(top: false, bottom: true);
    });
  });

  group('TECH-134 П5 chevron', () {
    // The heights of the scrolling part are the ones before the chevron.
    for (final (size, top, bottom, scale, dark, height) in [
      (const Size(393, 852), 59.0, 34.0, 1.0, false, 603.0),
      (const Size(320, 568), 20.0, 0.0, 2.0, false, 323.0),
      (const Size(320, 568), 20.0, 0.0, 1.0, true, 392.0),
    ]) {
      testWidgets(
          '${size.width.round()}, ×$scale, dark: $dark: in the field under the '
          'scroll until its end; the heights stay', (t) async {
        await _open(t,
            size: size, top: top, scale: scale, notes: _noteOf(500), dark: dark);
        void expectHeights() {
          expect(t.getRect(find.byType(BottomSheet)).top, _gap(top));
          expect(t.getRect(_scroll).bottom, size.height - bottom - 20);
          expect(t.getSize(_scroll).height, height);
        }

        expectHeights();
        expect(
            t.getRect(_chevron),
            Rect.fromLTWH(size.width / 2 - 10, size.height - bottom - 20, 20, 20));
        final tokens = dark ? AppTokens.dark : AppTokens.light;
        expect(t.widget<Icon>(_chevron).color, tokens.textSecondary);

        await _scrollTo(t, (p) => p.maxScrollExtent / 2);
        expect(_chevron, findsOneWidget);
        await _scrollTo(t, (p) => p.maxScrollExtent);
        expect(_chevron, findsNothing);
        expectHeights();
        await _scrollTo(t, (_) => 0);
        expect(_chevron, findsOneWidget);
      });
    }

    testWidgets('everything fits: no chevron', (t) async {
      await _open(t, size: const Size(393, 852), top: 59, notes: 'Badam');
      expect(_chevron, findsNothing);
    });

    testWidgets('takes no taps and is not read aloud', (t) async {
      final semantics = t.ensureSemantics();
      final api = await _open(t,
          size: const Size(320, 568), top: 20, notes: _noteOf(500));
      expect(_chevron, findsOneWidget);
      expect(_chevron.hitTestable(), findsNothing);
      final before = api.fake.requests.length;
      await t.tapAt(t.getCenter(_chevron));
      await t.pumpAndSettle();
      expect(_card, findsOneWidget);
      expect(api.fake.requests, hasLength(before));
      expect(t.widget<Icon>(_chevron).semanticLabel, isNull);
      expect(
          find.semantics.byPredicate((n) =>
              n.label.contains(String.fromCharCode(LucideIcons.chevronDown.codePoint))),
          findsNothing);
      semantics.dispose();
    });

    testWidgets('an error is above it', (t) async {
      final api = await _open(t,
          size: const Size(320, 568), top: 20, scale: 2, notes: _noteOf(500));
      final noShow = find.text('Gəlmədi');
      await t.ensureVisible(noShow);
      await t.pumpAndSettle();
      api.writeOffline = true;
      await t.tap(noShow);
      await t.pumpAndSettle();
      await _scrollTo(t, (_) => 0);
      final error = t.getRect(find.byType(FieldError));
      expect(error.top, t.getRect(_scroll).bottom);
      expect(t.getRect(_chevron), Rect.fromLTWH(150, error.bottom, 20, 20));
      expect(error.bottom, 568 - 20);
    });
  });

  group('TECH-134 «Şərh»', () {
    for (final dark in [false, true]) {
      for (final (what, note) in [('one word', 'Badam'), ('500', _noteOf(500))]) {
        testWidgets('criterion 11, dark: $dark, $what: the text under the label',
            (t) async {
          await _open(t,
              size: const Size(393, 852), top: 59, notes: note, dark: dark);
          final label = find.text('Şərh'), text = find.text(note);
          final tokens = dark ? AppTokens.dark : AppTokens.light;
          for (final (f, color) in [
            (label, tokens.textSecondary),
            (text, tokens.textPrimary),
          ]) {
            final w = t.widget<Text>(f);
            expect(w.style, AppTextStyles.bodyMd().copyWith(color: color));
            expect(w.textAlign, isNull);
          }
          final area = t.getRect(_scroll);
          final l = t.getRect(label), n = t.getRect(text);
          expect(l.left, area.left);
          expect(n.left, area.left);
          expect(n.top - l.bottom, 4);
          if (note.length > 100) {
            // Full width, not a column on the right.
            expect(n.width, greaterThan(area.width * 0.9));
          }
          final row = find.ancestor(of: text, matching: find.byType(Container)).first;
          final r = t.getRect(row);
          expect((r.left, r.right), (area.left, area.right));
          expect(l.top - r.top, 12);
          expect(r.bottom - n.bottom, 13); // 12 and the line
          final box = t.widget<Container>(row).decoration! as BoxDecoration;
          expect((box.border! as Border).bottom.color, tokens.borderDefault);

          // The other rows as before.
          final value = t.widget<Text>(find.text('Manikür'));
          expect(value.textAlign, TextAlign.right);
          expect(value.style,
              AppTextStyles.labelLg().copyWith(color: tokens.textPrimary));
          expect(t.getCenter(find.text('Xidmət')).dy,
              t.getCenter(find.text('Manikür')).dy);
        });
      }
    }

    for (final notes in [null, '']) {
      testWidgets('criterion 12: no row for the note «$notes»', (t) async {
        await _open(t, size: const Size(393, 852), top: 59, notes: notes);
        expect(find.text('Şərh'), findsNothing);
      });
    }
  });
}
