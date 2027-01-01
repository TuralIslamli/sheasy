// UI-24 rule 8 / D1: every way of closing DayEditorSheet with unsaved changes
// asks «Dəyişikliklər saxlanılmasın?»; nothing changed -> closes silently.
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' show Switch;
import 'package:flutter_test/flutter_test.dart';

import '../auth/auth_harness.dart';
import 'conflicts_test.dart' show saveDayOff31;
import 'schedule_harness.dart';

const _confirm = 'Dəyişikliklər saxlanılmasın?';

Future<void> _open(WidgetTester tester, {bool change = true}) async {
  await pumpSchedule(tester, ScheduleApi());
  await tester.ensureVisible(find.text('Bazar ertəsi'));
  await tapText(tester, 'Bazar ertəsi');
  if (!change) return;
  // Start 10:00 -> 09:00.
  await tapText(tester, 'Başlama');
  await tester.drag(find.byType(CupertinoPicker).first, const Offset(0, 36));
  await settle(tester, 8);
  await tapText(tester, 'Başlama');
}

Future<void> _fling(WidgetTester tester) async {
  await tester.fling(find.text('Bazar ertəsi').last, const Offset(0, 800), 3000);
  await settle(tester);
}

bool _sheetOpen() => find.text('İş günü').evaluate().isNotEmpty;

void main() {
  group('with changes -> unsaved_confirm', () {
    testWidgets('close button X', (tester) async {
      await _open(tester);
      await tester.tap(find.byTooltip('Bağla'));
      await settle(tester);
      expect(find.text(_confirm), findsOneWidget);
      await drain(tester);
    });

    testWidgets('drag the sheet down', (tester) async {
      await _open(tester);
      await _fling(tester);
      expect(find.text(_confirm), findsOneWidget);
      expect(_sheetOpen(), isTrue);
      await drain(tester);
    });

    testWidgets('system back', (tester) async {
      await _open(tester);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text(_confirm), findsOneWidget);
      await drain(tester);
    });

    testWidgets('X then «Saxlama» closes the sheet', (tester) async {
      await _open(tester);
      await tester.tap(find.byTooltip('Bağla'));
      await settle(tester);
      await tapText(tester, 'Saxlama');
      await settle(tester);
      expect(_sheetOpen(), isFalse);
      await drain(tester);
    });
  });

  group('nothing changed -> closes without dialog', () {
    testWidgets('close button X', (tester) async {
      await _open(tester, change: false);
      await tester.tap(find.byTooltip('Bağla'));
      await settle(tester);
      expect(find.text(_confirm), findsNothing);
      expect(_sheetOpen(), isFalse);
      await drain(tester);
    });

    testWidgets('drag the sheet down', (tester) async {
      await _open(tester, change: false);
      await _fling(tester);
      expect(find.text(_confirm), findsNothing);
      expect(_sheetOpen(), isFalse);
      await drain(tester);
    });

    testWidgets('system back', (tester) async {
      await _open(tester, change: false);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text(_confirm), findsNothing);
      expect(_sheetOpen(), isFalse);
      await drain(tester);
    });
  });

  // QA (Idrak): gaps from rule 8 — tap outside, save flow, other SheetHeader sheets.
  group('QA extra', () {
    testWidgets('with changes: tap outside -> dialog, sheet stays', (tester) async {
      await _open(tester);
      await tester.tapAt(const Offset(195, 5));
      await settle(tester);
      expect(find.text(_confirm), findsOneWidget);
      expect(_sheetOpen(), isTrue);
      await drain(tester);
    });

    testWidgets('nothing changed: tap outside closes silently', (tester) async {
      await _open(tester, change: false);
      await tester.tapAt(const Offset(195, 5));
      await settle(tester);
      expect(find.text(_confirm), findsNothing);
      expect(_sheetOpen(), isFalse);
      await drain(tester);
    });

    testWidgets('change then revert -> X closes silently', (tester) async {
      await _open(tester, change: false);
      await tester.tap(find.byType(Switch));
      await settle(tester);
      await tester.tap(find.byType(Switch));
      await settle(tester);
      await tester.tap(find.byTooltip('Bağla'));
      await settle(tester);
      expect(find.text(_confirm), findsNothing);
      expect(_sheetOpen(), isFalse);
      await drain(tester);
    });

    testWidgets('with changes: «Saxla» saves and closes without dialog',
        (tester) async {
      final api = ScheduleApi();
      await pumpSchedule(tester, api);
      await tester.ensureVisible(find.text('Bazar ertəsi'));
      await tapText(tester, 'Bazar ertəsi');
      await tester.tap(find.byType(Switch));
      await settle(tester);
      await tapText(tester, 'Saxla');
      await settle(tester);
      expect(find.text(_confirm), findsNothing);
      expect(_sheetOpen(), isFalse);
      expect(api.fake.requests.where((r) => r.method == 'PUT'), hasLength(1));
      await drain(tester);
    });

    testWidgets('break editor X closes only the break editor, no dialog',
        (tester) async {
      await _open(tester, change: false);
      await tester.ensureVisible(find.text('Fasilə əlavə et'));
      await tapText(tester, 'Fasilə əlavə et');
      expect(find.byTooltip('Bağla'), findsNWidgets(2));
      await tester.tap(find.byTooltip('Bağla').last);
      await settle(tester);
      expect(find.text(_confirm), findsNothing);
      expect(find.byTooltip('Bağla'), findsOneWidget);
      expect(_sheetOpen(), isTrue);
      await drain(tester);
    });

    testWidgets('conflicts sheet X closes it', (tester) async {
      final api = ScheduleApi(conflicts: conflictsBody([conflict('a1')]));
      await pumpSchedule(tester, api);
      await saveDayOff31(tester);
      expect(find.text('Qrafikdən kənar qeydlər'), findsOneWidget);
      await tester.tap(find.byTooltip('Bağla'));
      await settle(tester);
      expect(find.text('Qrafikdən kənar qeydlər'), findsNothing);
      expect(find.text(_confirm), findsNothing);
      await drain(tester);
    });
  });
}
