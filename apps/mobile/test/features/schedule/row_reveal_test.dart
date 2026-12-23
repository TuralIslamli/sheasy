// TECH-106 rule 5 (AC7–AC11): the row that a save has changed on «İş qrafiki»
// stands above the message.
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/features/schedule/presentation/days_off_section.dart';
import 'package:sheasy/features/schedule/presentation/working_day_row.dart';

import '../../core/widgets/visual_check.dart';
import '../auth/auth_harness.dart';
import 'schedule_harness.dart';
import 'special_day_harness.dart' show moveHour;

const _height = 700.0;

ScrollPosition _list(WidgetTester t) => t
    .state<ScrollableState>(find
        .descendant(
            of: find.byType(SingleChildScrollView).first,
            matching: find.byType(Scrollable))
        .first)
    .position;

Future<void> _open(WidgetTester t, ScheduleApi api,
    {double? at, double height = _height}) async {
  await pumpSchedule(t, api);
  t.view.physicalSize = Size(390, height);
  t.view.padding = const FakeViewPadding(bottom: 34);
  t.view.viewPadding = const FakeViewPadding(bottom: 34);
  await settle(t, 2);
  final list = _list(t);
  list.jumpTo(at ?? list.maxScrollExtent);
  await settle(t, 2);
}

/// Scrolls to where [f] stands at the lower edge of the list: [cut] of its
/// height is under it.
Future<double> _toEdge(WidgetTester t, Finder f, {double cut = 0.5}) async {
  final list = _list(t);
  final r = t.getRect(f);
  final edge = t.view.physicalSize.height - 34;
  list.jumpTo(list.pixels + r.bottom - r.height * cut - edge);
  await settle(t, 2);
  // Really there, not past the end of the list.
  expect(t.getRect(f).bottom - r.height * cut, moreOrLessEquals(edge));
  return list.pixels;
}

final _button = find.byType(SecondaryButton).last;

/// Adds a day off on 31 December.
Future<void> _add(WidgetTester t) async {
  await tapText(t, 'İstirahət günü əlavə et');
  await t.ensureVisible(gridDay(31).last);
  await t.tap(gridDay(31).last);
  await t.pump();
  await t.tap(find.text('Saxla'));
  await settle(t, 12);
}

void _expectAbove(WidgetTester t, Finder row) {
  final r = t.getRect(row);
  expect(r.top, greaterThanOrEqualTo(56)); // under the app bar
  expect(messageBox(t).top - r.bottom, greaterThanOrEqualTo(8));
}

Finder _day(String text) => find.widgetWithText(DayOffListItem, text);
Finder _weekday(int i) => find.byType(WorkingDayRow).at(i);

ScheduleApi _api({int days = 5}) => ScheduleApi(daysOff: [
      for (var d = 10; d < 10 + days; d++)
        dayOff('d$d', '2026-12-$d', '2026-12-$d'),
    ]);

