// TECH-172 rule 3: the number and the dots of a day off over its stripes.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_cell.dart';

import '../../core/widgets/visual_check.dart';
import 'appointments_harness.dart';

DateTime _d(int day) => DateTime(2026, 12, day);
Finder _cell(int day) =>
    find.byWidgetPredicate((w) => w is DayCell && w.day == _d(day)).hitTestable();
Color _number(WidgetTester t, int day) =>
    textColor(t, find.descendant(of: _cell(day), matching: find.text('$day')));
BoxDecoration _circle(WidgetTester t, int day) => t
    .widget<Container>(find.descendant(
        of: _cell(day),
        matching: find.byWidgetPredicate((w) =>
            w is Container &&
            w.constraints == BoxConstraints.tight(const Size.square(40)))))
    .decoration! as BoxDecoration;

List<Color> _dots(WidgetTester t, int day) => [
      for (final w in t.widgetList<Container>(find.descendant(
          of: _cell(day), matching: find.byType(Container))))
        if (w.constraints == BoxConstraints.tight(const Size.square(4)))
          (w.decoration! as BoxDecoration).color!
    ];

/// The colours of the stripes inside [where].
List<Color> _stripes(WidgetTester t, Finder where) => [
      for (final p in t.widgetList<CustomPaint>(
          find.descendant(of: where, matching: find.byType(CustomPaint))))
        if (p.painter case final DayOffHatchPainter h) h.color
    ];

/// Days off: 14–27 without the 25th. Not loaded: 24, 26, 27, so without dots.
/// Selected 22, today [today].
Future<void> _pump(WidgetTester t,
    {required bool month, required bool dark, int today = 23}) async {
  await pumpScreen(t,
      api: AppointmentsApi([]),
      size: const Size(393, 900),
      dark: dark,
      home: SingleChildScrollView(
        child: CalendarCard(
          isMonthView: month,
          selectedDay: _d(22),
          today: _d(today),
          visibleMonth: _d(1),
          dotCounts: {
            for (final d in [8, 12, 14, 19, 22]) _d(d): 1,
            for (final d in [9, 13, 15, 20, 21, 23, 25]) _d(d): 3,
          },
          isDayOff: (d) => d.day >= 14 && d.day <= 27 && d.day != 25,
          isFailed: (d) => const {24, 26, 27}.contains(d.day),
          onSelectDay: (_) {},
          onToggleView: () {},
          onPrevMonth: () {},
          onNextMonth: () {},
        ),
      ));
  await loadInter(t);
}

void main() {
  setUpAll(initBakuTime);

  for (final dark in [false, true]) {
    final tokens = dark ? AppTokens.dark : AppTokens.light;
    final surface = tokens.bgSurface;
    final primary = Color(dark ? 0xFFF3F4F6 : 0xFF111827);
    final accent = Color(dark ? 0xFF51A2FF : 0xFF1A56DB);
    final stripe = Color(dark ? 0xFF364153 : 0xFFD1D5DB);
    for (final month in [false, true]) {
      final what = 'dark: $dark, month: $month';
      final weekendOff = month ? [19, 20] : <int>[];
      final loaded = [21, 23, if (month) ...[14, 15, ...weekendOff]];

      void expectReadable(WidgetTester t, int day) {
        final color = _number(t, day);
        final lines = _stripes(t, _cell(day)).single;
        for (final under in [lines, surface]) {
          expect(contrast(color, under, surface), greaterThanOrEqualTo(4.5),
              reason: '$day');
        }
        expect(color, primary, reason: '$day');
        expect(lines, stripe);
        expect(_circle(t, day).color, isNull, reason: 'no plate');
      }

      testWidgets('172-AC16, AC17: the number over the stripes, $what',
          (t) async {
        // Loaded and not loaded weekday (24), Saturday (26) and Sunday (27).
        for (final today in [23, 24, 26]) {
          await _pump(t, month: month, dark: dark, today: today);
          for (final day in [...loaded, 24, 26, 27]) {
            expectReadable(t, day);
          }
          expect(_circle(t, today).border, isNotNull);
        }
      });

      testWidgets('172-AC16: a loaded Saturday off, $what', (t) async {
        await pumpScreen(t,
            api: AppointmentsApi([]),
            size: const Size(393, 900),
            dark: dark,
            home: SingleChildScrollView(
              child: CalendarCard(
                isMonthView: month,
                selectedDay: _d(22),
                today: _d(23),
                visibleMonth: _d(1),
                dotCounts: {_d(26): 1, _d(27): 3},
                isDayOff: (_) => true,
                onSelectDay: (_) {},
                onToggleView: () {},
                onPrevMonth: () {},
                onNextMonth: () {},
              ),
            ));
        expectReadable(t, 26);
        expect(_dots(t, 26), [accent]);
        expect(_dots(t, 27), List.filled(3, accent));
      });

      testWidgets('172-AC20, AC17: the dots over the stripes, $what',
          (t) async {
        for (final today in [23, 21]) {
          await _pump(t, month: month, dark: dark, today: today);
          for (final (day, count) in [
            (21, 3),
            (23, 3),
            if (month) ...[(14, 1), (15, 3), (19, 1), (20, 3)],
          ]) {
            final dots = _dots(t, day);
            expect(dots, List.filled(count, accent), reason: '$day');
            for (final under in [_stripes(t, _cell(day)).single, surface]) {
              expect(contrast(dots.first, under, surface),
                  greaterThanOrEqualTo(3));
            }
          }
        }
      });

      testWidgets('172-AC17: a selected day off and the legend, $what',
          (t) async {
        await _pump(t, month: month, dark: dark);
        expect(_stripes(t, _cell(22)), isEmpty);
        expect(_number(t, 22), const Color(0xFFFFFFFF));
        expect(_circle(t, 22).color, const Color(0xFF155DFC));
        expect(_dots(t, 22), [const Color(0xCCFFFFFF)]);
        if (month) {
          expect(
              _stripes(
                  t,
                  find.byWidgetPredicate(
                      (w) => '${w.runtimeType}' == '_MonthLegend')),
              [stripe]);
        }
      });

      testWidgets('172-AC18: without stripes as before, $what', (t) async {
        await _pump(t, month: month, dark: dark);
        for (final (day, count) in [
          (25, 3),
          if (month) ...[(8, 1), (9, 3), (12, 1), (13, 3)],
        ]) {
          expect(_stripes(t, _cell(day)), isEmpty);
          expect(_number(t, day),
              _d(day).weekday >= 6 ? tokens.statusError : primary);
          expect(_dots(t, day), List.filled(count, const Color(0xFF2B7FFF)));
        }
      });
    }
  }
}
