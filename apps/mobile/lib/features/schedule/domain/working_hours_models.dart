// Domain models for UI-24: weekly working hours with per-day breaks.

/// One 15-minute time value: minutes from midnight, 0–1425 (00:00–23:45).
extension type TimeOfDayMinutes(int value) {
  static final zero = TimeOfDayMinutes(0);
  static final max = TimeOfDayMinutes(1425); // 23:45

  /// Clamp to 15-minute grid.
  static TimeOfDayMinutes fromMinutes(int m) =>
      TimeOfDayMinutes(((m ~/ 15) * 15).clamp(0, 1425));

  String toHHmm() =>
      '${(value ~/ 60).toString().padLeft(2, '0')}:${(value % 60).toString().padLeft(2, '0')}';

  static TimeOfDayMinutes? tryParse(String? s) {
    if (s == null) return null;
    final p = s.split(':');
    if (p.length != 2) return null;
    final h = int.tryParse(p[0]);
    final m = int.tryParse(p[1]);
    if (h == null || m == null) return null;
    return TimeOfDayMinutes(h * 60 + m);
  }

  bool operator <(TimeOfDayMinutes other) => value < other.value;
  bool operator <=(TimeOfDayMinutes other) => value <= other.value;
  bool operator >(TimeOfDayMinutes other) => value > other.value;
  bool operator >=(TimeOfDayMinutes other) => value >= other.value;
}

/// A single break window.
class WorkBreak {
  const WorkBreak({required this.start, required this.end});

  final TimeOfDayMinutes start;
  final TimeOfDayMinutes end;

  bool get orderValid => start < end;

  WorkBreak copyWith({TimeOfDayMinutes? start, TimeOfDayMinutes? end}) =>
      WorkBreak(start: start ?? this.start, end: end ?? this.end);

  Map<String, String> toJson() => {'start': start.toHHmm(), 'end': end.toHHmm()};
}

/// One day row in the editor (mutable state; not freezed to avoid codegen).
class DayState {
  DayState({
    required this.isWorking,
    required this.start,
    required this.end,
    required this.breaks,
  });

  /// 1 = Monday … 7 = Sunday (OpenAPI weekday).
  bool isWorking;
  TimeOfDayMinutes start;
  TimeOfDayMinutes end;
  List<WorkBreak> breaks;

  DayState copyWith({
    bool? isWorking,
    TimeOfDayMinutes? start,
    TimeOfDayMinutes? end,
    List<WorkBreak>? breaks,
  }) =>
      DayState(
        isWorking: isWorking ?? this.isWorking,
        start: start ?? this.start,
        end: end ?? this.end,
        breaks: breaks ?? this.breaks,
      );

  /// Business rule 2: start < end.
  bool get hoursOrderValid => start < end;

  /// Business rule 2: each break strictly inside working hours.
  bool breakOutside(int i) {
    final b = breaks[i];
    return b.start <= start || b.end >= end;
  }

  /// Business rule 2: breaks do not overlap (touching allowed: b1.end == b2.start ok).
  bool breaksOverlap(int i) {
    final b = breaks[i];
    for (var j = 0; j < breaks.length; j++) {
      if (j == i) continue;
      final o = breaks[j];
      if (b.start < o.end && b.end > o.start) return true;
    }
    return false;
  }

  bool get hasBreakError =>
      isWorking &&
      hoursOrderValid &&
      breaks.asMap().keys.any((i) => breaks[i].orderValid && (breakOutside(i) || breaksOverlap(i)));

  bool get valid =>
      !isWorking || (hoursOrderValid && !hasBreakError && breaks.every((b) => b.orderValid));

  Map<String, Object?> toApiDay(int weekday) => isWorking
      ? {
          'weekday': weekday,
          'isWorking': true,
          'start': start.toHHmm(),
          'end': end.toHHmm(),
          'breaks': [for (final b in breaks) b.toJson()],
        }
      : {
          'weekday': weekday,
          'isWorking': false,
          'start': null,
          'end': null,
          'breaks': <Object>[],
        };
}

/// Full week state passed to the Riverpod notifier.
typedef WeekState = List<DayState>;

/// Mock fixture: Mon–Sat 10:00–19:00, break 13:00–14:00; Sun off.
WeekState mockWeekState() => [
      for (var i = 1; i <= 7; i++)
        DayState(
          isWorking: i <= 6,
          start: TimeOfDayMinutes(600), // 10:00
          end: TimeOfDayMinutes(1140), // 19:00
          breaks: i <= 6
              ? [WorkBreak(start: TimeOfDayMinutes(780), end: TimeOfDayMinutes(840))]
              : [],
        ),
    ];

/// Parses GET /v1/me/working-hours response.
WeekState parseWeekFromApi(List<dynamic> days) {
  final map = <int, DayState>{};
  for (final d in days) {
    final j = d as Map<String, dynamic>;
    final wd = j['weekday'] as int;
    final isWorking = j['isWorking'] as bool? ?? false;
    final start = TimeOfDayMinutes.tryParse(j['start'] as String?) ??
        TimeOfDayMinutes(600);
    final end =
        TimeOfDayMinutes.tryParse(j['end'] as String?) ?? TimeOfDayMinutes(1140);
    final rawBreaks = (j['breaks'] as List?) ?? [];
    final breaks = [
      for (final b in rawBreaks)
        WorkBreak(
          start:
              TimeOfDayMinutes.tryParse((b as Map)['start'] as String?) ??
                  TimeOfDayMinutes(780),
          end: TimeOfDayMinutes.tryParse(b['end'] as String?) ??
              TimeOfDayMinutes(840),
        ),
    ];
    map[wd] = DayState(
        isWorking: isWorking, start: start, end: end, breaks: breaks);
  }
  return [
    for (var i = 1; i <= 7; i++)
      map[i] ??
          DayState(
            isWorking: false,
            start: TimeOfDayMinutes(600),
            end: TimeOfDayMinutes(1140),
            breaks: [],
          ),
  ];
}
