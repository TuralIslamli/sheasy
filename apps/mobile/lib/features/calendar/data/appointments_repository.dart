import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:intl/intl.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart' as api;
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';

/// `GET/POST /v1/appointments`, `GET/PATCH /v1/appointments/{id}`,
/// `POST /v1/appointments/{id}/status`, `GET /v1/clients` (OpenAPI 0.5.0).
///
/// Every loaded day is cached in the encrypted Hive box `appointments_cache`
/// (business rule 6, D-48): a read-through for instant display, always
/// revalidated by a live request. By day, not by range: the week, the month
/// and Home share what any of them has loaded. The cache is wiped on
/// logout / session expiry / account deletion via [SecureCache.wipe].
class AppointmentsRepository {
  AppointmentsRepository(this._dio, this._cache);

  final Dio _dio;
  final SecureCache _cache;

  /// The day of the last clean-up of past days, yyyy-MM-dd.
  String? _cleanedOn;

  /// Bumped by every accepted write and by [clearCache]: a list asked for
  /// before it is old, and goes neither to the cache nor to the screen.
  int get cacheRun => _cacheRun;
  int _cacheRun = 0;

  /// Lists are numbered as they are asked for. Ranges share days, so each day
  /// remembers which list wrote it: an older one does not replace it.
  int _lists = 0;
  final _writtenBy = <String, int>{};

  static const boxName = 'appointments_cache';
  static final _ymd = DateFormat('yyyy-MM-dd');

  static String dayKey(DateTime day) => _ymd.format(day);

  static List<DateTime> _days(DateTime from, DateTime to) => [
        for (var d = from; !d.isAfter(to); d = DateTime(d.year, d.month, d.day + 1))
          d
      ];

  /// Appointments whose local date is in `[from, to]` (inclusive), sorted by
  /// `startsAt` asc. `from`/`to` are local (Asia/Baku) calendar days. With a
  /// [status] the days are not whole, so nothing goes to the cache (FB-13b).
  Future<List<Appointment>> list(DateTime from, DateTime to,
          {AppointmentStatus? status}) =>
      apiCall(() async {
        final run = _cacheRun;
        final number = ++_lists;
        final r = await _dio.get<Map<String, dynamic>>(
          '/v1/appointments',
          queryParameters: {
            'from': _ymd.format(from),
            'to': _ymd.format(to),
            if (status != null) 'status': status.api,
          },
        );
        final items = (r.data!['items'] as List).cast<Map<String, dynamic>>();
        final list = [
          for (final j in items) Appointment.fromApi(api.Appointment.fromJson(j))
        ];
        if (status != null) return list;
        final byDay = {
          for (final d in _days(from, to)) d: <Map<String, dynamic>>[]
        };
        for (final (i, a) in list.indexed) {
          byDay[a.day]?.add(items[i]);
        }
        await _writeCache(byDay, run, number);
        return list;
      });

  Future<Appointment> get(String id) => apiCall(() async {
        final r = await _dio.get<Map<String, dynamic>>('/v1/appointments/$id');
        return Appointment.fromApi(api.Appointment.fromJson(r.data!));
      });

  /// [priceAmount]: the final price with `completed` (FB-13a), the one before
  /// it with `scheduled` (undo, FB-13b).
  Future<Appointment> changeStatus(String id, AppointmentStatus status,
          {String? priceAmount}) =>
      apiCall(() async {
        final r = await _dio.post<Map<String, dynamic>>(
          '/v1/appointments/$id/status',
          data: {
            'status': status.api,
            if (priceAmount != null) 'priceAmount': priceAmount,
          },
        );
        return _written(r.data!);
      });

  /// `POST /v1/appointments` (UI-26 rule 1).
  Future<Appointment> create(Map<String, Object?> body) => apiCall(() async {
        final r = await _dio.post<Map<String, dynamic>>('/v1/appointments', data: body);
        return _written(r.data!);
      });

  /// `PATCH /v1/appointments/{id}`: changed fields only (UI-26 rule 3).
  Future<Appointment> update(String id, Map<String, Object?> body) =>
      apiCall(() async {
        final r = await _dio.patch<Map<String, dynamic>>('/v1/appointments/$id',
            data: body);
        return _written(r.data!);
      });

