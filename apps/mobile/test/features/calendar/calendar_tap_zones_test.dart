// TECH-164, TECH-172 rule 1: where the calendar card can be tapped, and that
// what is drawn stays where it was.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_cell.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/widgets/visual_check.dart';
import 'appointments_harness.dart';

enum _View { week, month, monthWithLegend }

final _card = find.byType(CalendarCard);
Finder _private(String type) =>
    find.byWidgetPredicate((w) => '${w.runtimeType}' == type);
final _legend = _private('_MonthLegend');
final _weekdays = _private('_WeekdayRow');

DateTime _d(int day) => DateTime(2026, 12, day);
Finder _cell(int day) =>
    find.byWidgetPredicate((w) => w is DayCell && w.day == _d(day)).hitTestable();

/// The drawn 40 × 40 of a day (narrower at 320); its zone is larger.
Rect _circle(WidgetTester t, int day) => t.getRect(find.descendant(
    of: _cell(day),
    matching: find.byWidgetPredicate((w) =>
        w is Container && w.constraints == BoxConstraints.tight(const Size.square(40)))));

/// What the last tap has done.
final _done = <String>[];

/// A real touch. A tap is told apart from a scroll at its end, without a frame.
String? _tap(WidgetTester t, Offset at) {
  _done.clear();
  final finger = TestPointer(++_fingers);
  t.binding
    ..handlePointerEvent(finger.down(at))
    ..handlePointerEvent(finger.up());
  expect(_done.length, lessThanOrEqualTo(1));
  return _done.firstOrNull;
}

int _fingers = 0;

/// The part of the screen around [from] where a tap does the same as there.
Rect _zone(WidgetTester t, Offset from) {
  final what = _tap(t, from);
  expect(what, isNotNull, reason: '$from');
  double reach(Offset step) {
    bool same(double n) => _tap(t, from + step * n) == what;
    var n = 1.0;
    while (same(n)) {
      n++;
    }
    var (a, b) = (n - 1, n);
    while (b - a > .01) {
      final mid = (a + b) / 2;
      same(mid) ? a = mid : b = mid;
    }
    return a;
  }

  return Rect.fromLTRB(
      from.dx - reach(const Offset(-1, 0)),
      from.dy - reach(const Offset(0, -1)),
      from.dx + reach(const Offset(1, 0)),
      from.dy + reach(const Offset(0, 1)));
}

Rect _semanticsRect(SemanticsNode node) {
  var r = node.rect;
  for (SemanticsNode? n = node; n != null; n = n.parent) {
    if (n.transform case final m?) r = MatrixUtils.transformRect(m, r);
  }
  return r;
}

Matcher _rect(Rect r, [double epsilon = .1]) =>
    rectMoreOrLessEquals(r, epsilon: epsilon);

/// The card on [selected], 20 from both sides as in «Təqvim». Dots and numbers
/// of new bookings in the first and in the last row.
Future<void> _pump(WidgetTester t, _View view,
    {double width = 393,
    double scale = 1,
    bool dark = false,
    String lang = 'az',
    int selected = 22}) async {
  useTextScale(t, scale);
  await pumpScreen(t,
      api: AppointmentsApi([]),
      size: Size(width, 900),
      dark: dark,
      locale: Locale(lang),
      home: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: CalendarCard(
          isMonthView: view != _View.week,
          selectedDay: _d(selected),
          today: _d(23),
          visibleMonth: _d(1),
          dotCounts: {_d(1): 2, _d(22): 3, _d(24): 1, _d(31): 3},
          newCounts: {_d(1): 1, _d(22): 2, _d(24): 12, _d(31): 9},
          isDayOff: view == _View.month ? null : (_) => false,
          onSelectDay: (d) => _done.add('${d.day}'),
          onToggleView: () => _done.add('toggle'),
          onPrevMonth: () => _done.add('prev'),
          onNextMonth: () => _done.add('next'),
        ),
      ));
  await loadInter(t);
}

/// December 2026 starts on Tuesday and has five rows; the week is 21–27.
Iterable<int> _days(_View view) =>
    [for (var d = view == _View.week ? 21 : 1; d <= (view == _View.week ? 27 : 31); d++) d];
int _row(_View view, int day) => view == _View.week ? 0 : day ~/ 7;

/// Where the zone of the toggle starts: under the last row or the legend.
double _end(WidgetTester t, _View view) => view == _View.monthWithLegend
    ? t.getRect(_legend).bottom
    : _circle(t, _days(view).last).bottom;

/// The card without its border, which only the light one has.
Rect _inside(WidgetTester t, bool dark) =>
    t.getRect(_card).deflate(dark ? 0 : 1);

