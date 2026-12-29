import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';

/// OpenAPI `SpecialDay` (FB-10): working hours of one date instead of its
/// weekday's.
class SpecialDay {
  const SpecialDay({required this.date, required this.hours});

  final DateTime date;
  final DayState hours;

  factory SpecialDay.fromJson(Map<String, dynamic> j) {
    TimeOfDayMinutes time(Object? v) => TimeOfDayMinutes.tryParse(v as String)!;
    return SpecialDay(
      date: parseYmd(j['date'] as String),
      hours: DayState(
        isWorking: true,
        start: time(j['start']),
        end: time(j['end']),
        breaks: [
          for (final b in (j['breaks'] as List).cast<Map<String, dynamic>>())
            WorkBreak(start: time(b['start']), end: time(b['end'])),
        ],
      ),
    );
  }
}

/// What applies on one [date]: day off, else special day, else its weekday.
class DateSchedule {
  DateSchedule(this.date, WeekState week, List<DayOff> daysOff,
      List<SpecialDay> specialDays)
      : usual = week[date.weekday - 1],
        dayOff = daysOff.where((d) => d.covers(date)).firstOrNull,
        special = specialDays.where((d) => d.date == date).firstOrNull,
        _openHours = [week[date.weekday - 1], ...week]
                .where((d) => d.isWorking)
                .firstOrNull ??
            DayState(
                isWorking: true,
                start: TimeOfDayMinutes(600),
                end: TimeOfDayMinutes(1140),
                breaks: []);

  final DateTime date;

  /// The weekday in the weekly schedule.
  final DayState usual;
  final DayOff? dayOff;
  final SpecialDay? special;

  /// Hours a closed date gets when it is switched on (rule 25).
  final DayState _openHours;

  /// Hours of the date. A closed one is `isWorking: false` and already holds
  /// the hours it opens with.
  late final DayState state = dayOff != null
      ? _openHours.copyWith(isWorking: false)
      : special?.hours ??
          (usual.isWorking ? usual : _openHours.copyWith(isWorking: false));

  /// Can go back to the weekly schedule here: a longer day off cannot.
  bool get hasException => dayOff?.isSingle ?? special != null;
}
