// BOOK-04b: the room in the calendar card, the month title, the dates and the
// weekday names with large text (M-AC33…M-AC36).
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_cell.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/widgets/visual_check.dart';
import 'appointments_harness.dart';

final _fade = find.byType(AnimatedCrossFade);
final _card = find.byType(CalendarCard);

Finder _private(String type) =>
    find.byWidgetPredicate((w) => '${w.runtimeType}' == type);
Finder _cell(DateTime day) =>
    find.byWidgetPredicate((w) => w is DayCell && w.day == day).hitTestable();

/// The drawn circle of a day; the zone around it is larger (TECH-172).
Rect _circle(WidgetTester t, DateTime day) => t.getRect(find.descendant(
    of: _cell(day),
    matching: find.byWidgetPredicate((w) =>
        w is Container && w.constraints == BoxConstraints.tight(const Size.square(40)))));

/// The size the letters of [text] are painted at, after any scaling down.
double _size(WidgetTester t, Finder text) {
  final p = t.renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)));
  final style = t.widget<Text>(text).style!;
  return p.textScaler.scale(style.fontSize!) *
      t.getRect(text).height /
      p.size.height;
}

/// The card on [selected], 20 from both sides as in «Təqvim».
Future<void> _pump(
  WidgetTester t, {
  required DateTime selected,
  double width = 393,
  double scale = 1,
  bool month = false,
  bool legend = true,
  bool dark = false,
  String lang = 'az',
  Map<DateTime, int> news = const {},
  Map<DateTime, int> dots = const {},
  VoidCallback? onPrev,
  VoidCallback? onNext,
}) async {
  useTextScale(t, scale);
  await pumpScreen(t,
      api: AppointmentsApi([]),
      size: Size(width, 1600),
      dark: dark,
      locale: Locale(lang),
      home: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: CalendarCard(
          isMonthView: month,
          selectedDay: selected,
          today: DateTime(2026, 12, 23),
          visibleMonth: DateTime(selected.year, selected.month),
          dotCounts: dots,
          newCounts: news,
          isDayOff: legend ? (_) => false : null,
          onSelectDay: (_) {},
          onToggleView: () {},
          onPrevMonth: onPrev ?? () {},
          onNextMonth: onNext ?? () {},
        ),
      ));
  await loadInter(t);
}

