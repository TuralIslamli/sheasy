import 'package:sheasy/core/time/baku_time.dart';

/// `2026-12-20` for a date-only value (no locale, ASCII digits).
String formatYmd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// OpenAPI `LocalDate` → date-only [DateTime] (Asia/Baku wall date).
DateTime parseYmd(String s) {
  final p = s.split('-');
  return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Whole calendar days from [a] to [b]; immune to the device's DST changes.
int daysBetween(DateTime a, DateTime b) => DateTime.utc(b.year, b.month, b.day)
    .difference(DateTime.utc(a.year, a.month, a.day))
    .inDays;

DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

/// Today's date in Asia/Baku, time dropped.
DateTime bakuDateNow() => dateOnly(toBaku(DateTime.now()));

/// OpenAPI `DayOff`. Dates are inclusive local dates.
class DayOff {
  const DayOff({
    required this.id,
    required this.start,
    required this.end,
    this.label,
  });

  final String id;
  final DateTime start;
  final DateTime end;
  final String? label;

  factory DayOff.fromJson(Map<String, dynamic> j) => DayOff(
        id: j['id'] as String,
        start: parseYmd(j['startDate'] as String),
        end: parseYmd(j['endDate'] as String),
        label: (j['label'] as String?)?.trim().isEmpty ?? true
            ? null
            : j['label'] as String,
      );

  bool get isSingle => start == end;

  /// Started before [today] and not over: the start date is locked (D-43).
  bool isOngoing(DateTime today) => start.isBefore(today) && !end.isBefore(today);

  bool covers(DateTime d) => !d.isBefore(start) && !d.isAfter(end);

  /// Number of days, both ends included.
  int get days => daysBetween(start, end) + 1;
}

/// Why the client-side check rejects a range (same rules as PROFILE-05).
enum DayOffError { past, endBeforeStart, tooLong, beyondHorizon }

/// Client-side validation of a day-off range. [startLocked] keeps a past start
/// of an ongoing range valid (OpenAPI `updateDayOff`).
DayOffError? validateDayOff(
  DateTime today,
  DateTime start,
  DateTime end, {
  bool startLocked = false,
}) {
  if (!startLocked && start.isBefore(today)) return DayOffError.past;
  if (end.isBefore(start)) return DayOffError.endBeforeStart;
  if (daysBetween(start, end) > 365) return DayOffError.tooLong;
  if (daysBetween(today, end) > 365) return DayOffError.beyondHorizon;
  return null;
}

/// Server `DAY_OFF_INVALID.details.reason` → [DayOffError].
DayOffError? dayOffErrorFromReason(Object? reason) => switch (reason) {
      'start_in_past' => DayOffError.past,
      'end_before_start' => DayOffError.endBeforeStart,
      'too_long' => DayOffError.tooLong,
      'beyond_horizon' => DayOffError.beyondHorizon,
      _ => null,
    };

enum ConflictReason {
  dayOff,
  outsideWorkingHours;

  /// Unknown values read as [outsideWorkingHours] (the neutral chip).
  static ConflictReason fromApi(String v) =>
      v == 'day_off' ? dayOff : outsideWorkingHours;
}

/// OpenAPI `ScheduleConflict`. Client data is never logged.
class ScheduleConflict {
  const ScheduleConflict({
    required this.appointmentId,
    required this.startsAt,
    required this.endsAt,
    required this.localDate,
    required this.serviceName,
    required this.reason,
    this.clientId,
    this.clientName,
    this.clientPhone,
  });

  final String appointmentId;
  final DateTime startsAt;
  final DateTime endsAt;
  final DateTime localDate;
  final String serviceName;
  final String? clientId;

  /// Null: the client was deleted (CLIENT-02).
  final String? clientName;
  final String? clientPhone;
  final ConflictReason reason;

  factory ScheduleConflict.fromJson(Map<String, dynamic> j) {
    final c = j['client'] as Map<String, dynamic>?;
    return ScheduleConflict(
      appointmentId: j['appointmentId'] as String,
      startsAt: DateTime.parse(j['startsAt'] as String),
      endsAt: DateTime.parse(j['endsAt'] as String),
      localDate: parseYmd(j['localDate'] as String),
      serviceName: j['serviceName'] as String,
      clientId: c?['id'] as String?,
      clientName: c?['name'] as String?,
      clientPhone: (c?['phoneNumber'] as String?)?.isEmpty ?? true
          ? null
          : c?['phoneNumber'] as String?,
      reason: ConflictReason.fromApi(j['reason'] as String),
    );
  }
}

/// OpenAPI `ScheduleConflictsResponse`: [total] counts all conflicts, [items]
/// holds the first 100.
class ScheduleConflicts {
  const ScheduleConflicts({required this.total, required this.items});

  final int total;
  final List<ScheduleConflict> items;

  factory ScheduleConflicts.fromJson(Map<String, dynamic> j) =>
      ScheduleConflicts(
        total: j['total'] as int,
        items: [
          for (final i in (j['items'] as List).cast<Map<String, dynamic>>())
            ScheduleConflict.fromJson(i),
        ],
      );

  /// Conflicts beyond the first page («və daha {n} qeyd»).
  int get hidden => total > items.length ? total - items.length : 0;
}
