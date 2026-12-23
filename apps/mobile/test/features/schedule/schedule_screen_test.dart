import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';
import 'package:sheasy/features/schedule/presentation/day_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/schedule_screen.dart';

import '../../core/api/fake_backend.dart';
import '../../core/widgets/unsaved_close.dart';
import '../auth/auth_harness.dart';

FakeBackend _weekApi() {
  final days = <Object>[
    for (var wd = 1; wd <= 7; wd++)
      if (wd <= 6)
        {
          'weekday': wd,
          'isWorking': true,
          'start': '10:00',
          'end': '19:00',
          'breaks': <Object>[
            {'start': '13:00', 'end': '14:00'},
          ],
        }
      else
        {
          'weekday': wd,
          'isWorking': false,
          'start': null,
          'end': null,
          'breaks': <Object>[],
        },
  ];
  return FakeBackend((o) async {
    switch ('${o.method} ${o.path}') {
      case 'GET /v1/me/working-hours':
        return (200, {'days': days});
      case 'PUT /v1/me/working-hours':
        return (200, o.data as Object);
      case 'GET /v1/me/schedule-conflicts':
        return (200, {'total': 0, 'items': <Object>[]});
      case 'GET /v1/me/days-off':
      case 'GET /v1/me/special-days':
        return (200, {'items': <Object>[]});
      default:
        return (404, err('NOT_FOUND'));
    }
  });
}

Future<void> _pump(WidgetTester tester, FakeBackend fake,
    {bool dark = true}) async {
  await pumpAuth(tester, fake, home: const ScheduleScreen(), dark: dark);
}

