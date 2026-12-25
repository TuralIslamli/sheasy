// TECH-149: «Gün / Tarix aralığı» labels stay on one line with large text.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/schedule/presentation/day_off_editor_sheet.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/widgets/visual_check.dart';
import '../calendar/appointments_harness.dart';

Future<List<String>> _open(
    WidgetTester t, String lang, double width, double scale) async {
  useTextScale(t, scale);
  await pumpScreen(t,
      api: AppointmentsApi([]),
      home: Builder(
          builder: (context) => TextButton(
              onPressed: () => showDayOffEditorSheet(context),
              child: const Text('open'))),
      locale: Locale(lang),
      size: Size(width, 844));
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
  await loadInter(t);
  await t.pumpAndSettle();
  final l = lookupAppLocalizations(Locale(lang));
  return [l.days_off_mode_day, l.days_off_mode_range];
}

Finder _label(String label) => find.descendant(
    of: find.byType(DayOffEditorSheet), matching: find.text(label));

/// The segment plate is the nearest box around its label.
Finder _segment(String label) =>
    find.ancestor(of: _label(label), matching: find.byType(Container)).first;

/// AC9: only [selected] is marked, both are buttons.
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
        testWidgets('AC4 AC6: $lang, $width, ${scale}x', (t) async {
          final labels = await _open(t, lang, width, scale);

          for (final label in labels) {
            expectOneLine(t, _label(label), label);
            expectOneLineInside(t, _label(label), _segment(label));
            final segment = t.getRect(_segment(label));
            final text = t.getRect(_label(label));
            expect(text.left - segment.left, greaterThanOrEqualTo(3.99));
            expect(segment.right - text.right, greaterThanOrEqualTo(3.99));
            // One line of 20, 2 above and below, the border.
            expect(segment.height, closeTo(max(36, 20 * scale + 6), 0.01));
          }
          final k = expectOneLabelSize(
              t,
              [for (final l in labels) _label(l)],
              (l) => find.ancestor(of: l, matching: find.byType(Container)).first,
              border: 1);
          expect(14 * scale * k, greaterThanOrEqualTo(14));
          if (scale == 1) expect(k, 1);
          final control = find
              .ancestor(
                  of: _label(labels[0]), matching: find.byType(Container))
              .at(1);
          expect(t.getSize(control).height,
              closeTo(max(44, 20 * scale + 14), 0.01));
          expect(t.takeException(), isNull);

          for (final label in [labels[1], labels[0]]) {
            final r = t.getRect(_segment(label));
            await t.tapAt(Offset(r.left + 2, r.center.dy));
            await t.pumpAndSettle();
            _expectSelected(t, labels, label);
          }
        });
      }
    }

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
