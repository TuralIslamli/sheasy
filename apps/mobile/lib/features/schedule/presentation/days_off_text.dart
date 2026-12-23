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

/// «10:00 – 17:00 · fasilə 13:00 – 15:00», «İstirahət» for a closed day.
String dayHoursText(AppLocalizations l, DayState d) => !d.isWorking
    ? l.wh_day_off
    : [
        '${d.start.toHHmm()} – ${d.end.toHHmm()}',
        if (d.breaks.isNotEmpty)
          '${l.wh_break.toLowerCase()} ${sortedBreaks(d).map(breakText).join(', ')}',
      ].join(' · ');

String breakText(WorkBreak b) => '${b.start.toHHmm()} – ${b.end.toHHmm()}';
