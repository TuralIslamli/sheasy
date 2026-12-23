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

  @override
  bool operator ==(Object other) =>
      other is WorkBreak && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start.value, end.value);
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

// ---- FB-04: common break and «apply to other days». Day sets hold 0-based
// indices (0 = Monday … 6 = Sunday), like `weekdayIndex` in the UI. ----

WeekState _copyWeek(WeekState w) =>
    [for (final d in w) d.copyWith(breaks: [...d.breaks])];

/// True when both weeks have the same days, hours and breaks.
bool sameWeek(WeekState a, WeekState b) {
  for (var i = 0; i < 7; i++) {
    final x = a[i], y = b[i];
    if (x.isWorking != y.isWorking ||
        x.start != y.start ||
        x.end != y.end ||
        x.breaks.length != y.breaks.length) {
      return false;
    }
    for (var j = 0; j < x.breaks.length; j++) {
      if (x.breaks[j] != y.breaks[j]) return false;
    }
  }
  return true;
}

List<WorkBreak> sortedBreaks(DayState d) =>
    [...d.breaks]..sort((a, b) => a.start.value.compareTo(b.start.value));

/// FB-10 rules 26–27: the same hours and breaks (in any order), or both closed.
bool sameDay(DayState a, DayState b) {
  if (!a.isWorking || !b.isWorking) return a.isWorking == b.isWorking;
  final x = sortedBreaks(a), y = sortedBreaks(b);
  return a.start == b.start &&
      a.end == b.end &&
      x.length == y.length &&
      [for (var i = 0; i < x.length; i++) x[i] == y[i]].every((same) => same);
}

/// FB-04 rule 2: the break present on most working days (>= 2 days, or all
/// working days when there are fewer); tie -> earliest start, then end.
WorkBreak? commonBreak(WeekState week) {
  final working = week.where((d) => d.isWorking).toList();
  final counts = <WorkBreak, int>{};
  for (final d in working) {
    for (final b in d.breaks.toSet()) {
      counts[b] = (counts[b] ?? 0) + 1;
    }
  }
  WorkBreak? best;
  for (final e in counts.entries) {
    final fits = e.value >= 2 || e.value == working.length;
    if (!fits) continue;
    final cur = best;
    if (cur == null ||
        e.value > counts[cur]! ||
        (e.value == counts[cur] &&
            (e.key.start < cur.start ||
                (e.key.start == cur.start && e.key.end < cur.end)))) {
      best = e.key;
    }
  }
  return best;
}

/// Working days that have exactly break [b].
Set<int> daysWith(WeekState week, WorkBreak b) =>
    {for (var i = 0; i < 7; i++) if (week[i].isWorking && week[i].breaks.contains(b)) i};

/// FB-04 rule 7: on every selected working day replace [old] (if the day has
/// it) or add [next]; breaks are sorted by start. Other days are untouched.
WeekState applyCommonBreak(WeekState week,
    {WorkBreak? old, required WorkBreak next, required Set<int> days}) {
  final out = _copyWeek(week);
  for (final i in days) {
    final d = out[i];
    if (!d.isWorking) continue;
    // Replace = drop [old], then add [next] once (a day may already have it).
    if (old != null) d.breaks.remove(old);
    if (!d.breaks.contains(next)) d.breaks.add(next);
    d.breaks.sort((a, b) => a.start.value.compareTo(b.start.value));
  }
  return out;
}

/// FB-04 rule 9: remove break [b] from the selected days.
WeekState removeBreak(WeekState week, WorkBreak b, Set<int> days) {
  final out = _copyWeek(week);
  for (final i in days) {
    out[i].breaks.remove(b);
  }
  return out;
}

/// FB-04 rule 8: selected days where [next] does not fit after the apply:
/// not strictly inside the hours, overlaps another break, or > 3 breaks.
Set<int> notFitting(WeekState week,
    {WorkBreak? old, required WorkBreak next, required Set<int> days}) {
  final applied = applyCommonBreak(week, old: old, next: next, days: days);
  final bad = <int>{};
  for (final i in days) {
    final d = applied[i];
    if (!d.isWorking) continue;
    final others = d.breaks.where((o) => o != next);
    final overlap = others.any((o) => next.start < o.end && next.end > o.start);
    if (!(d.start < next.start && next.end < d.end) ||
        overlap ||
        d.breaks.length > 3) {
      bad.add(i);
    }
  }
  return bad;
}

/// FB-04 rule 12: copy hours and breaks of day [from] to days [to]
/// (a day off becomes working).
WeekState copyDay(WeekState week, int from, Set<int> to) {
  final out = _copyWeek(week);
  final src = week[from];
  for (final i in to) {
    out[i] = DayState(
      isWorking: true,
      start: src.start,
      end: src.end,
      breaks: [...src.breaks],
    );
  }
  return out;
}
