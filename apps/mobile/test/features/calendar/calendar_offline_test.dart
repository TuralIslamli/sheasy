import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/widgets/primary_button.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/data/appointments_repository.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_empty_state.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_cell.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_summary.dart';
import 'package:sheasy/features/calendar/presentation/widgets/month_grid.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/home/presentation/widgets/today_summary_card.dart';

import '../../core/widgets/visual_check.dart';
import 'appointments_harness.dart';

class _MemoryCache extends SecureCache {
  final data = <dynamic, Object?>{};
  @override
  Future<Box<T>> open<T>(String name) async => _MapBox<T>(data);
}

class _MapBox<T> implements Box<T> {
  _MapBox(this._data);
  final Map<dynamic, Object?> _data;
  @override
  T? get(dynamic key, {T? defaultValue}) => _data[key] as T? ?? defaultValue;
  @override
  Future<void> putAll(Map<dynamic, T> entries) async => _data.addAll(entries);
  @override
  Iterable<dynamic> get keys => _data.keys;
  @override
  Future<void> deleteAll(Iterable<dynamic> keys) async =>
      keys.forEach(_data.remove);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// TECH-64 M-2: the Calendar without a network.
void main() {
  setUpAll(initBakuTime);
  // Thursday 23 Apr 2026, 13:00 Baku.
  final clock = DateTime.utc(2026, 4, 23, 9);
  const stale = 'Məlumatlar köhnə ola bilər';
  const failed = 'İnternet bağlantısı yoxdur';
  const retry = 'Yenidən cəhd et';

  Map<String, Object?> aysel() => appt(
      id: 'a',
      startsAt: '2026-04-23T06:00:00Z',
      endsAt: '2026-04-23T07:00:00Z',
      clientName: 'Aysel');

  late _MemoryCache cache;
  setUp(() => cache = _MemoryCache());

  Future<void> pump(WidgetTester tester, AppointmentsApi api) => pumpScreen(
        tester,
        api: api,
        size: const Size(390, 1400),
        overrides: [secureCacheProvider.overrideWithValue(cache)],
        home: CalendarScreen(clock: clock),
      );

  CalendarCard card(WidgetTester tester) =>
      tester.widget<CalendarCard>(find.byType(CalendarCard));

  Future<void> tapIcon(WidgetTester tester, IconData icon) async {
    await tester.tap(
        find.descendant(of: find.byType(CalendarCard), matching: find.byIcon(icon)));
    await tester.pumpAndSettle();
  }

  testWidgets('loaded, then pull to refresh offline: grid, summary and list '
      'stay, with the stale notice; its button reloads', (tester) async {
    final api = AppointmentsApi([aysel()]);
    await pump(tester, api);
    expect(find.text(stale), findsNothing);

    api.offline = true;
    await tester.drag(find.byType(CalendarCard), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(find.byType(CalendarCard), findsOneWidget);
    expect(find.byType(DaySummary), findsOneWidget);
    expect(find.text('Aysel'), findsOneWidget);
    expect(find.text(stale), findsOneWidget);
    expect(find.text(failed), findsNothing);
    expect(tester.getTopLeft(find.text(stale)).dy,
        lessThan(tester.getTopLeft(find.text('Aysel')).dy));

    api.offline = false;
    await tester.tap(find.text(retry));
    await tester.pumpAndSettle();
    expect(find.text(stale), findsNothing);
    expect(find.text('Aysel'), findsOneWidget);
  });

  testWidgets('started offline with the week in the disk cache: cached '
      'appointments and the notice', (tester) async {
    final week = weekRange(DateTime(2026, 4, 23));
    for (var i = 0; i < 7; i++) {
      final day = week.from.add(Duration(days: i));
      cache.data[AppointmentsRepository.dayKey(day)] =
          jsonEncode([if (day.day == 23) aysel()]);
    }
    await pump(tester, AppointmentsApi([])..offline = true);
    expect(find.text('Aysel'), findsOneWidget);
    expect(find.text(stale), findsOneWidget);
    expect(find.text(failed), findsNothing);
  });

  testWidgets('offline to a month that was never loaded: the header works, no '
      'fake zeros; back → the loaded month', (tester) async {
    final api = AppointmentsApi([aysel()]);
    await pump(tester, api);
    await tapIcon(tester, LucideIcons.chevronDown); // month view, April
    expect(card(tester).dotCounts, isNotEmpty);

    api.offline = true;
    // 1 May is in the April grid, so the phone has it: old data, no error.
    await tapIcon(tester, LucideIcons.chevronRight);
    expect(card(tester).selectedDay, DateTime(2026, 5));
    expect(find.text(stale), findsOneWidget);
    expect(find.text(failed), findsNothing);

    await tapIcon(tester, LucideIcons.chevronRight); // June: nothing loaded
    expect(card(tester).visibleMonth, DateTime(2026, 6));
    expect(card(tester).isMonthView, isTrue);
    expect(card(tester).dotCounts, isEmpty);
    expect(find.text(failed), findsOneWidget);
    expect(find.text(retry), findsOneWidget);
    expect(find.text(stale), findsNothing);
    expect(find.byType(DaySummary), findsNothing, reason: 'no «0 qeyd»');
    expect(find.byType(CalendarEmptyState), findsNothing);

    await tapIcon(tester, LucideIcons.chevronLeft);
    await tapIcon(tester, LucideIcons.chevronLeft); // April again
    expect(card(tester).visibleMonth, DateTime(2026, 4));
    expect(find.text('Aysel'), findsOneWidget);
    expect(card(tester).dotCounts, isNotEmpty);
    expect(find.text(stale), findsOneWidget);
  });

  testWidgets('week → «Ayı göstər» offline: the loaded days stay, the other '
      'days are not empty but failed; back to the week; reconnect loads the '
      'month', (tester) async {
    final semantics = tester.ensureSemantics();
    final api = AppointmentsApi([
      aysel(),
      appt(
          id: 'n',
          startsAt: '2026-04-28T10:00:00Z',
          endsAt: '2026-04-28T11:00:00Z',
          clientName: 'Nigar'),
    ]);
    await pump(tester, api);
    api.offline = true;
    await tester.drag(find.byType(CalendarCard), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(find.text('Aysel'), findsOneWidget);

    await tapIcon(tester, LucideIcons.chevronDown); // «Ayı göstər»
    expect(card(tester).isMonthView, isTrue);
    expect(find.text('Aysel'), findsOneWidget);
    expect(find.text(stale), findsOneWidget);
    expect(find.text(failed), findsNothing);
    expect(card(tester).dotCounts, {DateTime(2026, 4, 23): 1});

    // The appointment still opens. A status the server accepts while the month
    // cannot load must not turn the month into an empty one.
    await tester.tap(find.text('Aysel'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byType(AppointmentDetailSheet),
        matching: find.text('Tamamlandı')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PrimaryButton)); // the price sheet
    await tester.pumpAndSettle();
    expect(api.statusBodies(), hasLength(1));
    expect(find.byType(AppointmentDetailSheet), findsOneWidget);
    Navigator.of(tester.element(find.byType(AppointmentDetailSheet))).pop();
    await tester.pumpAndSettle();
    expect(card(tester).dotCounts, {DateTime(2026, 4, 23): 1});

    // Outside the loaded week: marked in the grid, an error below.
    Finder cell(String day) => find.descendant(
        of: find.byType(MonthGrid), matching: find.widgetWithText(DayCell, day));
    expect(tester.widget<DayCell>(cell('28')).isFailed, isTrue);
    // TECH-77 item 3 (dark theme): Tuesday grey, Saturday pale red.
    Color number(String day) => textColor(
        tester, find.descendant(of: cell(day), matching: find.text(day)));
    expect(number('28'), const Color(0xFF99A1AF));
    expect(number('18'), const Color(0xFFFF6467).withValues(alpha: 0.85));
    expect(tester.widget<DayCell>(cell('22')).isFailed, isFalse);
    // The day of the grid keeps its own words (TECH-135 item 12).
    expect(find.bySemanticsLabel(RegExp('^28 aprel, .*Yüklənmədi')), findsOneWidget);
    await tester.tap(cell('28'));
    await tester.pumpAndSettle();
    expect(find.text(failed), findsOneWidget);
    expect(find.byType(DaySummary), findsNothing, reason: 'no «0 qeyd»');
    expect(find.byType(CalendarEmptyState), findsNothing);

    await tester.tap(cell('23'));
    await tester.pumpAndSettle();
    await tapIcon(tester, LucideIcons.chevronUp); // the week again
    expect(find.text('Aysel'), findsOneWidget);
    expect(find.text(stale), findsOneWidget);
    expect(find.text(failed), findsNothing);

    await tapIcon(tester, LucideIcons.chevronDown);
    final container =
        ProviderScope.containerOf(tester.element(find.byType(CalendarScreen)));
    container.read(offlineProvider.notifier).state = true;
    await tester.pump();
    api.offline = false;
    container.read(offlineProvider.notifier).state = false;
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(find.text(stale), findsNothing);
    expect(card(tester).dotCounts.keys, contains(DateTime(2026, 4, 28)));
    expect(tester.widget<DayCell>(cell('28')).isFailed, isFalse);
    expect(number('28'), const Color(0xFFF3F4F6));
    expect(number('18'), const Color(0xFFFF6467));
    await tester.tap(cell('28'));
    await tester.pumpAndSettle();
    expect(find.text('Nigar'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('month → another week offline: its days come from the month',
      (tester) async {
    final api = AppointmentsApi([
      appt(
          id: 'n',
          startsAt: '2026-04-28T10:00:00Z',
          endsAt: '2026-04-28T11:00:00Z',
          clientName: 'Nigar'),
    ]);
    await pump(tester, api);
    await tapIcon(tester, LucideIcons.chevronDown);
    api.offline = true;
    await tester.tap(find.descendant(
        of: find.byType(MonthGrid), matching: find.widgetWithText(DayCell, '28')));
    await tester.pumpAndSettle();
    await tapIcon(tester, LucideIcons.chevronUp);
    expect(find.text('Nigar'), findsOneWidget);
    expect(find.text(stale), findsOneWidget);
    expect(find.text(failed), findsNothing);
  });

  testWidgets('Home with only some of its days cached shows the error, '
      'not zeros', (tester) async {
    cache.data[AppointmentsRepository.dayKey(DateTime(2026, 4, 22))] = '[]';
    await pumpScreen(tester,
        api: AppointmentsApi([])..offline = true,
        overrides: [secureCacheProvider.overrideWithValue(cache)],
        home: HomeScreen(clock: clock));
    expect(find.byType(TodaySummaryCard), findsNothing);
    expect(find.text(stale), findsNothing);
  });

  for (final loaded in [true, false]) {
    testWidgets('back online → the ${loaded ? 'notice' : 'error'} goes away by '
        'itself', (tester) async {
      final api = AppointmentsApi([aysel()])..offline = !loaded;
      await pump(tester, api);
      final container =
          ProviderScope.containerOf(tester.element(find.byType(CalendarScreen)));
      if (loaded) {
        api.offline = true;
        await tester.drag(find.byType(CalendarCard), const Offset(0, 400));
        await tester.pumpAndSettle();
      }
      expect(find.text(loaded ? stale : failed), findsOneWidget);

      container.read(offlineProvider.notifier).state = true;
      await tester.pump();
      api.offline = false;
      final asked = api.getCount;
      container.read(offlineProvider.notifier).state = false;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(api.getCount, asked + 1);
      expect(find.text(stale), findsNothing);
      expect(find.text(failed), findsNothing);
      expect(find.text('Aysel'), findsOneWidget);
    });
  }
}
