import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/presentation/date_range_picker.dart';
import 'package:sheasy/features/schedule/presentation/schedule_screen.dart';

import '../../core/api/fake_backend.dart';
import '../auth/auth_harness.dart';

/// Today in every UI-31 test (Asia/Baku).
final testToday = DateTime(2026, 12, 6);

/// Real Hive file I/O never completes under the test clock: the cache misses.
class NoCache extends SecureCache {
  @override
  Future<Box<T>> open<T>(String name) async => throw HiveError('no cache');
  @override
  Future<void> wipe() async {}
}

Map<String, Object?> dayOff(String id, String start, String end, {String? label}) => {
      'id': id,
      'startDate': start,
      'endDate': end,
      'label': label,
      'createdAt': '2026-12-01T08:00:00Z',
      'updatedAt': '2026-12-01T08:00:00Z',
    };

/// One OpenAPI `SpecialDay`.
Map<String, Object?> specialDay(String date,
        {String start = '10:00',
        String end = '17:00',
        List<(String, String)> breaks = const [('13:00', '15:00')]}) =>
    {
      'date': date,
      'start': start,
      'end': end,
      'breaks': [for (final b in breaks) {'start': b.$1, 'end': b.$2}],
      'createdAt': '2026-12-01T08:00:00Z',
      'updatedAt': '2026-12-01T08:00:00Z',
    };

/// One OpenAPI `ScheduleConflict` (starts 12:00 Baku on [date]).
Map<String, Object?> conflict(
  String id, {
  String? name = 'Səbinə Quliyeva',
  String? phone = '+994502221409',
  String reason = 'day_off',
  String date = '2026-12-15',
  String service = 'Manikür',
}) =>
    {
      'appointmentId': id,
      'startsAt': '${date}T08:00:00Z',
      'endsAt': '${date}T08:45:00Z',
      'localDate': date,
      'localTime': '12:00',
      'serviceName': service,
      'source': 'manual',
      'client':
          name == null ? null : {'id': 'c-$id', 'name': name, 'phoneNumber': phone},
      'reason': reason,
    };

Map<String, Object?> conflictsBody(List<Map<String, Object?>> items, {int? total}) =>
    {'from': '2026-12-06', 'to': '2027-12-06', 'total': total ?? items.length, 'items': items};

/// In-memory `/v1/me/*` for «İş qrafiki»: working hours, days off, special
/// days (each write drops the other kind, as the server does), conflicts
/// and (for the detail sheet) appointments.
class ScheduleApi {
  ScheduleApi({
    List<Map<String, Object?>>? daysOff,
    List<Map<String, Object?>>? specialDays,
    this.conflicts = const {'from': '2026-12-06', 'to': '2027-12-06', 'total': 0, 'items': <Object>[]},
    this.appointments = const [],
  })  : daysOff = daysOff ?? [],
        specialDays = specialDays ?? [];

  final List<Map<String, Object?>> daysOff;
  final List<Map<String, Object?>> specialDays;

  /// Answer of `GET /v1/me/schedule-conflicts`; [conflictsFn] wins when set.
  Map<String, Object?> conflicts;
  Map<String, Object?> Function()? conflictsFn;
  final List<Map<String, Object?>> appointments;

  /// Week served by `GET /v1/me/working-hours` (default: Mon–Sat 10–19 with
  /// break 13–14, Sun off).
  List<Object>? weekDays;
  int weekStatus = 200;

  /// Holds the answer of `GET /v1/me/working-hours`, taken before the wait.
  Completer<void>? weekGate;

  /// Answer of `PUT /v1/me/working-hours`; [putGate] holds it until completed.
  int putStatus = 200;
  Completer<void>? putGate;

  int daysOffStatus = 200;
  int conflictsStatus = 200;

  /// Holds `GET /v1/me/days-off` until completed (loading state).
  Completer<(int, Object)>? daysOffGate;
  (int, Object)? postError;
  (int, Object)? patchError;
  (int, Object)? deleteError;

  /// Holds the `DELETE` of a day off or a special day until completed.
  Completer<void>? deleteGate;

  /// Answer of `PUT` / `DELETE /v1/me/special-days/{date}` instead of a save.
  (int, Object)? specialError;
  int specialDaysStatus = 200;

  /// Writes get no answer at all.
  bool offline = false;

  void _dropSpecial(String from, String to) => specialDays.removeWhere((d) =>
      '${d['date']}'.compareTo(from) >= 0 && '${d['date']}'.compareTo(to) <= 0);

