import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/l10n/app_localizations.dart';

void main() {
  setUpAll(initializeDateFormatting);

  test('dayMonth: AZ lower case, RU genitive, EN (D-96)', () {
    String f(String locale) => CalendarLabels(lookupAppLocalizations(Locale(locale)))
        .dayMonth(DateTime(2026, 11, 26));
    expect(f('az'), '26 noyabr');
    expect(f('ru'), '26 ноября');
    expect(f('en'), '26 November');
  });

  test('cal_count_unit: RU plural forms (TECH-76)', () {
    String f(String locale, int n) =>
        lookupAppLocalizations(Locale(locale)).cal_count_unit(n);
    expect([for (final n in [0, 1, 2, 5, 11, 21]) f('ru', n)], [
      '0 записей', '1 запись', '2 записи', '5 записей', '11 записей', '21 запись',
    ]);
    expect(f('az', 1), '1 qeyd');
    expect(f('en', 5), '5 appt.');
  });
}
