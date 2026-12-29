import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// «31 dekabr» for a single day, «20 dekabr – 5 yanvar» for a range (UI-31
/// rule 8), «1 – 5 yanvar» inside one month (FB-10 rule 31). Month names come
/// from intl via [CalendarLabels.dayMonth].
String dayOffRangeText(CalendarLabels labels, DateTime start, DateTime end) =>
    start == end
        ? labels.dayMonth(start)
        : start.year == end.year && start.month == end.month
            ? '${start.day} – ${labels.dayMonth(end)}'
            : '${labels.dayMonth(start)} – ${labels.dayMonth(end)}';

/// Dates inside a sentence: «28 dekabr» stays on one line.
String unbrokenDates(String dates) => dates.replaceAllMapped(
    RegExp(r'(\d) (?=\p{L})', unicode: true), (m) => '${m[1]}\u00a0');

/// «10:00 – 17:00 · fasilə 13:00 – 15:00», «İstirahət» for a closed day.
/// An interval never breaks in two lines: a dash allows a break even before a
/// no-break space, hence the word joiner. [breakGap] = a plain space where
/// «fasilə 13:00 – 15:00» may be wider than the line.
String dayHoursText(AppLocalizations l, DayState d,
        {String breakGap = '\u00a0'}) =>
    !d.isWorking
        ? l.wh_day_off
        : [
            _interval(d.start, d.end),
            if (d.breaks.isNotEmpty)
              '${l.wh_break.toLowerCase()}$breakGap${sortedBreaks(d).map(breakText).join(', ')}',
          ].join(' · ');

String breakText(WorkBreak b) => _interval(b.start, b.end);

String _interval(TimeOfDayMinutes from, TimeOfDayMinutes to) =>
    '${from.toHHmm()}\u00a0–\u2060\u00a0${to.toHHmm()}';
