// TECH-133: «İş qrafiki» reads the week again and saves only what was changed.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_cell.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/presentation/common_break_sheet.dart';
import 'package:sheasy/features/schedule/presentation/day_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/schedule_screen.dart';

import '../auth/auth_harness.dart';
import 'schedule_harness.dart';
import 'special_day_harness.dart';

const _hours = '/v1/me/working-hours';
const _stale = 'Məlumatlar köhnə ola bilər';
const _retry = 'Yenidən cəhd et';

/// The other phone moved Tuesday to 12:00–16:00.
List<Object> _tuesday() =>
    weekW(override: {2: whDay(2, start: '12:00', end: '16:00')});

Future<void> _pump(WidgetTester t, ScheduleApi api) => pumpAuth(t, api.fake,
    size: const Size(390, 1600),
    overrides: [
      bakuTodayProvider.overrideWithValue(testToday),
      secureCacheProvider.overrideWithValue(NoCache()),
    ],
    home: Builder(
        builder: (c) => Scaffold(
            body: TextButton(
                onPressed: () => Navigator.of(c).push(MaterialPageRoute<void>(
                    builder: (_) => const ScheduleScreen())),
                child: const Text('open')))));

Future<void> _back(WidgetTester t) async {
  await t.binding.handlePopRoute();
  await settle(t);
}

