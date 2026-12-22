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
/// The last loaded range is cached in the encrypted Hive box
/// `appointments_cache` (business rule 6, D-48): a read-through for instant
/// display, always revalidated by a live request. The cache is wiped on
/// logout / session expiry / account deletion via [SecureCache.wipe].
class AppointmentsRepository {
  AppointmentsRepository(this._dio, this._cache);

  final Dio _dio;
  final SecureCache _cache;

  /// The day of the last clean-up of past ranges, yyyy-MM-dd.
  String? _cleanedOn;

  static const boxName = 'appointments_cache';
  static final _ymd = DateFormat('yyyy-MM-dd');

  static String rangeKey(DateTime from, DateTime to) =>
      '${_ymd.format(from)}_${_ymd.format(to)}';

  /// Appointments whose local date is in `[from, to]` (inclusive), sorted by
  /// `startsAt` asc. `from`/`to` are local (Asia/Baku) calendar days.
  Future<List<Appointment>> list(DateTime from, DateTime to) => _call(() async {
        final r = await _dio.get<Map<String, dynamic>>(
          '/v1/appointments',
          queryParameters: {
            'from': _ymd.format(from),
            'to': _ymd.format(to),
          },
        );
        final items = (r.data!['items'] as List).cast<Map<String, dynamic>>();
        await _writeCache(rangeKey(from, to), items);
        return [for (final j in items) Appointment.fromApi(api.Appointment.fromJson(j))];
      });

  Future<Appointment> get(String id) => _call(() async {
        final r = await _dio.get<Map<String, dynamic>>('/v1/appointments/$id');
        return Appointment.fromApi(api.Appointment.fromJson(r.data!));
      });

  Future<Appointment> changeStatus(String id, AppointmentStatus status) =>
      _call(() async {
        final r = await _dio.post<Map<String, dynamic>>(
          '/v1/appointments/$id/status',
          data: {'status': status.api},
        );
        return Appointment.fromApi(api.Appointment.fromJson(r.data!));
      });

  /// `POST /v1/appointments` (UI-26 rule 1).
  Future<Appointment> create(Map<String, Object?> body) => _call(() async {
        final r = await _dio.post<Map<String, dynamic>>('/v1/appointments', data: body);
        return Appointment.fromApi(api.Appointment.fromJson(r.data!));
      });

  /// `PATCH /v1/appointments/{id}`: changed fields only (UI-26 rule 3).
  Future<Appointment> update(String id, Map<String, Object?> body) =>
      _call(() async {
        final r = await _dio.patch<Map<String, dynamic>>('/v1/appointments/$id',
            data: body);
        return Appointment.fromApi(api.Appointment.fromJson(r.data!));
      });

  /// `GET /v1/clients?query=` for the client picker (1–60 chars).
  Future<List<api.ClientRef>> searchClients(String query) => _call(() async {
        final r = await _dio.get<Map<String, dynamic>>('/v1/clients',
            queryParameters: {'query': query});
        return [
          for (final j in (r.data!['items'] as List).cast<Map<String, dynamic>>())
            api.ClientRef.fromJson(j)
        ];
      });

  /// Last cached snapshot for a range, or null if none. Never throws:
  /// a missing key or a cipher failure just yields no cached data.
  Future<List<Appointment>?> cached(DateTime from, DateTime to) async {
    try {
      final box = await _cache.open<String>(boxName);
      final raw = box.get(rangeKey(from, to));
      if (raw == null) return null;
      final items = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
      return [
        for (final j in items) Appointment.fromApi(api.Appointment.fromJson(j))
      ];
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeCache(String key, List<Map<String, dynamic>> items) async {
    try {
      final box = await _cache.open<String>(boxName);
      await box.put(key, jsonEncode(items));
      // Ranges that ended before today would pile up on the phone, one per day.
      // Once a day: a past month opened today can be reopened offline (M-2).
      final today = _ymd.format(bakuToday());
      if (_cleanedOn == today) return;
      _cleanedOn = today;
      await box.deleteAll([
        for (final String k in box.keys)
          if (k != key && k.split('_').last.compareTo(today) < 0) k
      ]);
    } catch (_) {
      // Caching is best-effort; a failure must not break a successful load.
    }
  }

  Future<T> _call<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on DioException catch (e) {
      throw ApiError.from(e);
    }
  }
}