  late final fake = FakeBackend((o) async {
    final segs = o.uri.pathSegments;
    if (offline && o.method != 'GET') {
      throw DioException.connectionError(requestOptions: o, reason: 'offline');
    }
    switch ('${o.method} ${o.uri.path}') {
      case 'GET /v1/me/working-hours':
        if (weekStatus != 200) return (weekStatus, err('INTERNAL'));
        final week = weekDays == null ? _week() : {'days': weekDays!};
        await weekGate?.future;
        return (200, week);
      case 'PUT /v1/me/working-hours':
        if (putGate != null) await putGate!.future;
        if (putStatus != 200) return (putStatus, err('WORKING_HOURS_INVALID'));
        return (200, o.data as Object);
      case 'GET /v1/me/schedule-conflicts':
        if (conflictsStatus != 200) return (conflictsStatus, err('INTERNAL'));
        return (200, (conflictsFn ?? () => conflicts)());
      case 'GET /v1/me/days-off':
        if (daysOffGate != null) return daysOffGate!.future;
        if (daysOffStatus != 200) return (daysOffStatus, err('INTERNAL'));
        return (200, {'items': daysOff});
      case 'POST /v1/me/days-off':
        if (postError != null) return postError!;
        final b = Map<String, Object?>.from(o.data as Map);
        final d = dayOff('new-${daysOff.length}', b['startDate']! as String,
            b['endDate']! as String, label: b['label'] as String?);
        daysOff.add(d);
        _dropSpecial(b['startDate']! as String, b['endDate']! as String);
        return (201, d);
      case 'GET /v1/me/special-days':
        if (specialDaysStatus != 200) return (specialDaysStatus, err('INTERNAL'));
        return (200, {'items': specialDays});
      case 'GET /v1/appointments':
        return (200, {'items': appointments});
    }
    if (segs.length == 4 && segs[2] == 'days-off') {
      final d = daysOff.where((x) => x['id'] == segs.last).firstOrNull;
      if (o.method == 'PATCH') {
        if (patchError != null) return patchError!;
        if (d == null) return (404, err('NOT_FOUND'));
        return (200, d..addAll(Map<String, Object?>.from(o.data as Map)));
      }
      if (o.method == 'DELETE') {
        await deleteGate?.future;
        if (deleteError != null) return deleteError!;
        daysOff.removeWhere((x) => x['id'] == segs.last);
        return (204, <String, Object>{});
      }
    }
    if (segs.length == 4 && segs[2] == 'special-days') {
      if (o.method == 'DELETE') await deleteGate?.future;
      if (specialError != null) return specialError!;
      final had = specialDays.any((d) => d['date'] == segs.last);
      _dropSpecial(segs.last, segs.last);
      if (o.method == 'DELETE') {
        return had ? (204, <String, Object>{}) : (404, err('NOT_FOUND'));
      }
      daysOff.removeWhere(
          (d) => d['startDate'] == segs.last && d['endDate'] == segs.last);
      final d = {...specialDay(segs.last), ...o.data as Map<String, Object?>};
      specialDays
        ..add(d)
        ..sort((a, b) => '${a['date']}'.compareTo('${b['date']}'));
      return (200, d);
    }
    if (o.method == 'POST' && segs.length == 4 && segs.last == 'status') {
      final a = appointments.firstWhere((x) => x['id'] == segs[2]);
      a['status'] = (o.data as Map)['status'];
      return (200, a);
    }
    return (404, err('NOT_FOUND'));
  });

  /// Every request that changes something: «POST /v1/me/days-off».
  List<String> get writes => [
        for (final r in fake.requests)
          if (r.method != 'GET') '${r.method} ${r.uri.path}'
      ];

  List<RequestOptions> requests(String method, String path) => [
        for (final r in fake.requests)
          if (r.method == method && r.uri.path == path) r
      ];

  /// Conflict lookups that carry a range (after a day-off write).
  List<RequestOptions> get rangedConflictChecks => [
        for (final r in requests('GET', '/v1/me/schedule-conflicts'))
          if (r.queryParameters.isNotEmpty) r
      ];

  Object? lastBody(String method) => fake.requests.lastWhere((r) => r.method == method).data;

  static Map<String, Object> _week() => {
        'days': [
          for (var wd = 1; wd <= 7; wd++)
            {
              'weekday': wd,
              'isWorking': wd <= 6,
              'start': wd <= 6 ? '10:00' : null,
              'end': wd <= 6 ? '19:00' : null,
              'breaks': wd <= 6
                  ? [
                      {'start': '13:00', 'end': '14:00'}
                    ]
                  : <Object>[],
            },
        ],
      };
}

/// «İş qrafiki» with a fixed «today» and a recording phone launcher.
Future<ProviderContainer> pumpSchedule(
  WidgetTester tester,
  ScheduleApi api, {
  List<Uri>? launched,
  Future<bool> Function(Uri)? launch,
  bool dark = true,
  List<Override> overrides = const [],
}) =>
    pumpAuth(
      tester,
      api.fake,
      home: const ScheduleScreen(),
      dark: dark,
      size: const Size(390, 1600),
      overrides: [
        bakuTodayProvider.overrideWithValue(testToday),
        secureCacheProvider.overrideWithValue(NoCache()),
        telLauncherProvider.overrideWithValue(launch ??
            (u) async {
              launched?.add(u);
              return true;
            }),
        ...overrides,
      ],
    );

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await settle(tester, 10);
}

/// A day cell of the month grid.
Finder gridDay(int day) => find.descendant(
    of: find.byType(DateRangePicker), matching: find.text('$day'));

bool saveEnabled(WidgetTester t) =>
    t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Saxla')).onPressed != null;

/// One day of `GET /v1/me/working-hours`.
Map<String, Object?> whDay(int wd,
        {bool on = true,
        String start = '10:00',
        String end = '19:00',
        List<(String, String)> breaks = const []}) =>
    on
        ? {
            'weekday': wd,
            'isWorking': true,
            'start': start,
            'end': end,
            'breaks': [for (final b in breaks) {'start': b.$1, 'end': b.$2}],
          }
        : {'weekday': wd, 'isWorking': false, 'start': null, 'end': null, 'breaks': <Object>[]};

/// Fixture `W` of FB-04: Mon–Sat 10:00–19:00 without breaks, Sun off.
List<Object> weekW({Map<int, Map<String, Object?>> override = const {}}) =>
    [for (var wd = 1; wd <= 7; wd++) override[wd] ?? whDay(wd, on: wd <= 6)];
