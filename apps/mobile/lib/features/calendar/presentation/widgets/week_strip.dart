import 'package:flutter/material.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_cell.dart';

/// Horizontal Mon–Sun strip for the week containing [selectedDay].
class WeekStrip extends StatelessWidget {
  final DateTime selectedDay;
  final DateTime today;
  final Map<DateTime, int> dotCounts;
  final ValueChanged<DateTime> onSelect;

  /// Dates inside a day off (UI-31); null = none.
  final bool Function(DateTime day)? isDayOff;

  /// Dates with special hours (FB-10); null = none.
  final bool Function(DateTime day)? isSpecial;

  /// Dates that could not be loaded; null = none.
  final bool Function(DateTime day)? isFailed;

  const WeekStrip({
    super.key,
    required this.selectedDay,
    required this.today,
    required this.dotCounts,
    required this.onSelect,
    this.isDayOff,
    this.isSpecial,
    this.isFailed,
  });

  @override
  Widget build(BuildContext context) {
    final monday = selectedDay.subtract(Duration(days: selectedDay.weekday - 1));

    return Row(
      children: List.generate(7, (i) {
        final day = DateTime(monday.year, monday.month, monday.day + i);
        final weekday = i + 1; // 1 = Mon … 7 = Sun
        return Expanded(
          child: DayCell(
            dayNumber: day.day,
            isSelected: day == selectedDay,
            isToday: day == today,
            isWeekend: weekday >= 6,
            dotCount: dotCounts[day] ?? 0,
            onTap: () => onSelect(day),
            isDayOff: isDayOff?.call(day) ?? false,
            specialDate: (isSpecial?.call(day) ?? false) ? day : null,
            isFailed: isFailed?.call(day) ?? false,
          ),
        );
      }),
    );
  }
}
