// TECH-164, TECH-172, QA: the calendar card point by point, on the widths and
// text sizes of real phones and in months of four and six rows.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_cell.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/widgets/visual_check.dart';
import 'appointments_harness.dart';

final _done = <String>[];
int _finger = 0;

/// A touch without a frame.
String? _tap(WidgetTester t, Offset at) {
  _done.clear();
  final finger = TestPointer(++_finger);
  t.binding
    ..handlePointerEvent(finger.down(at))
    ..handlePointerEvent(finger.up());
  expect(_done.length, lessThanOrEqualTo(1), reason: '$at');
  return _done.firstOrNull;
}

final _card = find.byType(CalendarCard);

Finder _cell(DateTime day) => find
    .byWidgetPredicate((w) => w is DayCell && w.day == day)
    .hitTestable();
final _circleBox = find.byWidgetPredicate((w) =>
    w is Container &&
    w.constraints == BoxConstraints.tight(const Size.square(40)));

Future<void> _pump(WidgetTester t,
    {required DateTime month,
    required bool isMonth,
    required DateTime selected,
    DateTime? today,
    bool Function(DateTime)? isDayOff,
    bool Function(DateTime)? isFailed,
    Map<DateTime, int> dots = const {},
    Map<DateTime, int> newCounts = const {},
    double width = 393,
    double scale = 1,
    bool dark = false,
    String lang = 'az'}) async {
  useTextScale(t, scale);
  await pumpScreen(t,
      api: AppointmentsApi([]),
      size: Size(width, 900),
      dark: dark,
      locale: Locale(lang),
      home: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: CalendarCard(
          isMonthView: isMonth,
          selectedDay: selected,
          today: today ?? DateTime(2026, 12, 23),
          visibleMonth: month,
          dotCounts: dots,
          newCounts: newCounts,
          isDayOff: isDayOff,
          isFailed: isFailed,
          onSelectDay: (d) => _done.add('${d.month}-${d.day}'),
          onToggleView: () => _done.add('toggle'),
          onPrevMonth: () => _done.add('prev'),
          onNextMonth: () => _done.add('next'),
        ),
      ));
  await loadInter(t);
}

