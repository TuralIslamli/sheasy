// TECH-149: the status filter labels stay on one line with large text.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/status_tabs.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/widgets/visual_check.dart';
import 'appointments_harness.dart';

Future<List<String>> _open(
    WidgetTester t, String lang, double width, double scale) async {
  useTextScale(t, scale);
  await pumpScreen(t,
      api: AppointmentsApi([]),
      home: CalendarScreen(clock: DateTime(2026, 4, 23, 10)),
      locale: Locale(lang),
      size: Size(width, 844));
  await loadInter(t);
  await t.pumpAndSettle();
  final l = lookupAppLocalizations(Locale(lang));
  return [l.cal_filter_all, l.cal_status_completed, l.cal_status_scheduled];
}

Finder _label(String label) => find.descendant(
    of: find.byType(StatusTabs), matching: find.text(label));

Finder _segment(String label) => find.ancestor(
    of: _label(label), matching: find.byType(AnimatedContainer));

/// AC9: only [selected] is marked, all three are buttons.
void _expectSelected(WidgetTester t, List<String> labels, String selected) {
  for (final label in labels) {
    expect(
        t.getSemantics(_label(label)),
        containsSemantics(
            label: label, isButton: true, isSelected: label == selected));
  }
}

void main() {
  setUpAll(initBakuTime);

  for (final lang in ['az', 'ru', 'en']) {
    for (final width in [320.0, 375.0, 393.0, 430.0]) {
      for (final scale in [1.0, 1.5, 2.0]) {
        testWidgets('AC1–AC5: $lang, $width, ${scale}x', (t) async {
          final labels = await _open(t, lang, width, scale);
          final heights = <double>{};

          for (final label in labels) {
            expectOneLine(t, _label(label), label);
            expectOneLineInside(t, _label(label), _segment(label));
            final segment = t.getRect(_segment(label));
            final text = t.getRect(_label(label));
            expect(text.left - segment.left, greaterThanOrEqualTo(3.99));
            expect(segment.right - text.right, greaterThanOrEqualTo(3.99));
            heights.add(segment.height);
          }
          expectNotCut(t, find.byType(StatusTabs));
          expect(heights, hasLength(1));
          expect(heights.single, closeTo(16 + 16 * scale, 0.01));
          final k = expectOneLabelSize(t, [for (final l in labels) _label(l)],
              (l) => find.ancestor(of: l, matching: find.byType(AnimatedContainer)));
          expect(12 * scale * k, greaterThanOrEqualTo(12));
          if (scale == 1) expect(k, 1);
          expect(t.takeException(), isNull);

          // A tap at the edge of a segment, outside its label.
          for (final label in [labels[2], labels[0]]) {
            final r = t.getRect(_segment(label));
            await t.tapAt(Offset(r.left + 1, r.top + 1.5));
            await t.pumpAndSettle();
            _expectSelected(t, labels, label);
          }
        });
      }
    }
  }

  testWidgets('D-302: bold text of the system is one size too', (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(boldText: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final labels = await _open(t, 'az', 320, 2);
    expectOneLabelSize(t, [for (final l in labels) _label(l)],
        (l) => find.ancestor(of: l, matching: find.byType(AnimatedContainer)));
  });

  for (final lang in ['az', 'ru', 'en']) {
    testWidgets('AC7 AC9: $lang, 320, 2x semantics', (t) async {
      final handle = t.ensureSemantics();
      final labels = await _open(t, lang, 320, 2);
      _expectSelected(t, labels, labels[0]);
      // Each label is read once.
      final read = [
        for (final n in t.semantics.simulatedAccessibilityTraversal()) n.label
      ];
      for (final label in labels) {
        expect(read.where((s) => s.contains(label)), [label]);
      }
      await t.tap(_label(labels[1]));
      await t.pumpAndSettle();
      _expectSelected(t, labels, labels[1]);
      handle.dispose();
    });
  }
}
