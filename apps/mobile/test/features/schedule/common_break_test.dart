import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/widgets/confirm_dialog.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/presentation/schedule_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';
import 'package:sheasy/features/schedule/presentation/sheet_helpers.dart';

import '../../core/widgets/visual_check.dart';
import '../auth/auth_harness.dart';
import 'schedule_harness.dart';

List<Object?> _putDays(ScheduleApi api) =>
    (api.lastBody('PUT')! as Map)['days'] as List<Object?>;

Future<void> _openRow(WidgetTester tester) async {
  await tester.ensureVisible(find.text('Ümumi fasilə'));
  await tapText(tester, 'Ümumi fasilə');
}

const _notFitStart = 'Bu günlərə sığmır';
const _orderErr = 'Başlama vaxtı bitmə vaxtından əvvəl olmalıdır';

/// Opens the «Başlama»/«Bitmə» wheel, turns the hours by [steps]
/// (positive = later) in one drag, closes the wheel.
Future<void> _wheelHours(WidgetTester tester, String caption, int steps) async {
  await tapText(tester, caption);
  await tester.drag(find.byType(CupertinoPicker).first, Offset(0, -36.0 * steps));
  await settle(tester, 8);
  await tapText(tester, caption);
}

Future<void> _confirmRemove(WidgetTester tester) async {
  await tester.tap(
      find.descendant(of: find.byType(ConfirmDialog), matching: find.text('Sil')));
  await settle(tester);
}

String _body(String days) =>
    '13:00 – 14:00 fasiləsi bu günlərdən silinəcək: $days. Bu vaxt online '
    'qeyd üçün açılacaq. Mövcud qeydlər və digər fasilələr dəyişməyəcək.';

const _sixDays = 'Be, Ça, Çə, Ca, Cü, Şə';

