// TECH-151: «Gün / Tarix aralığı» — colours of the chosen segment and the
// height of the touch zone.
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/schedule/presentation/day_off_editor_sheet.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/widgets/visual_check.dart';
import '../calendar/appointments_harness.dart';

Future<List<String>> _open(WidgetTester t,
    {String lang = 'az',
    double width = 393,
    double scale = 1,
    bool dark = false,
    AppointmentsApi? api}) async {
  useTextScale(t, scale);
  await pumpScreen(t,
      api: api ?? AppointmentsApi([]),
      home: Builder(
          builder: (context) => TextButton(
              onPressed: () => showDayOffEditorSheet(context),
              child: const Text('open'))),
      locale: Locale(lang),
      dark: dark,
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

Finder _plate(String label) =>
    find.ancestor(of: _label(label), matching: find.byType(Container)).first;

Finder _track(String label) =>
    find.ancestor(of: _label(label), matching: find.byType(Container)).at(1);

void _expectChosen(WidgetTester t, List<String> labels, int chosen) {
  final context = t.element(find.byType(DayOffEditorSheet));
  final tk = context.tokens;
  final dark = Theme.of(context).brightness == Brightness.dark;
  final track =
      (t.widget<Container>(_track(labels[0])).decoration! as BoxDecoration)
          .color!;
  for (var i = 0; i < 2; i++) {
    final box =
        t.widget<Container>(_plate(labels[i])).decoration! as BoxDecoration;
    final text = textColor(t, _label(labels[i]));
    if (i == chosen) {
      expect(box.color, tk.accentFill);
      expect((box.border! as Border).top.color, tk.accentFill);
      expect(text, tk.textOnAccent);
      expect(contrast(text, box.color!, track), greaterThanOrEqualTo(4.5));
    } else {
      expect(box.color, isNull);
      expect((box.border! as Border).top.color, Colors.transparent);
      expect(text, dark ? tk.textSecondary : tk.textPrimary);
      expect(contrast(text, track, track), greaterThanOrEqualTo(4.5));
    }
  }
}

void main() {
  setUpAll(initBakuTime);

  for (final dark in [false, true]) {
    testWidgets('151-AC6: colours, dark: $dark', (t) async {
      final labels = await _open(t, dark: dark);
      _expectChosen(t, labels, 0);
      await t.tap(_label(labels[1]));
      await t.pumpAndSettle();
      _expectChosen(t, labels, 1);
    });
  }

  for (final lang in ['az', 'ru', 'en']) {
    for (final width in [320.0, 375.0, 393.0]) {
      for (final scale in [1.0, 1.5, 2.0]) {
        for (final dark in [false, true]) {
          testWidgets(
              '151-AC7: zone, $lang, $width, ${scale}x, dark: $dark', (t) async {
            final semantics = t.ensureSemantics();
            final labels = await _open(t,
                lang: lang, width: width, scale: scale, dark: dark);
            final track = t.getRect(_track(labels[0]));
            expect(track.height, closeTo(max(44, 20 * scale + 14), 0.01));
            expect(t.getSize(_plate(labels[0])).height,
                closeTo(max(36, 20 * scale + 6), 0.01));
            expect(t.getSemantics(_label(labels[0])).rect.height,
                closeTo(track.height, 0.01));
            for (final (i, y) in [(1, track.top + 1), (0, track.bottom - 1)]) {
              await t.tapAt(Offset(t.getCenter(_label(labels[i])).dx, y));
              await t.pumpAndSettle();
              _expectChosen(t, labels, i);
            }
            semantics.dispose();
          });
        }
      }
    }
  }

  testWidgets('151-AC8: saving — no change, disabled', (t) async {
    final semantics = t.ensureSemantics();
    final api = AppointmentsApi([]);
    final labels = await _open(t, api: api);
    api.holdWrites = Completer<void>();
    await t.tap(find.text('Saxla'));
    await t.pump();
    await t.tap(_label(labels[1]), warnIfMissed: false);
    await t.pump();
    _expectChosen(t, labels, 0);
    expect(t.getSemantics(_label(labels[1])),
        containsSemantics(isButton: true, hasEnabledState: true, isEnabled: false));
    api.holdWrites!.complete();
    await t.pumpAndSettle(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 30));
    semantics.dispose();
  });
}
