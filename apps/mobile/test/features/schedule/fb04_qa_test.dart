// FB-04 QA (Idrak): ACs not covered by common_break_test.dart.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../auth/auth_harness.dart';
import 'schedule_harness.dart';

const _put = '/v1/me/working-hours';
const _err = 'Xəta baş verdi. Yenidən cəhd edin';

List<Map> _days(ScheduleApi api) =>
    ((api.lastBody('PUT')! as Map)['days'] as List).cast<Map>();

Future<void> _wheelHours(WidgetTester tester, String caption, int steps) async {
  await tapText(tester, caption);
  await tester.drag(
      find.byType(CupertinoPicker).first, Offset(0, -36.0 * steps));
  await settle(tester, 8);
  await tapText(tester, caption);
}

Future<void> _openDay(WidgetTester tester, String name) async {
  await tester.ensureVisible(find.text(name));
  await tapText(tester, name);
}

Future<void> _tapChip(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label));
  await tapText(tester, label);
}

void main() {
  testWidgets(
      'AC-C4: Friday changed in its own sheet -> only weekday 5 changes, row 5 gün',
      (tester) async {
    final api = ScheduleApi(); // Mon–Sat 10–19, break 13–14
    await pumpSchedule(tester, api);
    expect(find.text('13:00 – 14:00 · 6 gün'), findsOneWidget);
    await _openDay(tester, 'Cümə');
    await tester.tap(find.byTooltip('Fasiləni sil 13:00\u00a0–\u2060\u00a014:00'));
    await settle(tester);
    await tapText(tester, 'Saxla');
    final days = _days(api);
    expect(api.requests('PUT', _put), hasLength(1));
    for (final i in [0, 1, 2, 3, 5]) {
      expect(
          days[i]['breaks'],
          [
            {'start': '13:00', 'end': '14:00'}
          ],
          reason: 'weekday ${i + 1}');
    }
    expect(days[4]['breaks'], isEmpty);
    await settle(tester);
    expect(find.text('13:00 – 14:00 · 5 gün'), findsOneWidget);
    await drain(tester);
  });

  testWidgets('AC-C9 row: tie -> earliest start, «12:00 – 12:30 · 2 gün»',
      (tester) async {
    final api = ScheduleApi()
      ..weekDays = weekW(override: {
        1: whDay(1, breaks: [('13:00', '14:00')]),
        2: whDay(2, breaks: [('13:00', '14:00')]),
        3: whDay(3, breaks: [('12:00', '12:30')]),
        4: whDay(4, breaks: [('12:00', '12:30')]),
      });
    await pumpSchedule(tester, api);
    expect(find.text('12:00 – 12:30 · 2 gün'), findsOneWidget);
    await drain(tester);
  });

  testWidgets(
      'AC-C10 row: only Monday working with a break -> «13:00 – 14:00 · 1 gün»',
      (tester) async {
    final api = ScheduleApi()
      ..weekDays = [
        whDay(1, breaks: [('13:00', '14:00')]),
        for (var wd = 2; wd <= 7; wd++) whDay(wd, on: false),
      ];
    await pumpSchedule(tester, api);
    expect(find.text('13:00 – 14:00 · 1 gün'), findsOneWidget);
    await drain(tester);
  });

  testWidgets('AC-C12: conflicts total 0 -> only the toast, no conflicts sheet',
      (tester) async {
    final api = ScheduleApi()..weekDays = weekW();
    await pumpSchedule(tester, api);
    await tester.ensureVisible(find.text('Ümumi fasilə'));
    await tapText(tester, 'Ümumi fasilə');
    await tapText(tester, 'Saxla');
    await settle(tester);
    expect(api.requests('GET', '/v1/me/schedule-conflicts'), isNotEmpty);
    expect(find.text('Yadda saxlanıldı'), findsOneWidget);
    expect(find.text('Qrafikdən kənar qeydlər'), findsNothing);
    await drain(tester);
  });

  testWidgets(
      'AC-E1: network off -> sheet stays, error_generic, rows unchanged, Saxla enabled',
      (tester) async {
    final api = ScheduleApi()
      ..weekDays = weekW()
      ..putGate = Completer<void>();
    await pumpSchedule(tester, api);
    await tester.ensureVisible(find.text('Ümumi fasilə'));
    await tapText(tester, 'Ümumi fasilə');
    await tester.tap(find.widgetWithText(FilledButton, 'Saxla'));
    await settle(tester, 3);
    expect(api.requests('PUT', _put), hasLength(1));
    api.putGate!.completeError(DioException.connectionError(
        requestOptions: RequestOptions(path: _put), reason: 'offline'));
    await settle(tester);
    // TECH-135 item 12: no network names itself.
    expect(find.text('İnternet bağlantısı yoxdur'), findsOneWidget);
    expect(find.text(_err), findsNothing);
    expect(find.text('Cü'), findsOneWidget); // sheet still open
    expect(find.text('13:00'), findsOneWidget); // values kept
    expect(saveEnabled(tester), isTrue);
    expect(find.text('Təyin edilməyib'), findsOneWidget); // week unchanged
    expect(
        find.text('Fasilə 13:00 – 14:00'), findsNothing); // day rows unchanged
    await drain(tester);
  });

  testWidgets(
      'AC-C13: Monday 09:00–18:00 + break copied to Tue–Fri, Sat untouched',
      (tester) async {
    final api = ScheduleApi()
      ..weekDays = weekW(override: {
        1: whDay(1, breaks: [('13:00', '14:00')])
      });
    await pumpSchedule(tester, api);
    await _openDay(tester, 'Bazar ertəsi');
    await _wheelHours(tester, 'Başlama', -1); // 09:00
    await _wheelHours(tester, 'Bitmə', -1); // 18:00
    for (final c in ['Ça', 'Çə', 'Ca', 'Cü']) {
      await _tapChip(tester, c);
    }
    await tapText(tester, 'Saxla');
    expect(api.requests('PUT', _put), hasLength(1));
    final days = _days(api);
    expect(days, hasLength(7));
    for (var i = 0; i < 5; i++) {
      expect(
          days[i],
          {
            'weekday': i + 1,
            'isWorking': true,
            'start': '09:00',
            'end': '18:00',
            'breaks': [
              {'start': '13:00', 'end': '14:00'}
            ],
          },
          reason: 'weekday ${i + 1}');
    }
    expect(days[5], {
      'weekday': 6,
      'isWorking': true,
      'start': '10:00',
      'end': '19:00',
      'breaks': <Object>[],
    });
    await drain(tester);
  });

  testWidgets(
      'AC-V10: day start >= end -> Saxla disabled even with copy days selected',
      (tester) async {
    final api = ScheduleApi()..weekDays = weekW();
    await pumpSchedule(tester, api);
    await _openDay(tester, 'Bazar ertəsi');
    await _tapChip(tester, 'Ça');
    await _wheelHours(tester, 'Başlama', 9); // 19:00 – 19:00
    expect(saveEnabled(tester), isFalse);
    expect(api.requests('PUT', _put), isEmpty);
    await drain(tester);
  });

  group('AC-C17: only copy chips selected, closing asks unsaved_confirm', () {
    Future<void> openWithChip(WidgetTester tester) async {
      await pumpSchedule(tester, ScheduleApi()..weekDays = weekW());
      await _openDay(tester, 'Bazar ertəsi');
      await _tapChip(tester, 'Ça');
    }

    testWidgets('system back', (tester) async {
      await openWithChip(tester);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text('Dəyişikliklər saxlanılmasın?'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('tap outside the sheet', (tester) async {
      await openWithChip(tester);
      await tester.tapAt(const Offset(195, 5));
      await settle(tester);
      expect(find.text('Dəyişikliklər saxlanılmasın?'), findsOneWidget);
      await drain(tester);
    });

    // UI-24: the sheet does not close by drag, so nothing is asked or lost.
    testWidgets('drag the sheet down: stays open, the chip stays selected',
        (tester) async {
      await openWithChip(tester);
      await tester.fling(
          find.text('Bazar ertəsi').last, const Offset(0, 800), 3000);
      await settle(tester);
      expect(find.text('Dəyişikliklər saxlanılmasın?'), findsNothing);
      // Still unsaved input: Back asks (the chip was not cleared).
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text('Dəyişikliklər saxlanılmasın?'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('close button X', (tester) async {
      await openWithChip(tester);
      await tester.tap(find.byTooltip('Bağla'));
      await settle(tester);
      expect(find.text('Dəyişikliklər saxlanılmasın?'), findsOneWidget);
      await drain(tester);
    });
  });

  testWidgets('AC-E2 + AC-E4: copy save gets 400 -> sheet open, list unchanged',
      (tester) async {
    final api = ScheduleApi()
      ..weekDays = weekW()
      ..putStatus = 400;
    await pumpSchedule(tester, api);
    await _openDay(tester, 'Bazar ertəsi');
    await _tapChip(tester, 'Ba');
    await tapText(tester, 'Saxla');
    expect(find.text(_err), findsOneWidget);
    expect(saveEnabled(tester), isTrue);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tapText(tester, 'Saxlama'); // discard
    await settle(tester);
    // Sunday is still a day off in the list.
    expect(find.text('İstirahət'), findsOneWidget);
    expect(find.text('Təyin edilməyib'), findsOneWidget);
    await drain(tester);
  });
}
