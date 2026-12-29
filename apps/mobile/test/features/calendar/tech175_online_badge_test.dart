// TECH-175 item 10: the «Online» badge shrinks instead of being cut.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/calendar/presentation/widgets/online_badge.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/widgets/visual_check.dart';
import '../../test_me.dart';

final _online = Appointment(
  id: 'a',
  clientId: 'c',
  clientName: 'Könül Rəhimova',
  clientPhone: '+994500000000',
  serviceId: null,
  serviceName: 'Manikür',
  durationMinutes: 90,
  priceAmount: '60.00',
  currency: 'AZN',
  startsAt: DateTime.utc(2026, 12, 23, 10),
  endsAt: DateTime.utc(2026, 12, 23, 11, 30),
  status: AppointmentStatus.scheduled,
  source: AppointmentSource.online,
  bookedName: 'Könül R.',
  notes: null,
);

Future<void> _pump(WidgetTester t, double width, double scale, String lang,
    ThemeMode mode,
    {bool sheet = false}) async {
  useTextScale(t, scale);
  t.view
    ..physicalSize = Size(width, 2000)
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [meOverride],
    child: MaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: mode,
      locale: Locale(lang),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: sheet
              ? AppointmentDetailSheet(
                  appointment: _online,
                  range: DateRange(
                      DateTime(2026, 12, 23), DateTime(2026, 12, 23)))
              : AppointmentCard(appointment: _online, onTap: () {}),
        ),
      ),
    ),
  ));
  await loadInter(t);
  await t.pump();
}

/// The icon and the word inside the pill, the pill inside the badges area.
void _expectWhole(WidgetTester t, String what) {
  Rect rect(Finder f) => t.getRect(f);
  final badge = find.byType(OnlineBadge);
  final pill = rect(badge).inflate(0.01);
  for (final part in [
    find.descendant(of: badge, matching: find.byType(Icon)),
    find.descendant(of: badge, matching: find.byType(RichText)).last,
  ]) {
    final r = rect(part);
    expect(pill.contains(r.topLeft) && pill.contains(r.bottomRight), isTrue,
        reason: '$what: $r outside $pill');
  }
  final area =
      rect(find.ancestor(of: badge, matching: find.byType(Wrap)).first)
          .inflate(0.01);
  expect(area.contains(pill.deflate(0.02).topLeft), isTrue, reason: what);
  expect(area.contains(pill.deflate(0.02).bottomRight), isTrue, reason: what);
}

void main() {
  setUpAll(initBakuTime);

  for (final width in [320.0, 360.0, 375.0]) {
    for (final lang in ['az', 'ru', 'en']) {
      testWidgets('175-AC58 $width $lang', (t) async {
        for (final mode in [ThemeMode.light, ThemeMode.dark]) {
          for (final scale in [1.0, 1.64, 1.94, 2.35, 3.1]) {
            await _pump(t, width, scale, lang, mode);
            final what = '$mode ×$scale';
            expect(t.takeException(), isNull, reason: what);
            _expectWhole(t, what);
          }
        }
      });
    }
  }

  testWidgets('175-AC59 the detail sheet at 320, ×3.1', (t) async {
    // A detail row (`_Row`) is wider than the sheet here, as before TECH-175
    // (TECH-170): only that error is let through.
    final errors = <String>[];
    final old = FlutterError.onError;
    FlutterError.onError = (d) => errors.add(d.toString());
    await _pump(t, 320, 3.1, 'ru', ThemeMode.light, sheet: true);
    FlutterError.onError = old;
    for (final e in errors) {
      expect(
          e,
          allOf(contains('A RenderFlex overflowed'),
              contains('appointment_detail_sheet.dart')));
    }
    expect(errors.length, lessThanOrEqualTo(1));
    _expectWhole(t, 'sheet');
  });

  testWidgets('175-AC59 393 pt, default text: the pill as before', (t) async {
    await _pump(t, 393, 1, 'az', ThemeMode.light);
    final badge = find.byType(OnlineBadge);
    final text =
        find.descendant(of: badge, matching: find.byType(RichText)).last;
    // Not scaled: painted as laid out, the pill hugs it.
    expect(t.getRect(text).width, closeTo(t.getSize(text).width, 0.01));
    expect(t.getSize(badge).width,
        closeTo(8 + 10 + 4 + t.getSize(text).width + 8, 0.01));
  });
}
