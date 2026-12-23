import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/l10n/app_localizations.dart';

void main() {
  final ru = lookupAppLocalizations(const Locale('ru'));
  final en = lookupAppLocalizations(const Locale('en'));

  test('TECH-80: no «#» in any arb value', () {
    for (final lang in ['az', 'ru', 'en']) {
      final arb = jsonDecode(File('lib/l10n/intl_$lang.arb').readAsStringSync())
          as Map<String, dynamic>;
      for (final MapEntry(:key, :value) in arb.entries) {
        if (value is String) {
          expect(value, isNot(contains('#')), reason: '$lang $key');
        }
      }
    }
  });

  test('«e-mail» and the seconds of the resend do not break between lines', () {
    for (final lang in ['az', 'ru', 'en']) {
      final arb = jsonDecode(File('lib/l10n/intl_$lang.arb').readAsStringSync())
          as Map<String, dynamic>;
      for (final MapEntry(:key, :value) in arb.entries) {
        if (value is String) {
          expect(value, isNot(matches(RegExp('e-(mail|po)', caseSensitive: false))),
              reason: '$lang $key: use \\u2011');
        }
      }
      expect(arb['code_resend_in'], contains('{seconds}\u00a0'));
    }
  });

  test('TECH-80: plural texts carry the number', () {
    for (final (n, days) in [(1, '1 день'), (4, '4 дня'), (5, '5 дней')]) {
      expect(ru.wh_common_break_days('13:00', '14:00', n), '13:00 – 14:00 · $days');
    }
    expect(en.wh_common_break_days('13:00', '14:00', 1), endsWith('1 day'));
    expect(en.wh_common_break_days('13:00', '14:00', 4), endsWith('4 days'));
    for (final l in [ru, en]) {
      for (final n in [1, 2, 5]) {
        expect(l.calendar_day_off_info(n), allOf(contains('$n '), isNot(contains('#'))));
      }
    }
    expect(en.err_otp_attempts_left(1), 'Incorrect code. 1 attempt left');
    expect(en.err_otp_attempts_left(2), 'Incorrect code. 2 attempts left');
  });
}
