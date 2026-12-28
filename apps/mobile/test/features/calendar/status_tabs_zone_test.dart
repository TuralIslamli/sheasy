// TECH-151: the status filter — label colours and the height of its touch zone.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_empty_state.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_hours_row.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_summary.dart';
import 'package:sheasy/features/calendar/presentation/widgets/status_tabs.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/widgets/visual_check.dart';
import 'appointments_harness.dart';

Future<List<String>> _open(WidgetTester t,
    {String lang = 'az',
    double width = 393,
    double scale = 1,
    bool dark = false}) async {
  useTextScale(t, scale);
  await pumpScreen(t,
      api: AppointmentsApi([]),
      home: CalendarScreen(clock: DateTime(2026, 4, 23, 10)),
      locale: Locale(lang),
      dark: dark,
      size: Size(width, 844));
  await loadInter(t);
  await t.pumpAndSettle();
  final l = lookupAppLocalizations(Locale(lang));
  return [l.cal_filter_all, l.cal_status_completed, l.cal_status_scheduled];
}

Finder _label(String label) => find.descendant(
    of: find.byType(StatusTabs), matching: find.text(label));

Finder _zone(String label) => find
    .ancestor(of: _label(label), matching: find.byType(GestureDetector))
    .first;

Finder _plate(String label) => find.ancestor(
    of: _label(label), matching: find.byType(AnimatedContainer));

Finder get _track => find.descendant(
    of: find.byType(StatusTabs),
    matching: find.byWidgetPredicate((w) =>
        w is Container &&
        w.decoration is BoxDecoration &&
        (w.decoration! as BoxDecoration).borderRadius ==
            BorderRadius.circular(12)));

void _expectColors(WidgetTester t, List<String> labels, int selected) {
  final context = t.element(find.byType(StatusTabs));
  final dark = context.isDark;
  final track = context.buttonBg;
  for (var i = 0; i < 3; i++) {
    final color = textColor(t, _label(labels[i]));
    if (i == selected) {
      expect(color, AppColors.white);
      expect(
          (t.widget<AnimatedContainer>(_plate(labels[i])).decoration!
                  as BoxDecoration)
              .color,
          const Color(0xFF155DFC));
    } else {
      expect(color, dark ? context.textSecondary : context.textPrimary);
      expect(contrast(color, track, context.screenBg),
          greaterThanOrEqualTo(4.5));
    }
  }
}

void main() {
  setUpAll(initBakuTime);

  for (final dark in [false, true]) {
    testWidgets('151-AC1 AC2: label colours, dark: $dark', (t) async {
      final labels = await _open(t, dark: dark);
      _expectColors(t, labels, 0);
      await t.tap(_label(labels[1]));
      await t.pumpAndSettle();
      _expectColors(t, labels, 1);
    });
  }

  for (final lang in ['az', 'ru', 'en']) {
    for (final width in [320.0, 375.0, 393.0]) {
      for (final scale in [1.0, 1.5, 2.0]) {
        for (final dark in [false, true]) {
          testWidgets(
              '151-AC3 AC5: zone, $lang, $width, ${scale}x, dark: $dark',
              (t) async {
            final semantics = t.ensureSemantics();
            final labels = await _open(t,
                lang: lang, width: width, scale: scale, dark: dark);
            final segment = 16 + 16 * scale;
            final zone = segment + 8 + (dark ? 0 : 2) + 4;
            for (final label in labels) {
              expect(t.getSize(_zone(label)).height, closeTo(zone, 0.01));
              expect(t.getSize(_plate(label)).height, closeTo(segment, 0.01));
              final node = t.getSemantics(_label(label));
              expect(node.rect.height, greaterThanOrEqualTo(44));
              expect(node.rect.height, closeTo(zone, 0.01));
            }
            // 12 seen above and below the track.
            final track = t.getRect(_track);
            final above = find.byType(DayHoursRow).evaluate().isEmpty
                ? find.byType(DaySummary)
                : find.byType(DayHoursRow);
            expect(track.top - t.getRect(above).bottom, closeTo(12, 0.01));
            expect(
                t.getRect(find.byType(CalendarEmptyState)).top - track.bottom,
                closeTo(12, 0.01));
            // A tap 1 pt inside either edge of the zone.
            var r = t.getRect(_zone(labels[2]));
            await t.tapAt(Offset(r.center.dx, r.top + 1));
            await t.pumpAndSettle();
            _expectColorsSelected(t, labels, 2);
            r = t.getRect(_zone(labels[0]));
            await t.tapAt(Offset(r.center.dx, r.bottom - 1));
            await t.pumpAndSettle();
            _expectColorsSelected(t, labels, 0);
            expect(t.takeException(), isNull);
            semantics.dispose();
          });
        }
      }
    }
  }

  for (final dark in [false, true]) {
    testWidgets('151-AC4: text 80 %, dark: $dark', (t) async {
      final labels = await _open(t, scale: .8, dark: dark);
      for (final label in labels) {
        expect(t.getSize(_zone(label)).height, greaterThanOrEqualTo(44));
        expect(t.getSize(_plate(label)).height,
            closeTo(16 + 16 * .8, 1));
      }
      expect(t.getSize(_track).height, lessThan(44));
    });
  }
}

void _expectColorsSelected(WidgetTester t, List<String> labels, int selected) {
  expect(textColor(t, _label(labels[selected])), AppColors.white);
}