void main() {
  setUpAll(initBakuTime);

  // Every point of the card, against what the two rules say.
  for (final width in [320.0, 360.0, 375.0, 430.0]) {
    for (final scale in [.8, 1.0, 1.5, 2.0]) {
      testWidgets('every point does one thing, the right one, ${width.toInt()} '
          '× $scale', (t) async {
        for (final (lang, dark) in [('az', false), ('ru', true), ('en', false)]) {
          for (final (month, isMonth, legend) in [
            (DateTime(2026, 12), false, true), // a week
            (DateTime(2027, 2), true, true), // four rows
            (DateTime(2026, 12), true, false), // five
            (DateTime(2026, 8), true, true), // six, the first with two days
          ]) {
            final selected = DateTime(month.year, month.month, 22);
            await _pump(t,
                month: month,
                isMonth: isMonth,
                selected: selected,
                isDayOff: legend ? (d) => d.day.isEven : null,
                newCounts: {selected: 3},
                width: width,
                scale: scale,
                dark: dark,
                lang: lang);
            final what = '$lang $month month: $isMonth';
            expect(t.takeException(), isNull, reason: what);

            final border = dark ? 0.0 : 1.0;
            final card = t.getRect(_card);
            final inside = card.deflate(border), inner = inside.deflate(16);
            final cell = inner.width / 7;
            final monday = isMonth
                ? DateTime(month.year, month.month, 2 - month.weekday)
                : DateTime(selected.year, selected.month,
                    selected.day - selected.weekday + 1);
            final rows = isMonth
                ? ((month.weekday - 1 +
                            DateTime(month.year, month.month + 1, 0).day) /
                        7)
                    .ceil()
                : 1;
            final grid =
                t.getRect(find.descendant(of: _cell(selected), matching: _circleBox)).top -
                    44 * (isMonth ? (month.weekday - 1 + 21) ~/ 7 : 0);
            final last = grid + 44 * rows - 4;
            final legendBox = find.byWidgetPredicate(
                (w) => '${w.runtimeType}' == '_MonthLegend');
            final hasLegend = isMonth && legend;
            final toggle =
                hasLegend ? t.getRect(legendBox).bottom : last;
            final arrow =
                isMonth ? t.getCenter(find.byIcon(LucideIcons.chevronLeft)).dy : 0;

            String? expected(Offset p) {
              if (p.dy >= toggle) {
                return p.dx > inner.left && p.dx < inner.right ? 'toggle' : null;
              }
              if (p.dy >= grid - 8 && p.dy < last) {
                if (p.dx <= inner.left || p.dx >= inner.right) return null;
                final row = max(0, (p.dy - (grid - 4)) ~/ 44);
                final col = (p.dx - inner.left) ~/ cell;
                final day = DateTime(
                    monday.year, monday.month, monday.day + row * 7 + col);
                if (isMonth && day.month != month.month) return null;
                return '${day.month}-${day.day}';
              }
              if (isMonth &&
                  p.dy > arrow - 29 &&
                  p.dy < arrow + 25) {
                if (p.dx < inside.left + 50) return 'prev';
                if (p.dx > inside.right - 50) return 'next';
              }
              return null;
            }

            // 1 inside every border between zones, and a net of 7 × 3.
            final xs = {
              for (var x = inside.left + .5; x < inside.right; x += 7) x,
              for (var i = 0; i <= 7; i++) ...[
                inner.left + cell * i - .4,
                inner.left + cell * i + .4
              ],
              inside.left + 49, inside.left + 51,
              inside.right - 49, inside.right - 51,
            };
            final ys = {
              for (var y = inside.top + .5; y < inside.bottom; y += 3) y,
              for (final y in [
                grid - 8, toggle, last,
                for (var r = 1; r < rows; r++) grid - 4 + 44 * r,
              ]) ...[y - .4, y + .4],
              inside.bottom - .4,
            };
            for (final y in ys) {
              for (final x in xs) {
                final p = Offset(x, y);
                expect(_tap(t, p), expected(p),
                    reason: '$what $p grid $grid last $last toggle $toggle '
                        'inner $inner');
              }
            }
          }
        }
      });
    }
  }

  // TECH-172 rule 1.7: the order of reading.
  for (final lang in ['az', 'ru', 'en']) {
    testWidgets('the screen reader goes: the month, the days in order, the '
        'toggle, $lang', (t) async {
      final semantics = t.ensureSemantics();
      final l = lookupAppLocalizations(Locale(lang));
      for (final isMonth in [false, true]) {
        for (final scale in [1.0, 2.0]) {
          final month = DateTime(2026, 12);
          await _pump(t,
              month: month,
              isMonth: isMonth,
              selected: DateTime(2026, 12, 22),
              isDayOff: (d) => d.day == 24,
              lang: lang,
              scale: scale);
          final read = [
            for (final n in t.semantics.simulatedAccessibilityTraversal())
              n.label
          ];
          final labels = CalendarLabels(l);
          expect(read.toSet(), hasLength(read.length));
          final days = [
            for (var d = isMonth ? 1 : 21; d <= (isMonth ? 31 : 27); d++)
              read.indexWhere((s) => s.startsWith('$d '))
          ];
          expect(days, everyElement(isNonNegative), reason: '$read');
          expect(days, [for (var i = 0; i < days.length; i++) days.first + i],
              reason: '$read');
          final title = read.indexOf(labels.monthYear(month));
          expect(title, inInclusiveRange(0, days.first - 1));
          if (isMonth) {
            expect(read.indexOf(l.a11y_prev_month), title - 1);
            expect(read.indexOf(l.a11y_next_month), title + 1);
          }
          expect(read.last, isMonth ? l.cal_collapse : l.cal_show_month);
        }
      }
      semantics.dispose();
    });
  }

  // TECH-172 rule 3, all the states of one day at once.
  for (final dark in [false, true]) {
    for (final isMonth in [false, true]) {
      testWidgets('a Sunday off, not loaded, today; then selected too, dark: '
          '$dark, month: $isMonth', (t) async {
        final semantics = t.ensureSemantics();
        final tokens = dark ? AppTokens.dark : AppTokens.light;
        final sunday = DateTime(2026, 12, 27);
        for (final width in [320.0, 430.0]) {
          for (final scale in [.8, 1.0, 1.5, 2.0]) {
            for (final selected in [false, true]) {
              await _pump(t,
                  month: DateTime(2026, 12),
                  isMonth: isMonth,
                  selected: selected ? sunday : DateTime(2026, 12, 22),
                  today: sunday,
                  isDayOff: (d) => d == sunday,
                  isFailed: (d) => d == sunday,
                  dark: dark,
                  width: width,
                  scale: scale);
              final cell = _cell(sunday);
              final number = textColor(
                  t, find.descendant(of: cell, matching: find.text('27')));
              final circle = t
                  .widget<Container>(
                      find.descendant(of: cell, matching: _circleBox))
                  .decoration! as BoxDecoration;
              final stripes = [
                for (final p in t.widgetList<CustomPaint>(
                    find.descendant(of: cell, matching: find.byType(CustomPaint))))
                  if (p.painter case final DayOffHatchPainter h) h.color
              ];
              if (selected) {
                expect(number, const Color(0xFFFFFFFF));
                expect(stripes, isEmpty);
                expect(circle.border, isNull);
                expect(contrast(number, circle.color!, tokens.bgSurface),
                    greaterThanOrEqualTo(4.5));
              } else {
                expect(number, tokens.textPrimary);
                expect(stripes, [tokens.borderStrong]);
                expect(circle.color, isNull);
                expect(circle.border!.top.width, 1.5);
                for (final under in [stripes.single, tokens.bgSurface]) {
                  expect(contrast(number, under, tokens.bgSurface),
                      greaterThanOrEqualTo(4.5));
                }
              }
              final node = t.getSemantics(cell);
              expect(node, containsSemantics(
                  isButton: true, hasSelectedState: true, isSelected: selected));
              final l = lookupAppLocalizations(const Locale('az'));
              expect(node.label, contains(l.cal_error_title));
              expect(node.label, contains('İstirahət'));
              expect(node.label, contains('Bu gün'));
              expect(_tap(t, t.getCenter(cell)), '12-27');
              expect(t.takeException(), isNull);
            }
          }
        }
        semantics.dispose();
      });
    }
  }
}
