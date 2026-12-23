// TECH-134: the appointment card fits the screen and closes by a drag at any
// length of the note and any text size (audit 2: B-1, B-9, B-9b, B-9c).
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';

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

Future<void> _open(WidgetTester t,
    {required Size size, required double top, double scale = 1, String? notes}) async {
  final range = DateRange(DateTime(2026, 6, 1), DateTime(2026, 6, 7));
  useTextScale(t, scale);
  await loadInter(t);
  await pumpScreen(t,
      api: AppointmentsApi([
        appt(
            id: 'a1',
            startsAt: '2026-06-05T06:00:00Z',
            endsAt: '2026-06-05T07:00:00Z',
            source: 'online',
            bookedName: 'Aysel',
            notes: notes),
      ]),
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
}

/// The card is under the status bar and 56 from the top; the name is above
/// the scrolling part; everything can be scrolled to.
Future<void> _expectFits(WidgetTester t, double top) async {
  expect(t.takeException(), isNull);
  expect(t.getRect(find.byType(BottomSheet)).top,
      greaterThanOrEqualTo(max(56, top)));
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

  testWidgets('a tap above the card closes it', (t) async {
    await _open(t,
        size: const Size(320, 568), top: 20, scale: 2, notes: _noteOf(500));
    await t.tapAt(const Offset(160, 40)); // below the status bar
    await t.pumpAndSettle();
    expect(_card, findsNothing);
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
}
