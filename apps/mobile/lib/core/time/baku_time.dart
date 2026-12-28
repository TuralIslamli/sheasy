import 'package:clock/clock.dart' as c;
import 'package:intl/intl.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Call once in main() (and in tests) before [toBaku].
void initBakuTime() => tzdata.initializeTimeZones();

/// API timestamps are UTC; the app always shows Asia/Baku, whatever the
/// device time zone is.
tz.TZDateTime toBaku(DateTime t) =>
    tz.TZDateTime.from(t, tz.getLocation('Asia/Baku'));

String formatBakuTime(DateTime t) => DateFormat('HH:mm').format(toBaku(t));

/// A Baku wall-clock day + minutes from midnight → API `date-time` in UTC
/// without milliseconds: 2026-12-02 10:00 → `2026-12-02T06:00:00Z`.
String bakuToUtcIso(DateTime day, int minutes) {
  final local = tz.TZDateTime(tz.getLocation('Asia/Baku'), day.year, day.month,
      day.day, minutes ~/ 60, minutes % 60);
  return DateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'").format(local.toUtc());
}

/// Today in Asia/Baku as a plain calendar day (00:00).
DateTime bakuToday([DateTime? clock]) {
  final now = toBaku(clock ?? c.clock.now());
  return DateTime(now.year, now.month, now.day);
}

/// Time left until the next Baku midnight (Baku has no DST).
Duration untilBakuMidnight([DateTime? clock]) {
  final now = toBaku(clock ?? c.clock.now());
  final next = tz.TZDateTime(now.location, now.year, now.month, now.day + 1);
  return next.difference(now);
}
