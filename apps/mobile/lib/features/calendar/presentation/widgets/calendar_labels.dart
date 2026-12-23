import 'package:intl/intl.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Localized weekday / month names for the calendar, sourced from the ARB
/// files so AZ/RU/EN all render correctly (no hardcoded names in widgets).
class CalendarLabels {
  final List<String> weekdaysShort;
  final List<String> months;

  CalendarLabels(AppLocalizations l10n)
      : weekdaysShort = l10n.cal_weekday_short.split(','),
        months = l10n.cal_month_names.split(','),
        _dayMonth = DateFormat('d MMMM', l10n.localeName),
        _weekday = DateFormat('EEEE', l10n.localeName),
        _fullDate = DateFormat('d MMMM, EEEE', l10n.localeName);

  final DateFormat _dayMonth;
  final DateFormat _weekday;
  final DateFormat _fullDate;

  String monthName(int month) => months[month - 1];

  /// e.g. `Aprel 2026`
  String monthYear(DateTime d) => '${months[d.month - 1]} ${d.year}';

  /// «26 noyabr» / «26 ноября» / «26 November»: intl handles the AZ
  /// lower case and the RU genitive inside a sentence (D-96).
  String dayMonth(DateTime d) => _dayMonth.format(d);

  /// «cümə axşamı» / «четверг» / «Thursday».
  String weekday(DateTime d) => _weekday.format(d);

  /// «24 dekabr, cümə axşamı».
  String fullDate(DateTime d) => _fullDate.format(d);
}
