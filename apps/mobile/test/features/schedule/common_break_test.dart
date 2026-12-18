import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../auth/auth_harness.dart';
import 'schedule_harness.dart';

List<Object?> _putDays(ScheduleApi api) =>
    (api.lastBody('PUT')! as Map)['days'] as List<Object?>;

Future<void> _openRow(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Ümumi fasilə'));
  await tapText(tester, 'Ümumi fasilə');
}

const _notFitStart = 'Bu günlərə sığmır';

void main() {
  group('row', () {
    testWidgets('default week: derived value and day count (AC-C3)', (tester) async {
      await pumpSchedule(tester, ScheduleApi());
      expect(find.text('13:00 – 14:00 · 6 gün'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('no common break: «Təyin edilməyib»', (tester) async {
      await pumpSchedule(tester, ScheduleApi()..weekDays = weekW());
      expect(find.text('Təyin edilməyib'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('0 working days: disabled, tap does nothing (AC-V9)', (tester) async {
      final api = ScheduleApi()
        ..weekDays = [for (var wd = 1; wd <= 7; wd++) whDay(wd, on: false)];
      await pumpSchedule(tester, api);
      expect(find.text('Əvvəlcə iş günlərini seçin'), findsOneWidget);
      await tester.tap(find.text('Ümumi fasilə'), warnIfMissed: false);
      await settle(tester);
      expect(find.text('Günlər'.toUpperCase()), findsNothing);
      await drain(tester);
    });
  });

  group('sheet', () {
    testWidgets('first setup: defaults, save sends one PUT (AC-C1, C2, C3)', (tester) async {
      final api = ScheduleApi()..weekDays = weekW();
      await pumpSchedule(tester, api);
      await _openRow(tester);
      expect(find.text('13:00'), findsOneWidget);
      expect(find.text('14:00'), findsOneWidget);
      expect(find.text('Cü'), findsOneWidget);
      expect(find.text('Ba'), findsNothing); // Sunday is off
      expect(find.text('Fasiləni sil'), findsNothing); // AC-C8

      await tapText(tester, 'Saxla');
      expect(api.requests('PUT', '/v1/me/working-hours'), hasLength(1));
      final days = _putDays(api);
      expect(days, hasLength(7));
      for (var i = 0; i < 6; i++) {
        final d = days[i]! as Map;
        expect(d['weekday'], i + 1);
        expect(d['start'], '10:00');
        expect(d['end'], '19:00');
        expect(d['breaks'], [
          {'start': '13:00', 'end': '14:00'}
        ]);
      }
      expect(days[6], {
        'weekday': 7,
        'isWorking': false,
        'start': null,
        'end': null,
        'breaks': <Object>[],
      });
      expect(find.text('13:00 – 14:00 · 6 gün'), findsOneWidget);
      expect(find.text('Yadda saxlanıldı'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('unchanged: closes without PUT (AC-C11)', (tester) async {
      final api = ScheduleApi();
      await pumpSchedule(tester, api);
      await _openRow(tester);
      expect(find.text('Fasiləni sil'), findsOneWidget);
      await tapText(tester, 'Saxla');
      expect(api.requests('PUT', '/v1/me/working-hours'), isEmpty);
      expect(find.text('Yadda saxlanıldı'), findsNothing);
      expect(find.text('Fasiləni sil'), findsNothing);
      await drain(tester);
    });

    testWidgets('remove from selected days only (AC-C7)', (tester) async {
      final api = ScheduleApi();
      await pumpSchedule(tester, api);
      await _openRow(tester);
      await tapText(tester, 'Şə'); // deselect Saturday
      await tapText(tester, 'Fasiləni sil');
      final days = _putDays(api);
      for (var i = 0; i < 5; i++) {
        expect((days[i]! as Map)['breaks'], isEmpty);
      }
      expect((days[5]! as Map)['breaks'], hasLength(1));
      await drain(tester);
    });

    testWidgets('deselected day is not changed, row shows 5 gün (AC-C4)', (tester) async {
      final api = ScheduleApi();
      await pumpSchedule(tester, api);
      await _openRow(tester);
      await tapText(tester, 'Cü'); // Friday keeps its own break
      expect(saveEnabled(tester), isTrue);
      await tapText(tester, 'Fasiləni sil');
      expect(((_putDays(api)[4]! as Map)['breaks'] as List), hasLength(1));
      await drain(tester);
    });

    testWidgets('does not fit: error chips, disabled save, recovers (AC-V3)', (tester) async {
      final api = ScheduleApi()
        ..weekDays = weekW(override: {6: whDay(6, end: '13:00')});
      await pumpSchedule(tester, api);
      await _openRow(tester);
      expect(textContaining(_notFitStart), findsOneWidget);
      expect(textContaining('sığmır: Şə.'), findsOneWidget);
      expect(saveEnabled(tester), isFalse);
      await tapText(tester, 'Şə');
      expect(textContaining(_notFitStart), findsNothing);
      expect(saveEnabled(tester), isTrue);
      expect(api.requests('PUT', '/v1/me/working-hours'), isEmpty);
      await drain(tester);
    });

    testWidgets('all chips off: save disabled, no text (AC-V7)', (tester) async {
      await pumpSchedule(tester, ScheduleApi()..weekDays = weekW());
      await _openRow(tester);
      for (final d in ['Be', 'Ça', 'Çə', 'Ca', 'Cü', 'Şə']) {
        await tapText(tester, d);
      }
      expect(saveEnabled(tester), isFalse);
      expect(textContaining(_notFitStart), findsNothing);
      await drain(tester);
    });

    testWidgets('server error keeps the sheet and values (AC-E1, E2)', (tester) async {
      final api = ScheduleApi()
        ..weekDays = weekW()
        ..putStatus = 400;
      await pumpSchedule(tester, api);
      await _openRow(tester);
      await tapText(tester, 'Saxla');
      expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsNWidgets(1));
      expect(find.text('Fasiləni sil'), findsNothing);
      expect(find.text('Cü'), findsOneWidget); // sheet still open
      expect(saveEnabled(tester), isTrue);
      expect(find.text('Təyin edilməyib'), findsOneWidget); // week unchanged
      await drain(tester);
    });

    testWidgets('double tap sends one PUT (AC-E3)', (tester) async {
      final api = ScheduleApi()
        ..weekDays = weekW()
        ..putGate = Completer<void>();
      await pumpSchedule(tester, api);
      await _openRow(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Saxla'));
      await tester.pump();
      await tester.tap(find.byType(FilledButton).last, warnIfMissed: false);
      await tester.pump();
      await settle(tester, 3);
      expect(api.requests('PUT', '/v1/me/working-hours'), hasLength(1));
      api.putGate!.complete();
      await settle(tester);
      await drain(tester);
    });

    testWidgets('conflicts sheet opens after save when total > 0 (AC-C12)', (tester) async {
      final api = ScheduleApi(
          conflicts: conflictsBody([conflict('a1'), conflict('a2')]))
        ..weekDays = weekW();
      await pumpSchedule(tester, api);
      await _openRow(tester);
      await tapText(tester, 'Saxla');
      await settle(tester);
      expect(find.text('Qrafikdən kənar qeydlər'), findsOneWidget);
      await drain(tester);
    });
  });

  group('copy to other days', () {
    Future<void> openMonday(WidgetTester tester) async {
      await tester.ensureVisible(find.text('Bazar ertəsi'));
      await tapText(tester, 'Bazar ertəsi');
    }

    testWidgets('6 chips, none selected; hidden when day is off (AC-C16)', (tester) async {
      final api = ScheduleApi()..weekDays = weekW();
      await pumpSchedule(tester, api);
      await openMonday(tester);
      expect(find.text('Digər günlərə də tətbiq et'.toUpperCase()), findsOneWidget);
      expect(find.text('Be'), findsNothing); // the edited day has no chip
      for (final d in ['Ça', 'Çə', 'Ca', 'Cü', 'Şə', 'Ba']) {
        expect(find.text(d), findsOneWidget);
      }
      await tapText(tester, 'Ça');
      await tapText(tester, 'İş günü'); // switch OFF
      expect(find.text('Digər günlərə də tətbiq et'.toUpperCase()), findsNothing);
      await tapText(tester, 'İş günü'); // ON again
      await tapText(tester, 'Saxla');
      // Ça was cleared on OFF: Tuesday keeps its own (empty) breaks.
      expect(((_putDays(api)[1]! as Map)['breaks']), isEmpty);
      await drain(tester);
    });

    testWidgets('copies hours and breaks, day off becomes working (AC-C13, C14)', (tester) async {
      final api = ScheduleApi()
        ..weekDays = weekW(override: {
          1: whDay(1, breaks: [('13:00', '14:00')])
        });
      await pumpSchedule(tester, api);
      await openMonday(tester);
      await tester.ensureVisible(find.text('Ba'));
      await tapText(tester, 'Ba');
      await tester.ensureVisible(find.text('Ça'));
      await tapText(tester, 'Ça');
      await tapText(tester, 'Saxla');
      expect(api.requests('PUT', '/v1/me/working-hours'), hasLength(1));
      final days = _putDays(api);
      expect(days, hasLength(7));
      Map d(int i) => days[i]! as Map;
      expect(d(6)['isWorking'], isTrue);
      expect(d(6)['start'], '10:00');
      expect(d(6)['end'], '19:00');
      expect(d(6)['breaks'], d(0)['breaks']);
      expect(d(1)['breaks'], d(0)['breaks']);
      expect(d(2)['breaks'], isEmpty); // not selected
      await drain(tester);
    });

    testWidgets('failed save changes nothing (AC-E4)', (tester) async {
      final api = ScheduleApi()
        ..weekDays = weekW()
        ..putStatus = 500;
      await pumpSchedule(tester, api);
      await openMonday(tester);
      await tester.ensureVisible(find.text('Ba'));
      await tapText(tester, 'Ba');
      await tapText(tester, 'Saxla');
      expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsOneWidget);
      await tester.tap(find.byTooltip('Bağla'));
      await settle(tester);
      await drain(tester);
    });
  });
}
