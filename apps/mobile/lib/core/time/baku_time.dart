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
