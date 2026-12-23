import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_cell.dart';
import 'package:sheasy/features/calendar/presentation/widgets/month_grid.dart';
import 'package:sheasy/features/calendar/presentation/widgets/week_strip.dart';

import '../../core/widgets/visual_check.dart';
import 'appointments_harness.dart';

/// TECH-81: large text and the screen reader in the Calendar.
void main() {
  setUpAll(initBakuTime);

  // Thursday 23 April 2026, Baku.
  final clock = DateTime.utc(2026, 4, 23, 8);
  final items = [
    for (var i = 0; i < 4; i++)
      appt(
          id: 'a$i',
          startsAt: '2026-04-24T0${5 + i}:00:00Z',
          endsAt: '2026-04-24T0${5 + i}:30:00Z'),
  ];

  for (final (scale, width) in [(2.0, 320.0), (3.1, 390.0)]) {
    testWidgets('AC6: text ×$scale, width $width: no day number is cut',
        (tester) async {
      useTextScale(tester, scale);
      await pumpScreen(tester,
          api: AppointmentsApi(items),
          size: Size(width, 1200),
          home: CalendarScreen(clock: clock));
      void check(Type grid, int days) {
        final cells = find.descendant(
            of: find.byType(grid), matching: find.byType(DayCell));
        expect(cells, findsNWidgets(days));
        for (var i = 0; i < days; i++) {
          expectOneLineInside(tester,
              find.descendant(of: cells.at(i), matching: find.byType(Text)),
              cells.at(i));
        }
      }

      await loadInter(tester);
      check(WeekStrip, 7);
      await tester.ensureVisible(find.text('Ayı göstər'));
      await tester.tap(find.text('Ayı göstər'));
      await tester.pumpAndSettle();
      check(MonthGrid, 30);
    });
  }

  testWidgets('AC10, AC11: full dates, today, selected, month arrows',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpScreen(tester,
        api: AppointmentsApi(items), home: CalendarScreen(clock: clock));
    // The other view stays in the tree, hidden from the screen reader.
    void cell(Type view, String label, {required bool selected}) => expect(
        tester.getSemantics(find.descendant(
            of: find.byType(view), matching: find.bySemanticsLabel(label))),
        containsSemantics(
            label: label,
            isButton: true,
            hasSelectedState: true,
            isSelected: selected,
            hasTapAction: true));

    cell(WeekStrip, '23 aprel, cümə axşamı, Bu gün', selected: true);
    // The count is not capped like the dots.
    cell(WeekStrip, '24 aprel, cümə, 4 qeyd', selected: false);

    await tester.tap(find.text('Ayı göstər'));
    await tester.pumpAndSettle();
    cell(MonthGrid, '23 aprel, cümə axşamı, Bu gün', selected: true);
    cell(MonthGrid, '1 aprel, çərşənbə', selected: false);
    for (final (label, month) in [
      ('Növbəti ay', 'May 2026'),
      ('Əvvəlki ay', 'Aprel 2026'),
    ]) {
      final arrow = find.bySemanticsLabel(label);
      expect(tester.getSemantics(arrow),
          containsSemantics(label: label, isButton: true, hasTapAction: true));
      await tester.tap(arrow);
      await tester.pumpAndSettle();
      expect(find.text(month), findsOneWidget);
    }
    semantics.dispose();
  });
}
