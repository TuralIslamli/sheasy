import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_cell.dart';

/// Month grid (7 columns × 5–6 rows) for [visibleMonth]. Leading/trailing
/// cells outside the month are left blank, matching the Figma frame. The empty
/// 8 above the grid is inside it.
class MonthGrid extends StatelessWidget {
  final DateTime visibleMonth;
  final DateTime selectedDay;
  final DateTime today;
  final Map<DateTime, int> dotCounts;

  /// New online bookings by day (BOOK-04).
  final Map<DateTime, int> newCounts;
  final ValueChanged<DateTime> onSelect;

  /// Dates inside a day off (UI-31); null = none.
  final bool Function(DateTime day)? isDayOff;

  /// Dates with special hours (FB-10); null = none.
  final bool Function(DateTime day)? isSpecial;

  /// Dates that could not be loaded; null = none.
  final bool Function(DateTime day)? isFailed;

  const MonthGrid({
    super.key,
    required this.visibleMonth,
    required this.selectedDay,
    required this.today,
    required this.dotCounts,
    this.newCounts = const {},
    required this.onSelect,
    this.isDayOff,
    this.isSpecial,
    this.isFailed,
  });

  @override
  Widget build(BuildContext context) {
    final firstOfMonth = DateTime(visibleMonth.year, visibleMonth.month, 1);
    final daysInMonth =
        DateTime(visibleMonth.year, visibleMonth.month + 1, 0).day;
    final leadingBlanks = firstOfMonth.weekday - 1; // Mon = 0 … Sun = 6
    final totalCells = leadingBlanks + daysInMonth;
    final rows = (totalCells / 7).ceil();

    return Column(
      children: List.generate(rows, (row) {
        // The empty space above a row belongs to the zones of its days.
        final above = row == 0 ? AppSpace.s2 : AppSpace.s1;
        return Row(
          children: List.generate(7, (col) {
            final cellIndex = row * 7 + col;
            final dayNumber = cellIndex - leadingBlanks + 1;
            if (dayNumber < 1 || dayNumber > daysInMonth) {
              return const Expanded(child: SizedBox());
            }
            final day = DateTime(
              visibleMonth.year,
              visibleMonth.month,
              dayNumber,
            );
            final weekday = col + 1;
            return Expanded(
              child: DayCell(
                day: day,
                above: above,
                isSelected: day == selectedDay,
                isToday: day == today,
                isWeekend: weekday >= 6,
                dotCount: dotCounts[day] ?? 0,
                newCount: newCounts[day] ?? 0,
                onTap: () => onSelect(day),
                isDayOff: isDayOff?.call(day) ?? false,
                isSpecial: isSpecial?.call(day) ?? false,
                isFailed: isFailed?.call(day) ?? false,
              ),
            );
          }),
        );
      }),
    );
  }
}