Future<void> _resume(WidgetTester t) async {
  for (final s in [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    t.binding.handleAppLifecycleStateChanged(s);
  }
  await settle(t);
}

/// «12:00-16:00» of weekday [wd] in the last `PUT`.
String _sent(ScheduleApi api, int wd) {
  final d = ((api.lastBody('PUT')! as Map)['days'] as List)
      .cast<Map<String, Object?>>()
      .firstWhere((x) => x['weekday'] == wd);
  return d['isWorking'] == true ? '${d['start']}-${d['end']}' : 'off';
}

Finder _inSheet(Type sheet, String text) =>
    find.descendant(of: find.byType(sheet), matching: find.textContaining(text));

void main() {
  setUpAll(initBakuTime);

  testWidgets('A1a: hours changed on the other phone are shown on reopening',
      (t) async {
    final api = ScheduleApi()..weekDays = weekW();
    await _pump(t, api);
    await tapText(t, 'open');
    expect(api.requests('GET', _hours), hasLength(1));
    await _back(t);
    api.weekDays = _tuesday();
    await tapText(t, 'open');
    expect(find.textContaining('12:00'), findsOneWidget);
    expect(api.requests('GET', _hours), hasLength(2));
    await drain(t);
  });

  testWidgets('A1b: saving the break here keeps the other phone\'s Tuesday',
      (t) async {
    final api = ScheduleApi()..weekDays = weekW();
    await _pump(t, api);
    await tapText(t, 'open');
    await _back(t);
    api.weekDays = _tuesday();
    await tapText(t, 'open');
    await tapText(t, 'Ümumi fasilə');
    await tapText(t, 'Saxla');
    expect(_sent(api, 2), '12:00-16:00');
    await drain(t);
  });

  testWidgets('A1c: the answer to a save was lost: reopening shows what the '
      'server holds', (t) async {
    final api = ScheduleApi()..weekDays = weekW();
    await _pump(t, api);
    await tapText(t, 'open');
    // The server saved Tuesday, the answer did not come.
    api
      ..weekDays = _tuesday()
      ..weekStatus = 500
      ..offline = true;
    await tapText(t, 'Ümumi fasilə');
    await tapText(t, 'Saxla');
    await _back(t);
    await _back(t);
    api
      ..weekStatus = 200
      ..offline = false;
    final before = api.requests('GET', _hours).length;
    await tapText(t, 'open');
    expect(api.requests('GET', _hours), hasLength(before + 1));
    expect(find.textContaining('12:00'), findsOneWidget);
    await drain(t);
  });

  testWidgets('a lost answer, then another save without leaving the screen: '
      'the first one stays', (t) async {
    final api = ScheduleApi()..weekDays = weekW();
    await _pump(t, api);
    await tapText(t, 'open');
    api
      ..weekDays = _tuesday()
      ..offline = true;
    await tapText(t, 'Bazar ertəsi');
    await tapText(t, 'Saxla');
    await _back(t);
    expect(find.textContaining('12:00'), findsOneWidget);
    api.offline = false;
    await tapText(t, 'Bazar ertəsi');
    await tapText(t, 'Saxla');
    expect(_sent(api, 2), '12:00-16:00');
    await drain(t);
  });

  testWidgets('back in the app: the week is read again', (t) async {
    final api = ScheduleApi()..weekDays = weekW();
    await _pump(t, api);
    await tapText(t, 'open');
    api.weekDays = _tuesday();
    await _resume(t);
    expect(find.textContaining('12:00'), findsOneWidget);
    await drain(t);
  });

  testWidgets('the last known week stays while it is read; a failed read says '
      'so; retry', (t) async {
    final api = ScheduleApi()..weekDays = weekW();
    await _pump(t, api);
    await tapText(t, 'open');
    await _back(t);
    api
      ..weekDays = _tuesday()
      ..weekGate = Completer();
    await t.tap(find.text('open'));
    await t.pump(); // the first frame of a route is offstage
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('Bazar ertəsi'), findsOneWidget);
    }
    expect(find.text(_stale), findsNothing);
    api.weekGate!.complete();
    await settle(t);
    api.weekStatus = 500;
    await _resume(t);
    expect(find.byType(StaleNotice), findsOneWidget);
    expect(find.text(_stale), findsOneWidget);
    expect(find.textContaining('12:00'), findsOneWidget);
    api.weekStatus = 200;
    await tapText(t, 'Yenidən cəhd et');
    expect(find.byType(StaleNotice), findsNothing);
    await drain(t);
  });

  testWidgets('offline with the last known week: a special day still opens',
      (t) async {
    final api = ScheduleApi(specialDays: [specialDay('2026-12-20')]);
    await _pump(t, api);
    await tapText(t, 'open');
    api.weekStatus = 500;
    await _resume(t);
    expect(find.text(_stale), findsOneWidget);
    await t.tap(find.textContaining('20 dekabr'));
    await settle(t);
    expect(find.byType(DayEditorSheet), findsOneWidget);
    await drain(t);
  });

  testWidgets('a save while the week is being read waits for it', (t) async {
    final api = ScheduleApi()..weekDays = weekW();
    await _pump(t, api);
    await tapText(t, 'open');
    await _back(t);
    api
      ..weekDays = _tuesday()
      ..weekGate = Completer();
    await tapText(t, 'open');
    await tapText(t, 'Ümumi fasilə');
    await tapText(t, 'Saxla');
    expect(api.requests('PUT', _hours), isEmpty);
    api.weekGate!.complete();
    await settle(t);
    expect(_sent(api, 2), '12:00-16:00');
    await drain(t);
  });

  testWidgets('a day saved unedited does not put a fresher day back',
      (t) async {
    final api = ScheduleApi()..weekDays = weekW();
    await _pump(t, api);
    await tapText(t, 'open');
    await _back(t);
    api
      ..weekDays = _tuesday()
      ..weekGate = Completer();
    await tapText(t, 'open');
    await tapText(t, 'Çərşənbə axşamı');
    await tapText(t, 'Saxla');
    api.weekGate!.complete();
    await settle(t);
    expect(_sent(api, 2), '12:00-16:00');
    await drain(t);
  });

  testWidgets('an answer older than the save does not win', (t) async {
    final api = ScheduleApi()..weekDays = weekW();
    await _pump(t, api);
    await tapText(t, 'open');
    await tapText(t, 'Bazar ertəsi');
    await t.tap(find.byType(Switch));
    await settle(t, 3);
    api.putGate = Completer();
    await tapText(t, 'Saxla');
    api.weekGate = Completer();
    await _resume(t); // reads the week before the save is in
    api.putGate!.complete();
    await settle(t);
    api.weekGate!.complete();
    await settle(t);
    await tapText(t, 'Bazar ertəsi');
    expect(t.widget<Switch>(find.byType(Switch)).value, isFalse);
    await drain(t);
  });

  testWidgets('an open day the master has not touched follows the server',
      (t) async {
    final api = ScheduleApi()..weekDays = weekW();
    await _pump(t, api);
    await tapText(t, 'open');
    await tapText(t, 'Çərşənbə axşamı');
    api.weekDays = _tuesday();
    await _resume(t);
    expect(_inSheet(DayEditorSheet, '12:00'), findsOneWidget);
    await drain(t);
  });

  testWidgets('a day being edited stays under the hands; its save changes '
      'only that day', (t) async {
    final api = ScheduleApi()..weekDays = weekW();
    await _pump(t, api);
    await tapText(t, 'open');
    await tapText(t, 'Bazar ertəsi');
    await t.tap(find.byType(Switch));
    await settle(t);
    api.weekDays = weekW(override: {
      1: whDay(1, start: '08:00'),
      2: whDay(2, start: '12:00', end: '16:00'),
    });
    await _resume(t);
    expect(t.widget<Switch>(find.byType(Switch)).value, isFalse);
    await tapText(t, 'Saxla');
    expect(_sent(api, 1), 'off');
    expect(_sent(api, 2), '12:00-16:00');
    await drain(t);
  });

  for (final edited in [false, true]) {
    testWidgets('the common break, edited: $edited, when the week is read again',
        (t) async {
      final api = ScheduleApi()..weekDays = weekW();
      await _pump(t, api);
      await tapText(t, 'open');
      await tapText(t, 'Ümumi fasilə');
      if (edited) {
        await t.tap(_inSheet(CommonBreakSheet, 'Be').first);
        await settle(t);
      }
      api.weekDays = weekW(override: {
        for (var wd = 1; wd <= 5; wd++)
          wd: whDay(wd, start: '09:00', breaks: [('15:00', '15:30')]),
      });
      await _resume(t);
      expect(_inSheet(CommonBreakSheet, '15:30'),
          edited ? findsNothing : findsOneWidget);
      if (edited) {
        await tapText(t, 'Saxla');
        final days = (api.lastBody('PUT')! as Map)['days'] as List;
        expect((days[0] as Map)['breaks'], [
          {'start': '15:00', 'end': '15:30'}
        ]);
        expect((days[1] as Map)['breaks'], [
          {'start': '13:00', 'end': '14:00'},
          {'start': '15:00', 'end': '15:30'},
        ]);
        expect(_sent(api, 2), '09:00-19:00');
      }
      await drain(t);
    });
  }

  testWidgets('rule 3: the retry of the notice is off while it runs',
      (t) async {
    final api = ScheduleApi()..weekDays = weekW();
    await _pump(t, api);
    await tapText(t, 'open');
    api.weekStatus = 500;
    await _resume(t);
    api
      ..weekStatus = 200
      ..weekGate = Completer();
    final before = api.requests('GET', _hours).length;
    bool enabled() =>
        t.widget<TextButton>(find.widgetWithText(TextButton, _retry)).onPressed !=
        null;
    expect(enabled(), isTrue);
    await tapText(t, _retry);
    expect(enabled(), isFalse);
    await tapText(t, _retry);
    expect(api.requests('GET', _hours), hasLength(before + 1));
    api.weekGate!.complete();
    await settle(t);
    expect(find.byType(StaleNotice), findsNothing);
    await drain(t);
  });

  testWidgets('rule 4: the week and the check failed: one notice, its retry '
      'repeats both', (t) async {
    final api = ScheduleApi()
      ..weekDays = weekW()
      ..conflictsStatus = 500;
    await _pump(t, api);
    await tapText(t, 'open');
    expect(find.byType(StaleNotice), findsOneWidget);
    expect(find.text(_stale), findsNothing); // the notice of the check
    api.weekStatus = 500;
    await _resume(t);
    expect(find.byType(StaleNotice), findsOneWidget);
    expect(find.text(_stale), findsOneWidget);
    api
      ..weekStatus = 200
      ..conflictsStatus = 200;
    await tapText(t, _retry);
    expect(find.byType(StaleNotice), findsNothing);
    await drain(t);
  });

  testWidgets('rule 8: the read failed: a save changes the last known week',
      (t) async {
    final api = ScheduleApi()..weekDays = _tuesday();
    await _pump(t, api);
    await tapText(t, 'open');
    api.weekStatus = 500;
    await _resume(t);
    await tapText(t, 'Bazar ertəsi');
    await t.tap(find.byType(Switch));
    await settle(t, 3);
    await tapText(t, 'Saxla');
    expect(api.requests('PUT', _hours), hasLength(1));
    expect([_sent(api, 1), _sent(api, 2)], ['off', '12:00-16:00']);
    await drain(t);
  });

  testWidgets('rule 13: a sheet under another window does not change',
      (t) async {
    final api = ScheduleApi()
      ..weekDays = weekW(override: {
        for (var wd = 1; wd <= 6; wd++) wd: whDay(wd, breaks: [('13:00', '14:00')]),
      });
    await _pump(t, api);
    await tapText(t, 'open');
    await tapText(t, 'Ümumi fasilə');
    await tapText(t, 'Fasiləni sil');
    expect(find.text('Geri'), findsOneWidget);
    api.weekDays = weekW(override: {
      for (var wd = 1; wd <= 6; wd++) wd: whDay(wd, breaks: [('15:00', '15:30')]),
    });
    await _resume(t);
    await tapText(t, 'Geri');
    expect(_inSheet(CommonBreakSheet, '13:00'), findsWidgets);
    expect(_inSheet(CommonBreakSheet, '15:30'), findsNothing);
    await drain(t);
  });

  for (final (name, writes) in [
    ('changed on the other phone', 'PUT'),
    // 10:00–19:00 are the usual hours as far as this phone knows.
    ('the week cannot be read', 'DELETE'),
  ]) {
    testWidgets('hours of a date from «Təqvim», $name: $writes', (t) async {
      final api =
          ScheduleApi(specialDays: [specialDay('2026-12-24', breaks: [])])
            ..weekDays = weekW();
      await pumpAuth(t, api.fake,
          size: const Size(390, 1600),
          overrides: [
            bakuTodayProvider.overrideWithValue(testToday),
            secureCacheProvider.overrideWithValue(NoCache()),
          ],
          home: Scaffold(body: CalendarScreen(clock: testToday)));
      await tapText(t, 'Ayı göstər');
      await t.tap(find
          .byWidgetPredicate((w) => w is DayCell && w.dayNumber == 24)
          .hitTestable()
          .first);
      await settle(t);
      if (writes == 'PUT') {
        api
          ..weekDays =
              weekW(override: {4: whDay(4, start: '12:00', end: '16:00')})
          ..weekGate = Completer();
      } else {
        api.weekStatus = 500;
      }
      await tapText(t, 'Dəyiş');
      await moveHour(t, 'Bitmə', 2);
      await tapText(t, 'Saxla');
      if (writes == 'PUT') {
        expect(api.writes, isEmpty); // waits for the week
        api.weekGate!.complete();
        await settle(t);
      }
      expect(api.writes, ['$writes /v1/me/special-days/2026-12-24']);
      await drain(t);
    });
  }

  for (final closed in [false, true]) {
    testWidgets('a date without special hours gets what the other phone gave '
        'its weekday, closed: $closed: saved', (t) async {
      final api = ScheduleApi()..weekDays = weekW();
      await pumpAuth(t, api.fake,
          size: const Size(390, 1600),
          overrides: [
            bakuTodayProvider.overrideWithValue(testToday),
            secureCacheProvider.overrideWithValue(NoCache()),
          ],
          home: Scaffold(body: CalendarScreen(clock: testToday)));
      await tapText(t, 'Ayı göstər');
      await t.tap(find
          .byWidgetPredicate((w) => w is DayCell && w.dayNumber == 24)
          .hitTestable()
          .first);
      await settle(t);
      api.weekDays = weekW(override: {
        4: closed ? whDay(4, on: false) : whDay(4, end: '17:00'),
      });
      await tapText(t, 'Dəyiş');
      final lists = api.requests('GET', '/v1/me/special-days').length;
      closed ? await toggleWorking(t) : await moveHour(t, 'Bitmə', -2);
      await tapText(t, 'Saxla');
      expect(find.text('Yadda saxlanıldı'), findsOneWidget);
      expect(find.byType(DayEditorSheet), findsNothing);
      expect(api.requests('GET', '/v1/me/special-days'), hasLength(lists + 1));
      expect(api.rangedConflictChecks, hasLength(1));
      await drain(t);
    });
  }
}
