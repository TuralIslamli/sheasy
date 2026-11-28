import 'package:sheasy/l10n/app_localizations.dart';

/// Localized weekday / month names for the calendar, sourced from the ARB
/// files so AZ/RU/EN all render correctly (no hardcoded names in widgets).
class CalendarLabels {
  final List<String> weekdaysShort;
  final List<String> months;

  CalendarLabels(AppLocalizations l10n)
      : weekdaysShort = l10n.cal_weekday_short.split(','),
        months = l10n.cal_month_names.split(',');

  String monthName(int month) => months[month - 1];

  /// e.g. `Aprel 2026`
  String monthYear(DateTime d) => '${months[d.month - 1]} ${d.year}';

  /// e.g. `23 Aprel`
  String dayMonth(DateTime d) => '${d.day} ${months[d.month - 1]}';
}