void main() {
  setUpAll(initBakuTime);

  for (final dark in [false, true]) {
    for (final width in [320.0, 393.0]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('M-AC33: the ring and the shadow have room, dark: $dark, '
            '${width.toInt()} × $scale', (t) async {
          // Tuesday in the first row of December, Thursday in its last one.
          final first = DateTime(2026, 12, 1), last = DateTime(2026, 12, 31);
          for (final (month, legend, day) in [
            (false, true, first),
            (true, true, first),
            (true, true, last),
            (true, false, last),
          ]) {
            await _pump(t,
                selected: day,
                width: width,
                scale: scale,
                dark: dark,
                month: month,
                legend: legend,
                news: {day: 2});
            final what = 'month: $month, legend: $legend, $day';
            // 2 more than before: 158 for the week, 384 for the month. With
            // large text the smaller weekday names (M-AC36) take more away.
            if (legend) {
              final height = scale == 1 ? (month ? 386 : 160) : (month ? 492 : 204);
              // The dark card has no border: 1 less on each side.
              expect(t.getSize(_card).height, dark ? height - 2 : height,
                  reason: what);
            }
            final fade = t.getRect(_fade);
            final cell = _circle(t, day);
            final mark = t.getRect(find.descendant(
                of: _cell(day), matching: find.byType(NewBookingsMark)));
            expect(mark.top, cell.top - 6, reason: what);
            if (day == first) {
              expect(cell.top - fade.top, 8, reason: what);
              expect(mark.top - 2, greaterThanOrEqualTo(fade.top));
            }
            final bottom = month && legend
                ? t.getRect(_private('_MonthLegend')).bottom
                : cell.bottom;
            expect(fade.bottom - bottom, 8, reason: what);
            // The shadow: 4 down, blur 3.
            expect(fade.bottom, greaterThanOrEqualTo(cell.bottom + 4 + 3));
            final label = find.text(month ? 'Yığ' : 'Ayı göstər');
            expect(t.getRect(label).top - fade.bottom, 4, reason: what);
          }
        });
      }
    }
  }

  for (final lang in ['az', 'ru', 'en']) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('M-AC34: the month title in one line between the arrows, '
          '$lang, 320 × $scale', (t) async {
        final l = lookupAppLocalizations(Locale(lang));
        for (var m = 1; m <= 12; m++) {
          var prev = 0, next = 0;
          await _pump(t,
              selected: DateTime(2027, m, 10),
              width: 320,
              scale: scale,
              month: true,
              lang: lang,
              onPrev: () => prev++,
              onNext: () => next++);
          final name = CalendarLabels(l).monthYear(DateTime(2027, m));
          final title = find.text(name);
          expectOneLineInside(t, title, _card);
          final left = find.bySemanticsLabel(l.a11y_prev_month);
          final right = find.bySemanticsLabel(l.a11y_next_month);
          final box = t.getRect(title);
          // The square of 26 around the icon; the zone is larger (TECH-164).
          final (a, b) = (
            t.getRect(find.byIcon(LucideIcons.chevronLeft)).inflate(4),
            t.getRect(find.byIcon(LucideIcons.chevronRight)).inflate(4)
          );
          expect(box.left - a.right, greaterThanOrEqualTo(8 - 0.01), reason: name);
          expect(b.left - box.right, greaterThanOrEqualTo(8 - 0.01), reason: name);
          expect(box.center.dx, moreOrLessEquals(t.getRect(_card).center.dx),
              reason: name);
          expect(a.left, greaterThanOrEqualTo(t.getRect(_card).left));
          expect(b.right, lessThanOrEqualTo(t.getRect(_card).right));
          await t.tap(left);
          await t.tap(right);
          expect((prev, next), (1, 1), reason: name);
          if (scale == 1) expect(_size(t, title), moreOrLessEquals(14));
          expect(t.takeException(), isNull);
        }
      });
    }

    for (final width in [320.0, 393.0]) {
      testWidgets('M-AC36: every weekday in one line, $lang, '
          '${width.toInt()} × 2', (t) async {
        await _pump(t,
            selected: DateTime(2026, 12, 23), width: width, scale: 2, lang: lang);
        final names = CalendarLabels(lookupAppLocalizations(Locale(lang)));
        final row = _private('_WeekdayRow');
        for (final name in names.weekdaysShort) {
          final text = find.descendant(of: row, matching: find.text(name));
          expectOneLineInside(t, text, row);
          final p = t.renderObject<RenderParagraph>(
              find.descendant(of: text, matching: find.byType(RichText)));
          expect(
              p.getBoxesForSelection(
                  TextSelection(baseOffset: 0, extentOffset: name.length)),
              hasLength(1));
          expect(_size(t, text), lessThanOrEqualTo(16.5));
        }
      });
    }
  }

  testWidgets('M-AC34: in «Təqvim» at 320 × 2 an arrow is one month',
      (t) async {
    useTextScale(t, 2);
    await pumpScreen(t,
        api: AppointmentsApi([]),
        size: const Size(320, 1600),
        locale: const Locale('en'),
        home: const CalendarScreen());
    await t.tap(find.text('Show month'));
    await t.pumpAndSettle();
    expect(find.text('December 2026'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Next month'));
    await t.pumpAndSettle();
    expect(find.text('January 2027'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Previous month'));
    await t.pumpAndSettle();
    expect(find.text('December 2026'), findsOneWidget);
  });

  // Monday 21.12.2026 and on: with and without a number, 0…3 dots; the 23rd is
  // today.
  DateTime day(int i) => DateTime(2026, 12, 21 + i);
  final news = {day(0): 1, day(2): 2, day(4): 12};
  final dots = {day(0): 1, day(1): 3, day(2): 3, day(3): 1, day(4): 3};
  for (final width in [320.0, 393.0]) {
    for (final scale in [1.0, 1.35, 2.0]) {
      testWidgets('M-AC35: one size of the dates, ${width.toInt()} × $scale',
          (t) async {
        await _pump(t,
            selected: DateTime(2026, 12, 27),
            width: width,
            scale: scale,
            news: news,
            dots: dots);
        final sizes = [
          for (var i = 0; i < 7; i++)
            _size(t, find.descendant(
                of: _cell(day(i)), matching: find.text('${21 + i}')))
        ];
        if (scale < 2) expect(sizes.first, moreOrLessEquals(14 * scale));
        for (final s in sizes) {
          expect(s, moreOrLessEquals(sizes.first, epsilon: 0.01));
          expect(s, lessThanOrEqualTo(22.01));
        }
        for (var i = 0; i < 7; i++) {
          final cell = _cell(day(i));
          final text = t.getRect(
              find.descendant(of: cell, matching: find.text('${21 + i}')));
          final spots = [
            for (final d in find
                .descendant(of: cell, matching: find.byType(DecoratedBox))
                .evaluate())
              if (d.size == const Size(4, 4))
                t.getRect(find.byElementPredicate((x) => x == d))
          ];
          expect(spots, hasLength(dots[day(i)] ?? 0), reason: '${day(i)}');
          final center = _circle(t, day(i)).center;
          for (final s in spots) {
            expect(s.top, greaterThanOrEqualTo(text.bottom - 0.01));
            // The round dot is inside the border of today, 1.5.
            expect((s.center - center).distance + 2,
                lessThanOrEqualTo(20 - 1.5),
                reason: '${day(i)}');
          }
          if (news.containsKey(day(i))) {
            final mark = t.getRect(find.descendant(
                of: cell, matching: find.byType(NewBookingsMark)));
            // The box of the text has some air above the digits.
            expect(text.top, greaterThan(mark.center.dy));
          }
        }
      });
    }
  }
}