void main() {
  testWidgets('AC7: a new row at the very bottom', (t) async {
    await _open(t, _api());
    // The button is at the lower edge, the end of the list under it.
    final list = _list(t);
    final before = await _toEdge(t, _button, cut: 0);
    await _add(t);
    expect(list.pixels, greaterThan(before));
    _expectAbove(t, _day('31 dekabr'));
    expect(messageBox(t).bottom, _height - 34 - 24);
    await drain(t);
  });

  testWidgets('AC7: a new row above the screen comes down', (t) async {
    await _open(t, _api(days: 15)..daysOff.removeAt(0));
    await tapText(t, 'İstirahət günü əlavə et'); // today, 6 December
    await t.tap(find.text('Saxla'));
    await settle(t, 12);
    _expectAbove(t, _day('6 dekabr'));
    await drain(t);
  });

  for (final reduce in [false, true]) {
    testWidgets('AC7: a changed row${reduce ? ', at once' : ''}: only the label',
        (t) async {
      if (reduce) {
        t.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      }
      final api = _api();
      await _open(t, api);
      final list = _list(t);
      final row = _day('12 dekabr');
      final before = await _toEdge(t, row);
      await t.tapAt(t.getRect(row).topCenter + const Offset(0, 4));
      await settle(t);
      await t.enterText(find.byType(TextField), 'Yeni il');
      final gate = api.daysOffGate = Completer();
      await t.tap(find.text('Saxla'));
      await settle(t, 12);
      expect(list.pixels, before);
      gate.complete((200, {'items': api.daysOff}));
      final seen = <double>{};
      for (var i = 0; i < 40; i++) {
        await t.pump(const Duration(milliseconds: 16));
        seen.add(list.pixels);
      }
      expect(seen.length, reduce ? lessThanOrEqualTo(2) : greaterThan(5));
      expect(list.pixels, greaterThan(before));
      _expectAbove(t, row);
      await drain(t);
    });
  }

  testWidgets('rule 5: a special day', (t) async {
    final api = ScheduleApi(daysOff: _api().daysOff, specialDays: [
      specialDay('2026-12-24'),
    ]);
    await _open(t, api);
    final list = _list(t);
    final row = find.byType(SpecialDayListItem);
    final before = await _toEdge(t, row);
    await t.tapAt(t.getRect(row).topCenter + const Offset(0, 4));
    await settle(t);
    await moveHour(t, 'Bitmə', 1);
    await t.tap(find.widgetWithText(FilledButton, 'Saxla').last);
    await settle(t, 14);
    expect(api.writes, ['PUT /v1/me/special-days/2026-12-24']);
    expect(list.pixels, greaterThan(before));
    _expectAbove(t, row);
    await drain(t);
  });

  testWidgets('AC8: the row is in view → the list stays', (t) async {
    await _open(t, _api());
    final list = _list(t);
    final before = list.pixels;
    expect(before, greaterThan(0));
    await _add(t);
    _expectAbove(t, _day('31 dekabr'));
    expect(list.pixels, before);
    await drain(t);
  });

  testWidgets('AC9: the master scrolls before the list is read → nothing jumps',
      (t) async {
    final api = _api();
    await _open(t, api);
    final list = _list(t);
    final start = await _toEdge(t, _button, cut: 0);
    final gate = api.daysOffGate = Completer();
    await _add(t);
    await t.drag(find.byType(SingleChildScrollView).first, const Offset(0, 150));
    await settle(t);
    final before = list.pixels;
    expect(before, lessThan(start - 100));
    gate.complete((200, {'items': api.daysOff}));
    await settle(t);
    expect(_day('31 dekabr'), findsOneWidget);
    expect(list.pixels, before);
    await drain(t);
  });

  testWidgets('AC9: the master scrolls while the list moves → the finger wins',
      (t) async {
    final api = _api();
    await _open(t, api);
    final list = _list(t);
    final gate = api.daysOffGate = Completer();
    await _add(t);
    list.jumpTo(0);
    gate.complete((200, {'items': api.daysOff}));
    for (var i = 0; i < 20 && list.pixels == 0; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(list.pixels, greaterThan(0));
    final g = await t.startGesture(const Offset(195, 300));
    await g.moveBy(const Offset(0, 20));
    final held = list.pixels;
    await settle(t, 5);
    expect(list.pixels, held);
    await g.up();
    await drain(t);
  });

  testWidgets('AC10: saved, the list is not read → its error, no scroll',
      (t) async {
    final api = _api();
    await _open(t, api);
    final before = await _toEdge(t, _button, cut: 0);
    api.daysOffStatus = 500;
    await _add(t);
    expect(api.writes, ['POST /v1/me/days-off']);
    expect(find.widgetWithText(StateMessage, 'Xəta baş verdi. Yenidən cəhd edin'),
        findsOneWidget);
    // The error is shorter than the list: it may end earlier.
    expect(_list(t).pixels, min(before, _list(t).maxScrollExtent));
    await drain(t);
  });

  for (final (name, row, save) in [
    (
      'a weekday',
      _weekday(6),
      (WidgetTester t) async {
        await t.tap(find.byType(Switch));
        await settle(t, 4);
      }
    ),
    (
      '«Ümumi fasilə»',
      find.ancestor(of: find.text('Ümumi fasilə'), matching: find.byType(InkWell)),
      (WidgetTester t) => moveHour(t, 'Bitmə', 1)
    ),
  ]) {
    testWidgets('AC11: $name', (t) async {
      final api = _api();
      await _open(t, api, at: 0, height: 480);
      final list = _list(t);
      final before = await _toEdge(t, row);
      await t.tapAt(t.getRect(row).topCenter + const Offset(0, 4));
      await settle(t);
      await save(t);
      await t.tap(find.widgetWithText(FilledButton, 'Saxla').last);
      await settle(t, 12);
      expect(api.writes, ['PUT /v1/me/working-hours']);
      expect(list.pixels, greaterThan(before));
      _expectAbove(t, row);
      await drain(t);
    });
  }

  testWidgets('closed without a save → the list stays', (t) async {
    await _open(t, _api(), at: 0, height: 480);
    final list = _list(t);
    final before = await _toEdge(t, _weekday(6));
    await t.tapAt(t.getRect(_weekday(6)).topCenter + const Offset(0, 4));
    await settle(t);
    await t.tap(find.byTooltip('Bağla').last);
    await settle(t);
    expect(list.pixels, before);
    await drain(t);
  });
}
