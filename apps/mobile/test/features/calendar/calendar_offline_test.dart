import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/data/appointments_repository.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_empty_state.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_summary.dart';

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
  Future<void> put(dynamic key, T value) async => _data[key] = value;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// TECH-64 M-2: the Calendar without a network.
void main() {
  setUpAll(initBakuTime);
  // Thursday 23 Apr 2026, 13:00 Baku.
  final clock = DateTime.utc(2026, 4, 23, 9);
  const stale = 'Məlumatlar köhnə ola bilər';
  const failed = 'Yüklənmədi';
  const retry = 'Yenidən cəhd et';

  Map<String, Object?> aysel() => appt(
      id: 'a',
      startsAt: '2026-04-23T10:00:00Z',
      endsAt: '2026-04-23T11:00:00Z',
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
    cache.data[AppointmentsRepository.rangeKey(week.from, week.to)] =
        jsonEncode([aysel()]);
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
    await tapIcon(tester, LucideIcons.chevronRight); // May
    expect(card(tester).visibleMonth, DateTime(2026, 5));
    expect(card(tester).isMonthView, isTrue);
    expect(card(tester).dotCounts, isEmpty);
    expect(find.text(failed), findsOneWidget);
    expect(find.text(retry), findsOneWidget);
    expect(find.text(stale), findsNothing);
    expect(find.byType(DaySummary), findsNothing, reason: 'no «0 qeyd»');
    expect(find.byType(CalendarEmptyState), findsNothing);

    await tapIcon(tester, LucideIcons.chevronLeft); // April again
    expect(card(tester).visibleMonth, DateTime(2026, 4));
    expect(find.text('Aysel'), findsOneWidget);
    expect(card(tester).dotCounts, isNotEmpty);
    expect(find.text(stale), findsOneWidget);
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
