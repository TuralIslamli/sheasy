import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';

/// «31 dekabr» for a single day, «20 dekabr – 5 yanvar» for a range (UI-31
/// rule 8; month names come from intl via [CalendarLabels.dayMonth]).
String dayOffRangeText(CalendarLabels labels, DateTime start, DateTime end) =>
    start == end
        ? labels.dayMonth(start)
        : '${labels.dayMonth(start)} – ${labels.dayMonth(end)}';
