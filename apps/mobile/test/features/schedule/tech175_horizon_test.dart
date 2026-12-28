// TECH-175 item 1: hours on a date past the online-booking window.
import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../test_me.dart';
import '../auth/auth_harness.dart';
import 'schedule_harness.dart';
import 'special_day_harness.dart';

/// 28.12.2026 in Baku, noon.
final _noon = DateTime.parse('2026-12-28T12:00+04:00').toLocal();

/// Saves shorter hours on [date] (its hours are the week's).
Future<void> _save(WidgetTester t, DateTime date,
    {String lang = 'az', MeResponse? me, bool close = false}) async {
  final l = lookupAppLocalizations(Locale(lang));
  await openDate(t, ScheduleApi(), date, me: me, locale: Locale(lang));
  if (close) {
    await toggleWorking(t);
  } else {
    await moveHour(t, l.wh_end, -2);
  }
  await tapText(t, l.save);
}

void _on(String name, DateTime now, Future<void> Function(WidgetTester) body) =>
    testWidgets(name, (t) => withClock(Clock(() => now), () => body(t)));

void main() {
  final az = lookupAppLocalizations(const Locale('az'));
  // Thursdays and other working days by the week.
  final plus30 = DateTime(2027, 1, 27);
  final plus31 = DateTime(2027, 1, 28);

  for (final lang in ['az', 'ru', 'en']) {
    for (final date in [plus31, DateTime(2027, 3, 11)]) {
      _on('175-AC1 $lang $date', _noon, (t) async {
        final l = lookupAppLocalizations(Locale(lang));
        await _save(t, date, lang: lang);
        expect(find.text(l.special_saved_later), findsOneWidget);
        expect(find.text(l.special_saved), findsNothing);
        await drain(t);
      });
    }
  }

  for (final date in [plus30, DateTime(2026, 12, 28)]) {
    _on('175-AC2 $date', _noon, (t) async {
      await _save(t, date);
      expect(find.text(az.special_saved), findsOneWidget);
      await drain(t);
    });
  }

  _on('175-AC3 not ready', _noon, (t) async {
    await _save(t, plus31,
        me: onboardedMe.copyWith(
            bookingReadiness:
                const BookingReadiness(ready: false, missing: ['services'])));
    expect(find.text(az.saved), findsOneWidget);
    await drain(t);
  });

  _on('175-AC3 no profile', _noon, (t) async {
    await openDate(t, ScheduleApi(), plus31,
        overrides: [currentMeProvider.overrideWith((ref) => null)]);
    await moveHour(t, az.wh_end, -2);
    await tapText(t, az.save);
    expect(find.text(az.saved), findsOneWidget);
    await drain(t);
  });

  _on('175-AC3 closed date', _noon, (t) async {
    await _save(t, plus31, close: true);
    expect(find.text(az.saved), findsOneWidget);
    await drain(t);
  });

  // Opened on the 28th, saved on the 29th: the new day counts.
  testWidgets('175 item 1: midnight in Baku with the sheet open', (t) async {
    var now = DateTime.parse('2026-12-28T23:59+04:00').toLocal();
    await withClock(Clock(() => now), () async {
      await openDate(t, ScheduleApi(), plus31);
      await moveHour(t, az.wh_end, -2);
      now = now.add(const Duration(minutes: 2));
      await tapText(t, az.save);
      expect(find.text(az.special_saved), findsOneWidget);
      await drain(t);
    });
  });

  // 20:30 UTC is already the 29th in Baku.
  for (final (date, later) in [(plus31, false), (DateTime(2027, 1, 29), true)]) {
    _on('175-AC4 $date', DateTime.parse('2026-12-28T20:30Z').toLocal(),
        (t) async {
      await _save(t, date);
      expect(find.text(later ? az.special_saved_later : az.special_saved),
          findsOneWidget);
      await drain(t);
    });
  }
}