bool _chipSelected(WidgetTester tester, String label) =>
    tester.widget<DayChip>(find.widgetWithText(DayChip, label)).selected;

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
      await _confirmRemove(tester);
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
      await _confirmRemove(tester);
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

    testWidgets('start = end and start > end: err_hours_order, no PUT (AC-V1, V2)', (tester) async {
      final api = ScheduleApi()..weekDays = weekW();
      await pumpSchedule(tester, api);
      await _openRow(tester);
      await _wheelHours(tester, 'Başlama', 1); // 14:00 – 14:00
      expect(find.text(_orderErr), findsOneWidget);
      expect(saveEnabled(tester), isFalse);
      // Several hours in one drag land in the start field (the wheel used to
      // close after the first tick and write the rest into the end field).
      await _wheelHours(tester, 'Başlama', 2); // 16:00 – 14:00
      expect(find.text('16:00'), findsOneWidget);
      expect(find.text('14:00'), findsOneWidget);
      expect(find.text(_orderErr), findsOneWidget);
      expect(saveEnabled(tester), isFalse);
      expect(api.requests('PUT', '/v1/me/working-hours'), isEmpty);
      await drain(tester);
    });

    testWidgets('overlap with a day break: chip in error (AC-V4)', (tester) async {
      final api = ScheduleApi()
        ..weekDays = weekW(override: {1: whDay(1, breaks: [('12:30', '13:30')])});
      await pumpSchedule(tester, api);
      await _openRow(tester);
      expect(textContaining('sığmır: Be.'), findsOneWidget);
      expect(saveEnabled(tester), isFalse);
      await drain(tester);
    });

    testWidgets('4th break on a day: chip in error (AC-V6)', (tester) async {
      final api = ScheduleApi()
        ..weekDays = weekW(override: {
          1: whDay(1, breaks: [('11:00', '11:15'), ('12:00', '12:15'), ('16:00', '16:15')])
        });
      await pumpSchedule(tester, api);
      await _openRow(tester);
      expect(textContaining('sığmır: Be.'), findsOneWidget);
      expect(saveEnabled(tester), isFalse);
      await drain(tester);
    });

    testWidgets('a day that already has the default break is not an error', (tester) async {
      final api = ScheduleApi()
        ..weekDays = weekW(override: {1: whDay(1, breaks: [('13:00', '14:00')])});
      await pumpSchedule(tester, api);
      expect(find.text('Təyin edilməyib'), findsOneWidget); // AC-C10
      await _openRow(tester);
      expect(textContaining(_notFitStart), findsNothing);
      await tapText(tester, 'Saxla');
      final days = _putDays(api);
      for (var i = 0; i < 6; i++) {
        expect((days[i]! as Map)['breaks'], [
          {'start': '13:00', 'end': '14:00'}
        ]);
      }
      await drain(tester);
    });

    testWidgets('changed day is not selected and keeps its break (AC-C5)', (tester) async {
      final api = ScheduleApi()
        ..weekDays = [
          for (var wd = 1; wd <= 7; wd++)
            whDay(wd,
                on: wd <= 6,
                breaks: wd == 5 ? [('13:30', '14:30')] : [('13:00', '14:00')])
        ];
      await pumpSchedule(tester, api);
      expect(find.text('13:00 – 14:00 · 5 gün'), findsOneWidget);
      await _openRow(tester);
      for (final d in ['Be', 'Ça', 'Çə', 'Ca', 'Şə']) {
        expect(_chipSelected(tester, d), isTrue, reason: d);
      }
      expect(_chipSelected(tester, 'Cü'), isFalse);
      await _wheelHours(tester, 'Başlama', -1); // 12:00
      await _wheelHours(tester, 'Bitmə', -1); // 13:00
      await tapText(tester, 'Saxla');
      final days = _putDays(api);
      for (final i in [0, 1, 2, 3, 5]) {
        expect((days[i]! as Map)['breaks'], [
          {'start': '12:00', 'end': '13:00'}
        ]);
      }
      expect((days[4]! as Map)['breaks'], [
        {'start': '13:30', 'end': '14:30'}
      ]);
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

  group('TECH-103: remove asks first', () {
    Future<ScheduleApi> open(WidgetTester tester, {List<Object>? week}) async {
      final api = ScheduleApi()..weekDays = week;
      await pumpSchedule(tester, api);
      await _openRow(tester);
      return api;
    }

    testWidgets('AC1, AC15: the question with time and six days, no PUT',
        (tester) async {
      final api = await open(tester);
      await tapText(tester, 'Fasiləni sil');
      expect(find.text('Fasilə silinsin?'), findsOneWidget);
      expect(find.text(_body(_sixDays)), findsOneWidget);
      expectConfirmDialog(tester);
      expect(api.requests('PUT', '/v1/me/working-hours'), isEmpty);
      await drain(tester);
    });

    for (final (how, close) in <(String, Future<void> Function(WidgetTester))>[
      ('«Geri»', (t) => t.tap(find.text('Geri'))),
      ('a tap outside', (t) => t.tapAt(const Offset(5, 5))),
      ('system Back', (t) => t.binding.handlePopRoute()),
    ]) {
      testWidgets('AC2, AC15: $how → no PUT, days and time as they were',
          (tester) async {
        final api = await open(tester);
        await tapText(tester, 'Şə');
        await _wheelHours(tester, 'Bitmə', 1);
        await tapText(tester, 'Fasiləni sil');
        await close(tester);
        await settle(tester);
        expect(find.byType(ConfirmDialog), findsNothing);
        expect(api.requests('PUT', '/v1/me/working-hours'), isEmpty);
        expect(_chipSelected(tester, 'Şə'), isFalse);
        expect(_chipSelected(tester, 'Cü'), isTrue);
        expect(find.text('15:00'), findsOneWidget);
        await drain(tester);
      });
    }

    testWidgets('AC3: the saved time, only the selected days; one PUT',
        (tester) async {
      final api = await open(tester);
      await tapText(tester, 'Şə');
      await _wheelHours(tester, 'Bitmə', 1);
      await tapText(tester, 'Fasiləni sil');
      expect(find.text(_body('Be, Ça, Çə, Ca, Cü')), findsOneWidget);
      await _confirmRemove(tester);
      expect(api.requests('PUT', '/v1/me/working-hours'), hasLength(1));
      final days = _putDays(api);
      for (var i = 0; i < 5; i++) {
        expect((days[i]! as Map)['breaks'], isEmpty);
      }
      expect((days[5]! as Map)['breaks'], [
        {'start': '13:00', 'end': '14:00'}
      ]);
      await drain(tester);
    });

    testWidgets('AC4: a selected day without the break is not named',
        (tester) async {
      await open(tester, week: [
        for (var wd = 1; wd <= 7; wd++)
          whDay(wd, on: wd <= 6, breaks: wd <= 5 ? [('13:00', '14:00')] : [])
      ]);
      await tapText(tester, 'Şə');
      expect(_chipSelected(tester, 'Şə'), isTrue);
      await tapText(tester, 'Fasiləni sil');
      expect(find.text(_body('Be, Ça, Çə, Ca, Cü')), findsOneWidget);
      await drain(tester);
    });

    testWidgets('AC4: no selected day has it → no question, no PUT, closed '
        '(also on two taps)', (tester) async {
      final api = await open(tester);
      for (final d in _sixDays.split(', ')) {
        await tapText(tester, d);
      }
      await tester.tap(find.text('Fasiləni sil'));
      await tester.tap(find.text('Fasiləni sil'), warnIfMissed: false);
      await settle(tester);
      expect(find.byType(ConfirmDialog), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Ümumi fasilə'), findsOneWidget); // the screen stays
      expect(api.requests('PUT', '/v1/me/working-hours'), isEmpty);
      await drain(tester);
    });

    testWidgets('AC4: activated twice without a pointer → only the sheet '
        'closes', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester);
      for (final d in _sixDays.split(', ')) {
        await tapText(tester, d);
      }
      final node = tester.getSemantics(find.text('Fasiləni sil'));
      for (var i = 0; i < 2; i++) {
        node.owner!.performAction(node.id, SemanticsAction.tap);
      }
      await settle(tester);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Ümumi fasilə'), findsOneWidget);
      semantics.dispose();
      await drain(tester);
    });

    testWidgets('AC7: «Saxla» and remove in one frame → no question',
        (tester) async {
      final api = await open(tester);
      api.putGate = Completer<void>(); // the save stays in flight
      await tapText(tester, 'Şə');
      await _wheelHours(tester, 'Bitmə', 1);
      await tester.tap(find.widgetWithText(FilledButton, 'Saxla'));
      await tester.tap(find.text('Fasiləni sil'));
      await settle(tester);
      expect(find.byType(ConfirmDialog), findsNothing);
      api.putGate!.complete();
      await settle(tester);
      expect(api.requests('PUT', '/v1/me/working-hours'), hasLength(1));
      await drain(tester);
    });

    testWidgets('AC5: 200 → closed, «saved», «Təyin edilməyib», conflicts '
        'checked', (tester) async {
      final api = await open(tester);
      final checks =
          api.requests('GET', '/v1/me/schedule-conflicts').length;
      await tapText(tester, 'Fasiləni sil');
      await _confirmRemove(tester);
      expect(find.byType(ConfirmDialog), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('Yadda saxlanıldı'), findsOneWidget);
      expect(find.text('Təyin edilməyib'), findsOneWidget);
      expect(api.requests('GET', '/v1/me/schedule-conflicts').length,
          greaterThan(checks));
      await drain(tester);
    });

    for (final lang in ['az', 'ru', 'en']) {
      for (final dark in [false, true]) {
        testWidgets('AC12: 320, text ×2, seven days and an error, $lang, '
            'dark: $dark', (tester) async {
          final l = lookupAppLocalizations(Locale(lang));
          final api = ScheduleApi()
            ..putStatus = 400
            ..weekDays = [
              for (var wd = 1; wd <= 7; wd++)
                whDay(wd, breaks: [('13:00', '14:00')])
            ];
          await pumpAuth(tester, api.fake,
              home: const ScheduleScreen(),
              dark: dark,
              locale: Locale(lang),
              size: const Size(390, 1600),
              overrides: [
                bakuTodayProvider.overrideWithValue(testToday),
                secureCacheProvider.overrideWithValue(NoCache()),
              ]);
          await tester.ensureVisible(find.text(l.wh_common_break));
          await tapText(tester, l.wh_common_break);
          await tester.ensureVisible(find.text(l.wh_common_break_remove));
          await tapText(tester, l.wh_common_break_remove);

          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          tester.view.physicalSize = const Size(320, 568);
          await settle(tester);
          await loadInter(tester);
          Finder inDialog(String s) => find.descendant(
              of: find.byType(ConfirmDialog), matching: find.text(s));
          await tester.ensureVisible(inDialog(l.delete));
          await tester.tap(inDialog(l.delete));
          await settle(tester);
          expect(inDialog(l.error_generic), findsOneWidget);
          expectNotCut(tester, find.byType(ConfirmDialog));
          for (final button in [l.delete, l.back]) {
            await tester.ensureVisible(inDialog(button));
            await settle(tester, 3);
            expect(inDialog(button).hitTestable(), findsOneWidget);
          }
          await drain(tester);
        });
      }
    }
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
      expect(find.text('DİGƏR GÜNLƏRƏ DƏ TƏTBİQ ET'), findsOneWidget);
      expect(find.text('Be'), findsNothing); // the edited day has no chip
      for (final d in ['Ça', 'Çə', 'Ca', 'Cü', 'Şə', 'Ba']) {
        expect(find.text(d), findsOneWidget);
      }
      await tapText(tester, 'Ça');
      await tapText(tester, 'İş günü'); // switch OFF
      expect(find.text('DİGƏR GÜNLƏRƏ DƏ TƏTBİQ ET'), findsNothing);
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

    testWidgets('copy replaces the target day breaks (AC-C15)', (tester) async {
      final api = ScheduleApi()
        ..weekDays = weekW(override: {
          1: whDay(1, breaks: [('13:00', '14:00')]),
          2: whDay(2, breaks: [('11:00', '11:15'), ('16:00', '16:30')]),
        });
      await pumpSchedule(tester, api);
      await openMonday(tester);
      await tester.ensureVisible(find.text('Ça'));
      await tapText(tester, 'Ça');
      await tapText(tester, 'Saxla');
      expect((_putDays(api)[1]! as Map)['breaks'], [
        {'start': '13:00', 'end': '14:00'}
      ]);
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
