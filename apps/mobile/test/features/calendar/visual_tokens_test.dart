import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_models.dart' as models;
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_summary.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/widgets/visual_check.dart';
import '../../test_me.dart';
import 'appointments_harness.dart' show appt;

/// TECH-77: colours of the calendar pieces against the spec, both themes.
void main() {
  setUpAll(initBakuTime);

  Appointment item(String status) => Appointment.fromApi(models.Appointment.fromJson(appt(
      id: status,
      startsAt: '2026-04-23T06:00:00Z',
      endsAt: '2026-04-23T07:00:00Z',
      durationMinutes: 60,
      source: 'online',
      status: status)));

  Future<void> pump(WidgetTester t, Widget home,
      {required bool dark,
      Locale locale = const Locale('az'),
      double width = 393,
      List<Override> overrides = const []}) async {
    t.view
      ..physicalSize = Size(width, 1600)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [meOverride, ...overrides],
      child: MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SingleChildScrollView(child: home)),
      ),
    ));
    await loadInter(t);
  }

  Widget cards() => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          for (final s in statusLabels.keys) AppointmentCard(appointment: item(s), onTap: () {}),
        ]),
      );

  for (final dark in [false, true]) {
    final accent = Color(dark ? 0xFF51A2FF : 0xFF1A56DB);
    final info = Color(dark ? 0x331C398E : 0xFFDBEAFE);
    final raised = Color(dark ? 0xFF1E2939 : 0xFFF3F4F6);
    final primary = Color(dark ? 0xFFF3F4F6 : 0xFF111827);

    group('item 2, dark: $dark', () {
      testWidgets('card pills and initials', (t) async {
        await pump(t, cards(), dark: dark);
        expectStatusPills(t, dark: dark);
        expectPill(t, find.text('10:00 – 11:00').first, accent, info, dark: dark);
        expectPill(t, find.text('Online').first, accent, info, dark: dark);
        expectPill(t, find.text('1 saat').first, primary, raised, dark: dark);
        expectPill(t, find.text('KR').first, primary, raised, dark: dark);
        for (final icon in [LucideIcons.clock, LucideIcons.globe]) {
          expect(t.widget<Icon>(find.byIcon(icon).first).color, accent);
        }
      });

      testWidgets('detail sheet', (t) async {
        for (final s in statusLabels.keys) {
          await pump(
              t,
              AppointmentDetailSheet(
                  key: ValueKey(s),
                  appointment: item(s),
                  // Never loads: the sheet shows what the list gave it.
                  range: DateRange(DateTime(2026, 4, 20), DateTime(2026, 4, 26)),
                  clock: DateTime.utc(2026, 4, 1)),
              dark: dark);
          expectStatusPills(t, dark: dark, only: s);
          expectPill(t, find.text('Online'), accent, info, dark: dark);
          expectPill(t, find.text('KR'), primary, raised, dark: dark);
        }
      });

      testWidgets('today mark', (t) async {
        final day = DateTime(2026, 4, 23);
        await pump(t, DaySummary(selectedDay: day, today: day, count: 1, onAddTap: () {}),
            dark: dark);
        expectPill(t, find.text('●'), accent, Color(dark ? 0x4D1C398E : 0xFFDBEAFE),
            dark: dark, atLeast: 3);
      });
    });
  }

  for (final locale in AppLocalizations.supportedLocales) {
    for (final width in [320.0, 393.0]) {
      testWidgets('cards do not overflow: $locale, $width', (t) async {
        await pump(t, cards(), dark: false, locale: locale, width: width);
        expect(t.takeException(), isNull);
      });
    }
  }
}
