// TECH-138, item 4: the server saved and the connection broke before the
// answer: «Təqvim» and the list read the dates again.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_cell.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_hours_row.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/presentation/schedule_screen.dart';

import '../../core/api/fake_backend.dart';
import '../auth/auth_harness.dart';
import 'schedule_harness.dart';
import 'special_day_harness.dart';

const _usual = '10:00\u00a0–\u2060\u00a019:00 · fasilə 13:00\u00a0–\u2060\u00a014:00';
const _short = '10:00\u00a0–\u2060\u00a017:00 · fasilə 13:00\u00a0–\u2060\u00a014:00';
const _listShort = 'Xüsusi saatlar · 10:00\u00a0–\u2060\u00a017:00';
const _offline = 'İnternet bağlantısı yoxdur';

/// [ScheduleApi] behind a connection that loses answers.
class _Net {
  _Net(this.api);
  final ScheduleApi api;

  /// The next write is saved, its answer is lost.
  bool lose = true;

  /// After a lost answer nothing gets through.
  bool stayDown = false;
  bool down = false;

  late final fake = FakeBackend((o) async {
    Never fail() =>
        throw DioException.connectionError(requestOptions: o, reason: 'lost');
    if (down) fail();
    final answer = await api.fake.handler(o);
    if (lose && o.method != 'GET') {
      lose = false;
      down = stayDown;
      fail();
    }
    return answer;
  });
}

/// The Calendar, and a button that opens «İş qrafiki» over it.
Future<ProviderContainer> _open(WidgetTester t, _Net net) async {
  initBakuTime();
  final box = await pumpAuth(t, net.fake,
      home: Builder(
          builder: (c) => Scaffold(
                floatingActionButton: TextButton(
                    onPressed: () => Navigator.of(c).push(MaterialPageRoute<void>(
                        builder: (_) => const ScheduleScreen())),
                    child: const Text('to schedule')),
                body: CalendarScreen(clock: testToday),
              )),
      size: const Size(390, 1600),
      overrides: [
        bakuTodayProvider.overrideWithValue(testToday),
        secureCacheProvider.overrideWithValue(NoCache()),
      ]);
  await tapText(t, 'Ayı göstər');
  return box;
}

Future<void> _select(WidgetTester t, int day) async {
  await t.tap(find
      .byWidgetPredicate((w) => w is DayCell && w.dayNumber == day)
      .hitTestable()
      .first);
  await settle(t);
}

Finder _inRow(String s) =>
    find.descendant(of: find.byType(DayHoursRow), matching: find.text(s));

Future<void> _save(WidgetTester t) async {
  await t.tap(find.widgetWithText(FilledButton, 'Saxla').last);
  await settle(t, 12);
}

/// Back from the changed editor.
Future<void> _leave(WidgetTester t) async {
  await t.binding.handlePopRoute();
  await settle(t);
  await tapText(t, 'Saxlama');
}

Future<void> _shorten(WidgetTester t) async {
  await _select(t, 24);
  await tapText(t, 'Dəyiş');
  await moveHour(t, 'Bitmə', -2);
  await _save(t);
}

void main() {
  testWidgets('4.1: hours of a date', (t) async {
    final net = _Net(ScheduleApi());
    await _open(t, net);
    await _shorten(t);
    expect(find.text(_offline), findsOneWidget);
    expect(net.api.specialDays, hasLength(1));
    await _leave(t);
    expect(_inRow(_short), findsOneWidget);
    await drain(t);
  });

  testWidgets('4.2: back to the usual hours', (t) async {
    final net = _Net(ScheduleApi(specialDays: [specialDay('2026-12-24',
        breaks: [('13:00', '14:00')])]));
    await _open(t, net);
    await _select(t, 24);
    await tapText(t, 'Dəyiş');
    await tapText(t, 'Adi qrafikə qaytar');
    await tapText(t, 'Qaytar');
    expect(net.api.specialDays, isEmpty);
    expect(find.text(_offline), findsOneWidget);
    await tapText(t, 'Geri');
    await t.binding.handlePopRoute();
    await settle(t);
    expect(_inRow(_usual), findsOneWidget);
    expect([
      for (final c in t.widgetList<DayCell>(find.byType(DayCell)))
        if (c.isSpecial) c.dayNumber
    ], isEmpty);
    await drain(t);
  });

  testWidgets('4.3: a new day off', (t) async {
    final net = _Net(ScheduleApi());
    await _open(t, net);
    await _select(t, 24);
    await tapText(t, 'to schedule');
    await tapText(t, 'İstirahət günü əlavə et');
    await t.tap(gridDay(24));
    await settle(t);
    await _save(t);
    expect(net.api.daysOff, hasLength(1));
    expect(find.text(_offline), findsOneWidget);
    await _leave(t);
    expect(find.textContaining('24 dekabr'), findsOneWidget);
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await settle(t);
    expect(_inRow('Bütün gün bağlı'), findsOneWidget);
    await drain(t);
  });

  testWidgets('4.4: the reload failed too; read again when back online',
      (t) async {
    final net = _Net(ScheduleApi())..stayDown = true;
    final box = await _open(t, net);
    await _shorten(t);
    await _leave(t);
    // TECH-89: the old data with a notice; the hours row waits for the reload.
    expect(find.text('Məlumatlar köhnə ola bilər'), findsOneWidget);
    net.down = false;
    // The harness does not report the connection to the flag: the app does.
    final offline = box.read(offlineProvider.notifier);
    offline.state = true;
    await t.pump();
    offline.state = false;
    await settle(t);
    expect(_inRow(_short), findsOneWidget);
    await drain(t);
  });

  testWidgets('4.5: not saved: the error, the hours stay, «Saxla» again',
      (t) async {
    final net = _Net(ScheduleApi()..offline = true)..lose = false;
    await _open(t, net);
    await _shorten(t);
    expect(find.text(_offline), findsOneWidget);
    expect(find.text('17:00'), findsOneWidget);
    net.api.offline = false;
    await _save(t);
    expect(_inRow(_short), findsOneWidget);
    await drain(t);
  });

  testWidgets('the list in «İş qrafiki» after a lost answer', (t) async {
    final net = _Net(ScheduleApi());
    await _open(t, net);
    await _shorten(t);
    await _leave(t);
    await tapText(t, 'to schedule');
    expect(find.text(_listShort), findsOneWidget);
    await drain(t);
  });
}
