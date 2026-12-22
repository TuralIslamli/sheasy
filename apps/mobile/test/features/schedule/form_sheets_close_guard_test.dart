// TECH-64 M-5 (D-156): the day off, break and common break sheets ask before
// unsaved input is lost. The slug sheet: online_booking_screen_test.dart.
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/features/schedule/presentation/break_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/common_break_sheet.dart';
import 'package:sheasy/features/schedule/presentation/day_off_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/sheet_helpers.dart';

import '../../core/widgets/unsaved_close.dart';
import '../auth/auth_harness.dart';
import 'schedule_harness.dart';

const _confirm = 'Dəyişikliklər saxlanılmasın?';

Future<ScheduleApi> _pump(WidgetTester t) async {
  final api = ScheduleApi(daysOff: [
    // Ongoing on the test «today»: the start is locked.
    dayOff('d1', '2026-11-20', '2026-12-10', label: 'Məzuniyyət'),
  ]);
  await pumpSchedule(t, api);
  return api;
}

Future<void> _wheel(WidgetTester t, String caption) async {
  await t.tap(find.text(caption).last);
  await settle(t, 8);
  await t.drag(find.byType(CupertinoPicker).last, const Offset(0, -36));
  await settle(t, 8);
}

/// name → (sheet type, open it, change something).
final _sheets = <String,
    (Type, Future<void> Function(WidgetTester), Future<void> Function(WidgetTester))>{
  'new day off': (
    DayOffEditorSheet,
    (t) async {
      await t.ensureVisible(find.text('İstirahət günü əlavə et'));
      await tapText(t, 'İstirahət günü əlavə et');
    },
    (t) async {
      await t.tap(gridDay(31));
      await settle(t, 3);
    },
  ),
  'ongoing day off': (
    DayOffEditorSheet,
    (t) async => tapText(t, '20 noyabr – 10 dekabr'),
    (t) async {
      await t.tap(gridDay(15));
      await settle(t, 3);
    },
  ),
  'break': (
    BreakEditorSheet,
    (t) async {
      await t.ensureVisible(find.text('Bazar ertəsi'));
      await tapText(t, 'Bazar ertəsi');
      await tapText(t, 'Fasilə əlavə et');
    },
    (t) => _wheel(t, 'Bitmə'),
  ),
  'common break': (
    CommonBreakSheet,
    (t) async {
      await t.ensureVisible(find.text('Ümumi fasilə'));
      await tapText(t, 'Ümumi fasilə');
    },
    (t) async {
      await t.tap(find.byType(DayChip).first);
      await settle(t, 3);
    },
  ),
};

void main() {
  for (final MapEntry(key: name, value: (type, open, change)) in _sheets.entries) {
    group(name, () {
      for (final (way, close) in sheetCloseWays) {
        testWidgets('changed → $way asks; «Geri» keeps, «Saxlama» drops',
            (t) async {
          final api = await _pump(t);
          await open(t);
          await change(t);
          await close(t);
          await settle(t);
          expect(find.text(_confirm), findsOneWidget);
          await tapText(t, 'Geri');
          expect(find.byType(type), findsOneWidget);
          await close(t);
          await settle(t);
          await tapText(t, 'Saxlama');
          await settle(t);
          expect(find.byType(type), findsNothing);
          expect(api.fake.requests.where((r) => r.method != 'GET'), isEmpty);
          await drain(t);
        });

        testWidgets('unchanged → $way closes at once', (t) async {
          await _pump(t);
          await open(t);
          await close(t);
          await settle(t);
          expect(find.text(_confirm), findsNothing);
          expect(find.byType(type), findsNothing);
          await drain(t);
        });
      }

      testWidgets('a swipe down does not close; no grab bar', (t) async {
        await _pump(t);
        await open(t);
        await swipeDown(
            t,
            find
                .descendant(of: find.byType(type), matching: find.byType(Text))
                .first);
        await settle(t);
        expect(find.byType(type), findsOneWidget);
        expect(
            find.descendant(of: find.byType(type), matching: find.byType(SheetGrabBar)),
            findsNothing);
        await drain(t);
      });
    });
  }

  testWidgets('a reverted change closes without asking', (t) async {
    await _pump(t);
    final (type, open, change) = _sheets['common break']!;
    await open(t);
    await change(t);
    await change(t);
    await t.tap(find.byTooltip('Bağla'));
    await settle(t);
    expect(find.text(_confirm), findsNothing);
    expect(find.byType(type), findsNothing);
    await drain(t);
  });

  testWidgets('«Saxlama» on the break sheet closes only it; the day keeps its changes',
      (t) async {
    await _pump(t);
    await t.ensureVisible(find.text('Bazar ertəsi'));
    await tapText(t, 'Bazar ertəsi');
    await t.tap(find.byType(Switch));
    await settle(t);
    await t.tap(find.byType(Switch));
    await settle(t);
    await _wheel(t, 'Başlama');
    await tapText(t, 'Fasilə əlavə et');
    await _wheel(t, 'Bitmə');
    await t.tap(find.byTooltip('Bağla').last);
    await settle(t);
    await tapText(t, 'Saxlama');
    await settle(t);
    expect(find.byType(BreakEditorSheet), findsNothing);
    await t.tap(find.byTooltip('Bağla'));
    await settle(t);
    expect(find.text(_confirm), findsOneWidget);
    await drain(t);
  });

  testWidgets('a successful save closes without asking', (t) async {
    final api = await _pump(t);
    final (type, open, change) = _sheets['new day off']!;
    await open(t);
    await change(t);
    await tapText(t, 'Saxla');
    await settle(t);
    expect(find.text(_confirm), findsNothing);
    expect(find.byType(type), findsNothing);
    expect(api.requests('POST', '/v1/me/days-off'), hasLength(1));
    await drain(t);
  });
}