void main() {
  setUpAll(initBakuTime);

  void sizes(String name, Future<void> Function(WidgetTester t, double width, double scale, bool dark) body) {
    for (final width in [393.0, 375.0, 320.0]) {
      for (final scale in [1.0, 2.0]) {
        for (final dark in [false, true]) {
          testWidgets('$name, ${width.toInt()} × $scale, dark: $dark',
              (t) => body(t, width, scale, dark));
        }
      }
    }
  }

  sizes('172-AC1: no dead strip between the rows', (t, width, scale, dark) async {
    for (final view in [_View.month, _View.monthWithLegend]) {
      await _pump(t, view, width: width, scale: scale, dark: dark);
      for (var d = 1; d + 7 <= 31; d++) {
        final c = _circle(t, d).bottomCenter;
        expect(_tap(t, c - const Offset(0, 1)), '$d');
        expect(_tap(t, c + const Offset(0, 1)), '${d + 7}');
        expect(_tap(t, c + const Offset(0, 3)), '${d + 7}');
      }
      // The empty places before the 1st and after the 31st, with the 4 above.
      for (final (x, row) in [(7, 1), (25, 29), (26, 29), (27, 29)]) {
        final c = Offset(_circle(t, x).center.dx, _circle(t, row).center.dy);
        expect(_tap(t, c), isNull);
        expect(_tap(t, c - const Offset(0, 22)), isNull);
      }
    }
  });

  sizes('172-AC2: the 8 above the first row', (t, width, scale, dark) async {
    for (final view in _View.values) {
      await _pump(t, view, width: width, scale: scale, dark: dark);
      for (final d in _days(view).where((d) => _row(view, d) == 0)) {
        expect(_tap(t, _circle(t, d).topCenter - const Offset(0, 7)), '$d');
      }
    }
  });

  sizes('172-AC3: the height of the zone of a day', (t, width, scale, dark) async {
    for (final view in _View.values) {
      await _pump(t, view, width: width, scale: scale, dark: dark);
      for (final d in _days(view)) {
        final zone = _zone(t, _circle(t, d).center);
        expect(zone.height, closeTo(_row(view, d) == 0 ? 48 : 44, .5),
            reason: '$view $d');
        expect(zone.bottom, closeTo(_circle(t, d).bottom, .1));
      }
    }
  });

  for (final (width, light, darkWidth) in [
    (393.0, 45.6, 45.9),
    (375.0, 43.0, 43.3), // under 44: D-341, D-344
    (320.0, 35.1, 35.4),
  ]) {
    for (final dark in [false, true]) {
      testWidgets('172-AC4, AC5: a zone is as wide as the cell, '
          '${width.toInt()}, dark: $dark', (t) async {
        final wide = dark ? darkWidth : light;
        for (final view in _View.values) {
          await _pump(t, view, width: width, dark: dark);
          final inner = _inside(t, dark).deflate(16);
          final cell = inner.width / 7;
          expect(cell, closeTo(wide, .06));
          for (final d in _days(view)) {
            final c = _circle(t, d).center;
            final zone = _zone(t, c);
            final left = inner.left + cell * (_d(d).weekday - 1);
            expect(zone.width, closeTo(wide, .5));
            expect(zone.left, closeTo(left, .1));
            expect(zone.right, closeTo(left + cell, .1));
            if (_d(d).weekday < 7 && _days(view).contains(d + 1)) {
              expect(_tap(t, Offset(left + cell - 1, c.dy)), '$d');
              expect(_tap(t, Offset(left + cell + 1, c.dy)), '${d + 1}');
            }
          }
        }
      });
    }
  }

  sizes('172-AC6: the last row, the toggle and the arrows meet',
      (t, width, scale, dark) async {
    for (final view in _View.values) {
      await _pump(t, view, width: width, scale: scale, dark: dark);
      final last = _days(view).last;
      for (final d in _days(view).where((d) => _row(view, d) == _row(view, last))) {
        final c = _circle(t, d).bottomCenter;
        expect(_tap(t, c - const Offset(0, 1)), '$d');
        expect(_tap(t, c + const Offset(0, 1)),
            view == _View.monthWithLegend ? isNull : 'toggle');
      }
      if (view == _View.week) continue;
      for (final (icon, name) in [
        (LucideIcons.chevronLeft, 'prev'),
        (LucideIcons.chevronRight, 'next'),
      ]) {
        final c = t.getCenter(find.byIcon(icon));
        expect(_tap(t, Offset(c.dx, _zone(t, c).bottom - .5)), name);
      }
    }
  });

  for (final lang in ['az', 'ru', 'en']) {
    for (final scale in [1.0, 1.5, 2.0]) {
      /// All widths, both themes and all views.
      void all(String name, Future<void> Function(WidgetTester t, _View view, bool dark) body) =>
          testWidgets('$name, $lang × $scale', (t) async {
            for (final width in [320.0, 375.0, 393.0]) {
              for (final dark in [false, true]) {
                for (final view in _View.values) {
                  await _pump(t, view,
                      width: width, scale: scale, dark: dark, lang: lang);
                  await body(t, view, dark);
                  expect(t.takeException(), isNull);
                }
              }
            }
          });

      all('164-AC1: the zone of the toggle', (t, view, dark) async {
        final inside = _inside(t, dark);
        final (top, x) = (_end(t, view), inside.center.dx);
        expect(_tap(t, Offset(x, top + 1)), 'toggle');
        expect(_tap(t, Offset(x, inside.bottom - 1)), 'toggle');
        final zone = _zone(t, t.getCenter(find.byIcon(view == _View.week
            ? LucideIcons.chevronDown
            : LucideIcons.chevronUp)));
        expect(zone.height, closeTo(29 + 16 * scale, 1));
        expect(zone.left, lessThanOrEqualTo(inside.left + 16.1));
        expect(zone.right, greaterThanOrEqualTo(inside.right - 16.1));
      });

      all('164-AC2: the zones of the arrows', (t, view, dark) async {
        if (view == _View.week) return;
        for (final (icon, name, out) in [
          (LucideIcons.chevronLeft, 'prev', -1),
          (LucideIcons.chevronRight, 'next', 1),
        ]) {
          final c = t.getCenter(find.byIcon(icon));
          for (final by in [
            const Offset(0, -21),
            const Offset(0, 21),
            Offset(21.0 * out, 0),
            Offset(-20.0 * out, 0),
          ]) {
            expect(_tap(t, c + by), name, reason: '$by');
          }
          final zone = _zone(t, c);
          expect(zone.width, inInclusiveRange(44, 50.1));
          expect(zone.height, inInclusiveRange(44, 54.1));
        }
      });

      all('164-AC3, 172-AC7: everything is drawn where it was',
          (t, view, dark) async {
        final l = lookupAppLocalizations(Locale(lang));
        final inside = _inside(t, dark), inner = inside.deflate(16);
        final month = view != _View.week;
        final name = find.text(CalendarLabels(l).monthYear(_d(1)));
        final title = t.getRect(name);
        final header = month ? max(26.0, title.height) : title.height;
        final middle = inner.top + header / 2;
        expect(title.center.dy, closeTo(middle, .1));
        if (month) {
          expect(title.center.dx, closeTo(inner.center.dx, .1));
          expect(t.getRect(find.byIcon(LucideIcons.chevronLeft)),
              _rect(Rect.fromLTWH(inner.left + 4, middle - 9, 18, 18)));
          expect(t.getRect(find.byIcon(LucideIcons.chevronRight)),
              _rect(Rect.fromLTWH(inner.right - 22, middle - 9, 18, 18)));
          // The room of 26 around an icon and 8.
          expect(title.left, greaterThanOrEqualTo(inner.left + 34 - .01));
        } else {
          expect(title.left, closeTo(inner.left, .1));
        }
        final week = t.getRect(_weekdays);
        expect((week.left, week.right), (inner.left, inner.right));
        expect(week.top, closeTo(inner.top + header + 12, .1));

        final cell = inner.width / 7;
        for (final d in _days(view)) {
          final left = inner.left + cell * (_d(d).weekday - 1);
          final top = week.bottom + 8 + 44 * _row(view, d);
          final wide = min(40.0, cell);
          expect(_circle(t, d),
              _rect(Rect.fromLTWH(left + (cell - wide) / 2, top, wide, 40)));
          final mark =
              find.descendant(of: _cell(d), matching: find.byType(NewBookingsMark));
          expect(mark, findsNWidgets(const {1, 22, 24, 31}.contains(d) ? 1 : 0));
          if (mark.evaluate().isEmpty) continue;
          expect(t.getRect(mark).topRight,
              offsetMoreOrLessEquals(Offset(left + cell, top - 6), epsilon: .1));
        }

        if (view == _View.monthWithLegend) {
          expect(t.getRect(_legend).top, closeTo(_circle(t, 31).bottom, .1));
        }
        final label =
            t.getRect(find.text(month ? l.cal_collapse : l.cal_show_month));
        final icon = t.getRect(find.byIcon(
            month ? LucideIcons.chevronUp : LucideIcons.chevronDown));
        expect(label.top, closeTo(_end(t, view) + 12, .1));
        expect(icon.size, const Size.square(13));
        expect(icon.center.dy, closeTo(label.center.dy, .1));
        expect(label.left - icon.right, closeTo(6, .1));
        expect((icon.left + label.right) / 2, closeTo(inner.center.dx, .1));
        expect(inside.bottom, closeTo(label.bottom + 16, .1));
        if (scale == 1 && lang == 'az' && !dark && inside.width == 351) {
          final height = t.getSize(_card).height;
          if (view == _View.week) expect(height, 160);
          if (view == _View.monthWithLegend) expect(height, 386);
        }
      });

      all('164-AC4: what is between the zones', (t, view, dark) async {
        final rows = _days(view).toList();
        expect(_tap(t, _circle(t, rows.first).topCenter + const Offset(0, 1)),
            '${rows.first}');
        expect(_tap(t, _circle(t, rows.last).bottomCenter - const Offset(0, 1)),
            '${rows.last}');
        final l = lookupAppLocalizations(Locale(lang));
        final title =
            t.getRect(find.text(CalendarLabels(l).monthYear(_d(1)))).deflate(.5);
        for (final p in [title.centerLeft, title.center, title.centerRight]) {
          expect(_tap(t, p), isNull);
        }
        final week = t.getRect(_weekdays);
        for (var i = 1; i < 14; i += 2) {
          for (final y in [week.top + .5, week.center.dy, week.bottom - .5]) {
            expect(_tap(t, Offset(week.left + week.width * i / 14, y)), isNull);
          }
        }
        if (view == _View.monthWithLegend) {
          final r = t.getRect(_legend);
          for (var y = r.top + .5; y < r.bottom; y += 4) {
            expect(_tap(t, Offset(r.center.dx, y)), isNull);
          }
        }
      });

      all('164-AC6: the screen reader', (t, view, dark) async {
        final semantics = t.ensureSemantics();
        await t.pump();
        final l = lookupAppLocalizations(Locale(lang));
        final month = view != _View.week;
        final toggle = find.text(month ? l.cal_collapse : l.cal_show_month);
        final node = t.getSemantics(toggle);
        expect(node, containsSemantics(
            label: month ? l.cal_collapse : l.cal_show_month,
            hasTapAction: true));
        final at = t.getCenter(toggle);
        expect(_semanticsRect(node), _rect(_zone(t, at)));
        expect(node.rect.height, greaterThanOrEqualTo(44));
        if (month) {
          for (final (icon, label) in [
            (LucideIcons.chevronLeft, l.a11y_prev_month),
            (LucideIcons.chevronRight, l.a11y_next_month),
          ]) {
            final arrow = t.getSemantics(find.bySemanticsLabel(label));
            expect(arrow, containsSemantics(
                label: label, isButton: true, hasTapAction: true));
            expect(arrow.rect.shortestSide, greaterThanOrEqualTo(44));
            expect(_semanticsRect(arrow),
                _rect(_zone(t, t.getCenter(find.byIcon(icon)))));
          }
        }
        semantics.dispose();
      });
    }
  }

  for (final lang in ['az', 'ru', 'en']) {
    testWidgets('164-AC5: text 80 %, $lang: the toggle is 44 high, the card at '
        'most 3 higher', (t) async {
      for (final width in [320.0, 375.0, 393.0]) {
        for (final dark in [false, true]) {
          for (final view in _View.values) {
            await _pump(t, view, width: width, scale: .8, dark: dark, lang: lang);
            final l = lookupAppLocalizations(Locale(lang));
            final label = find
                .text(view == _View.week ? l.cal_show_month : l.cal_collapse);
            final zone = _zone(t, t.getCenter(label));
            expect(zone.height, greaterThanOrEqualTo(44 - .1));
            // As drawn before: 12, the label, 16.
            final before = _end(t, view) + 12 + t.getSize(label).height + 16;
            expect(_inside(t, dark).bottom - before, inInclusiveRange(0, 3));
          }
        }
      }
    });
  }

  sizes('172-AC8: a day for the screen reader', (t, width, scale, dark) async {
    final semantics = t.ensureSemantics();
    for (final view in _View.values) {
      await _pump(t, view, width: width, scale: scale, dark: dark);
      final cell = _inside(t, dark).deflate(16).width / 7;
      final rects = <Rect>[];
      for (final d in _days(view)) {
        final node = t.getSemantics(_cell(d));
        final rect = _semanticsRect(node);
        expect(rect.height, greaterThanOrEqualTo(44));
        expect(rect.width, closeTo(cell, .1));
        if (width == 393) expect(rect.width, greaterThanOrEqualTo(44));
        expect(rect, _rect(_zone(t, _circle(t, d).center)));
        expect(node, containsSemantics(
            isButton: true, hasSelectedState: true, isSelected: d == 22, hasTapAction: true));
        expect(node.label, startsWith('$d dekabr, '));
        expect(node.label.contains('Bu gün'), d == 23);
        for (final other in rects) {
          expect(rect.deflate(.01).overlaps(other), isFalse);
        }
        rects.add(rect);
      }
    }
    semantics.dispose();
  });
}