  /// The server accepted a write and answered [json].
  Future<Appointment> _written(Map<String, dynamic> json) async {
    _cacheRun++;
    final saved = Appointment.fromApi(api.Appointment.fromJson(json));
    await _replaceInCache(saved, json);
    return saved;
  }

  /// `GET /v1/clients?query=` for the client picker (1–60 chars).
  /// [total] counts every match, [items] are the first page of them.
  Future<({List<api.ClientRef> items, int total})> searchClients(String query) =>
      apiCall(() async {
        final r = await _dio.get<Map<String, dynamic>>('/v1/clients',
            queryParameters: {'query': query});
        return (
          items: [
            for (final j
                in (r.data!['items'] as List).cast<Map<String, dynamic>>())
              api.ClientRef.fromJson(j)
          ],
          total: r.data!['totalItems'] as int,
        );
      });

  /// The cached appointments of a range, or null unless every day of it is
  /// cached.
  Future<List<Appointment>?> cached(DateTime from, DateTime to) async {
    final byDay = await cachedDays(from, to);
    return byDay.length < _days(from, to).length
        ? null
        : [for (final day in byDay.values) ...day];
  }

  /// The days of a range that are cached. Never throws: a missing key or a
  /// cipher failure just yields no cached data.
  Future<Map<DateTime, List<Appointment>>> cachedDays(
      DateTime from, DateTime to) async {
    try {
      final box = await _cache.open<String>(boxName);
      return {
        for (final d in _days(from, to))
          if (box.get(dayKey(d)) case final String raw)
            d: [
              for (final j in (jsonDecode(raw) as List).cast<Map<String, dynamic>>())
                Appointment.fromApi(api.Appointment.fromJson(j))
            ]
      };
    } catch (_) {
      return const {};
    }
  }

  /// The cached days have only the new version of an appointment: it leaves the
  /// day it was on and joins its day (TECH-159). A day that is not cached is not
  /// made: with one appointment it would look whole. After a sign-out no day is
  /// left, so nothing is written.
  Future<void> _replaceInCache(
      Appointment saved, Map<String, dynamic> json) async {
    try {
      final box = await _cache.open<String>(boxName);
      final changed = <String, String>{};
      for (final String day in box.keys) {
        final before =
            (jsonDecode(box.get(day)!) as List).cast<Map<String, dynamic>>();
        final after = [for (final j in before) if (j['id'] != saved.id) j];
        if (day == dayKey(saved.day)) {
          final next = after.indexWhere((j) =>
              DateTime.parse(j['startsAt'] as String).isAfter(saved.startsAt));
          after.insert(next < 0 ? after.length : next, json);
        } else if (after.length == before.length) {
          continue;
        }
        changed[day] = jsonEncode(after);
      }
      await box.putAll(changed);
    } catch (_) {
      // The change is saved on the server anyway.
    }
  }

  /// A client was deleted (CLIENT-02 rule 23) or has a new name or phone
  /// (TECH-159): the old ones may be in any cached day.
  Future<void> clearCache() async {
    _cacheRun++;
    try {
      await (await _cache.open<String>(boxName)).clear();
    } catch (_) {
      // The client is changed anyway.
    }
  }

  Future<void> _writeCache(
      Map<DateTime, List<Map<String, dynamic>>> byDay, int run, int number) async {
    try {
      final box = await _cache.open<String>(boxName);
      if (run != _cacheRun) return;
      final entries = {
        for (final e in byDay.entries)
          if ((_writtenBy[dayKey(e.key)] ?? 0) < number)
            dayKey(e.key): jsonEncode(e.value)
      };
      for (final day in entries.keys) {
        _writtenBy[day] = number;
      }
      await box.putAll(entries);
      // Past days would pile up on the phone. What the current month's grid
      // shows and the last 7 days stay. Once a day: a past month opened
      // today can be reopened offline (M-2).
      final today = bakuToday();
      if (_cleanedOn == dayKey(today)) return;
      _cleanedOn = dayKey(today);
      final first = DateTime(today.year, today.month);
      final grid = DateTime(first.year, first.month, 2 - first.weekday);
      final week = DateTime(today.year, today.month, today.day - 7);
      final oldest = dayKey(grid.isBefore(week) ? grid : week);
      await box.deleteAll([
        for (final String k in box.keys)
          if (!entries.containsKey(k) && k.compareTo(oldest) < 0) k
      ]);
    } catch (_) {
      // Caching is best-effort; a failure must not break a successful load.
    }
  }
}