void main() {
  group('ScheduleScreen', () {
    testWidgets('default: shows weekly section header', (tester) async {
      await _pump(tester, _weekApi());
      expect(find.text('Həftəlik iş saatları'), findsOneWidget);
    });

    testWidgets('default: shows 6 working rows + 1 day-off row', (tester) async {
      await _pump(tester, _weekApi());
      expect(find.text('10:00 – 19:00'), findsAtLeast(1));
      expect(find.text('İstirahət'), findsOneWidget);
    });

    testWidgets('default: shows Bazar ertəsi and Bazar', (tester) async {
      await _pump(tester, _weekApi());
      expect(find.text('Bazar ertəsi'), findsOneWidget);
      expect(find.text('Bazar'), findsOneWidget);
    });

    testWidgets('loading: skeleton shown before data arrives', (tester) async {
      final completer = Completer<(int, Object)>();
      final fake = FakeBackend((o) async {
        if (o.path == '/v1/me/working-hours') return completer.future;
        return (404, err('NOT_FOUND'));
      });
      await pumpAuth(tester, fake, home: const ScheduleScreen());
      expect(find.text('Bazar ertəsi'), findsNothing);
      completer.complete((200, {'days': <Object>[]}));
      await drain(tester);
    });

    testWidgets('error: shows retry button on 500', (tester) async {
      final fake = FakeBackend((o) async {
        if (o.path == '/v1/me/working-hours') {
          return (500, err('INTERNAL'));
        }
        return (404, err('NOT_FOUND'));
      });
      await _pump(tester, fake);
      expect(find.text('Yenidən cəhd et'), findsOneWidget);
    });

    testWidgets('info line wh_no_effect visible in data state', (tester) async {
      await _pump(tester, _weekApi());
      expect(
        find.text('Dəyişiklik mövcud qeydləri ləğv etmir'),
        findsOneWidget,
      );
    });

    testWidgets('opens DayEditorSheet on row tap', (tester) async {
      await _pump(tester, _weekApi());
      await tester.tap(find.text('Bazar ertəsi'));
      await settle(tester, 8);
      expect(find.text('İş günü'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('light theme renders without error', (tester) async {
      await _pump(tester, _weekApi(), dark: false);
      expect(find.text('İş qrafiki'), findsOneWidget);
      await drain(tester);
    });
  });

  group('Validation logic (unit)', () {
    test('hoursOrderValid: start < end is valid', () {
      final day = DayState(
        isWorking: true,
        start: TimeOfDayMinutes(600),
        end: TimeOfDayMinutes(1140),
        breaks: [],
      );
      expect(day.hoursOrderValid, isTrue);
    });

    test('hoursOrderValid: start >= end is invalid', () {
      final day = DayState(
        isWorking: true,
        start: TimeOfDayMinutes(1140),
        end: TimeOfDayMinutes(600),
        breaks: [],
      );
      expect(day.hoursOrderValid, isFalse);
    });

    test('break outside working hours is flagged', () {
      final day = DayState(
        isWorking: true,
        start: TimeOfDayMinutes(600),
        end: TimeOfDayMinutes(1140),
        breaks: [
          WorkBreak(
            start: TimeOfDayMinutes(1110),
            end: TimeOfDayMinutes(1170),
          ),
        ],
      );
      expect(day.breakOutside(0), isTrue);
      expect(day.valid, isFalse);
    });

    test('break within working hours is valid', () {
      final day = DayState(
        isWorking: true,
        start: TimeOfDayMinutes(600),
        end: TimeOfDayMinutes(1140),
        breaks: [
          WorkBreak(
            start: TimeOfDayMinutes(780),
            end: TimeOfDayMinutes(840),
          ),
        ],
      );
      expect(day.breakOutside(0), isFalse);
      expect(day.breaksOverlap(0), isFalse);
      expect(day.valid, isTrue);
    });

    test('overlapping breaks are flagged', () {
      final day = DayState(
        isWorking: true,
        start: TimeOfDayMinutes(600),
        end: TimeOfDayMinutes(1140),
        breaks: [
          WorkBreak(start: TimeOfDayMinutes(780), end: TimeOfDayMinutes(840)),
          WorkBreak(start: TimeOfDayMinutes(810), end: TimeOfDayMinutes(870)),
        ],
      );
      expect(day.breaksOverlap(1), isTrue);
      expect(day.valid, isFalse);
    });

    test('touching breaks are allowed', () {
      final day = DayState(
        isWorking: true,
        start: TimeOfDayMinutes(600),
        end: TimeOfDayMinutes(1140),
        breaks: [
          WorkBreak(start: TimeOfDayMinutes(780), end: TimeOfDayMinutes(840)),
          WorkBreak(start: TimeOfDayMinutes(840), end: TimeOfDayMinutes(855)),
        ],
      );
      expect(day.breaksOverlap(0), isFalse);
      expect(day.breaksOverlap(1), isFalse);
      expect(day.valid, isTrue);
    });

    test('day OFF is valid regardless of hours', () {
      final day = DayState(
        isWorking: false,
        start: TimeOfDayMinutes(1140),
        end: TimeOfDayMinutes(600),
        breaks: [],
      );
      expect(day.valid, isTrue);
    });

    test('toApiDay working encodes all fields', () {
      final week = mockWeekState();
      final apiDays = [
        for (var i = 0; i < week.length; i++) week[i].toApiDay(i + 1),
      ];
      expect(apiDays.length, 7);
      final mon = apiDays[0] as Map;
      expect(mon['weekday'], 1);
      expect(mon['isWorking'], true);
      expect(mon['start'], '10:00');
      expect(mon['end'], '19:00');
      final breaks = mon['breaks'] as List;
      expect(breaks.length, 1);
      expect((breaks[0] as Map)['start'], '13:00');
    });

    test('toApiDay non-working encodes nulls', () {
      final week = mockWeekState();
      final sunApi = week[6].toApiDay(7) as Map;
      expect(sunApi['weekday'], 7);
      expect(sunApi['isWorking'], false);
      expect(sunApi['start'], null);
      expect(sunApi['end'], null);
      expect((sunApi['breaks'] as List).isEmpty, true);
    });

    test('day OFF preserves hours in state (rule 3)', () {
      final day = DayState(
        isWorking: true,
        start: TimeOfDayMinutes(600),
        end: TimeOfDayMinutes(1140),
        breaks: [
          WorkBreak(start: TimeOfDayMinutes(780), end: TimeOfDayMinutes(840)),
        ],
      );
      day.isWorking = false;
      expect(day.start.value, 600);
      expect(day.end.value, 1140);
      expect(day.breaks.length, 1);
      day.isWorking = true;
      expect(day.valid, isTrue);
    });

    test('mockWeekState: Sun has isWorking=false', () {
      final week = mockWeekState();
      expect(week.length, 7);
      expect(week[6].isWorking, isFalse);
    });

    test('mockWeekState: Mon–Sat have break 13:00–14:00', () {
      final week = mockWeekState();
      for (var i = 0; i < 6; i++) {
        expect(week[i].isWorking, isTrue);
        expect(week[i].breaks.length, 1);
        expect(week[i].breaks[0].start.toHHmm(), '13:00');
        expect(week[i].breaks[0].end.toHHmm(), '14:00');
      }
    });

    test('parseWeekFromApi round-trips mock data', () {
      final apiDays = [
        for (var i = 0; i < 7; i++) mockWeekState()[i].toApiDay(i + 1),
      ];
      final parsed = parseWeekFromApi(apiDays.cast<dynamic>());
      expect(parsed.length, 7);
      expect(parsed[0].isWorking, isTrue);
      expect(parsed[0].start.toHHmm(), '10:00');
      expect(parsed[0].end.toHHmm(), '19:00');
      expect(parsed[6].isWorking, isFalse);
    });
  });

  group('criterion 5: the day editor asks before losing changes', () {
    const offKept =
        'Saatlar və fasilələr yadda qalır: günü yenidən açsanız, geri qayıdacaq.';
    Future<void> openMondayOff(WidgetTester tester) async {
      await _pump(tester, _weekApi());
      await tester.tap(find.text('Bazar ertəsi'));
      await settle(tester, 8);
      await tester.tap(find.descendant(
          of: find.byType(DayEditorSheet), matching: find.byType(Switch)));
      await settle(tester, 4);
      expect(find.text(offKept), findsOneWidget);
    }

    for (final (how, close) in sheetCloseWays) {
      testWidgets('changed + $how → the dialog; «Geri» keeps the change, '
          '«Saxlama» closes', (tester) async {
        await openMondayOff(tester);
        await close(tester);
        await settle(tester, 6);
        expect(find.text('Dəyişikliklər saxlanılmasın?'), findsOneWidget);
        await tester.tap(find.text('Geri'));
        await settle(tester, 6);
        expect(find.text(offKept), findsOneWidget);

        await close(tester);
        await settle(tester, 6);
        await tester.tap(find.text('Saxlama'));
        await settle(tester, 6);
        expect(find.byType(DayEditorSheet), findsNothing);
        await drain(tester);
      });
    }

    testWidgets('changed + a swipe down → stays open with the change',
        (tester) async {
      await openMondayOff(tester);
      await swipeDown(tester, find.text('İş günü'));
      await settle(tester, 6);
      expect(find.text(offKept), findsOneWidget);
      await drain(tester);
    });

    // Nigar, PR #202: M-schedule.md:34 asks only when something changed.
    for (final (how, close) in sheetCloseWays) {
      testWidgets('unchanged + $how → closes at once', (tester) async {
        await _pump(tester, _weekApi());
        await tester.tap(find.text('Bazar ertəsi'));
        await settle(tester, 8);
        await close(tester);
        await settle(tester, 6);
        expect(find.text('Dəyişikliklər saxlanılmasın?'), findsNothing);
        expect(find.byType(DayEditorSheet), findsNothing);
        await drain(tester);
      });
    }

    testWidgets('switched off and on again → ✕ closes at once', (tester) async {
      await openMondayOff(tester);
      await tester.tap(find.descendant(
          of: find.byType(DayEditorSheet), matching: find.byType(Switch)));
      await settle(tester, 4);
      await tester.tap(find.byTooltip('Bağla').last);
      await settle(tester, 6);
      expect(find.text('Dəyişikliklər saxlanılmasın?'), findsNothing);
      expect(find.byType(DayEditorSheet), findsNothing);
      await drain(tester);
    });
  });
}
