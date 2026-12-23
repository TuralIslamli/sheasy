import 'package:dio/dio.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/features/schedule/domain/special_days.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';

/// `GET/POST /v1/me/days-off`, `PATCH/DELETE /v1/me/days-off/{id}`,
/// `GET /v1/me/schedule-conflicts` (OpenAPI 0.5.0, D-43) and
/// `/v1/me/special-days` (OpenAPI 0.9.0, FB-10).
/// Labels and client data are never logged.
class DaysOffRepository {
  DaysOffRepository(this._dio);

  final Dio _dio;

  Future<List<DayOff>> list() => _call(() async {
        final r = await _dio.get<Map<String, dynamic>>('/v1/me/days-off');
        return [
          for (final j in (r.data!['items'] as List).cast<Map<String, dynamic>>())
            DayOff.fromJson(j),
        ];
      });

  /// A single day sends `startDate == endDate`; an empty label is omitted.
  Future<DayOff> create(DateTime start, DateTime end, String? label) =>
      _call(() async {
        final r = await _dio.post<Map<String, dynamic>>('/v1/me/days-off',
            data: {
              'startDate': formatYmd(start),
              'endDate': formatYmd(end),
              if (label != null) 'label': label,
            });
        return DayOff.fromJson(r.data!);
      });

  /// [changes] holds only the changed fields (`startDate`, `endDate`, `label`).
  Future<DayOff> update(String id, Map<String, Object?> changes) =>
      _call(() async {
        final r = await _dio.patch<Map<String, dynamic>>('/v1/me/days-off/$id',
            data: changes);
        return DayOff.fromJson(r.data!);
      });

  Future<void> delete(String id) =>
      _call(() => _dio.delete<Object>('/v1/me/days-off/$id'));

  /// Closes one date (FB-10 rule 27); the server drops its special hours.
  Future<void> closeDay(DateTime date) =>
      _call(() => _dio.post<Object>('/v1/me/days-off', data: {
            'startDate': formatYmd(date),
            'endDate': formatYmd(date),
            'label': null,
          }));

  Future<List<SpecialDay>> specialDays() => _call(() async {
        final r = await _dio.get<Map<String, dynamic>>('/v1/me/special-days');
        return [
          for (final j in (r.data!['items'] as List).cast<Map<String, dynamic>>())
            SpecialDay.fromJson(j),
        ];
      });

  /// Creates or replaces; the server drops a single-date day off on [date].
  Future<void> putSpecialDay(DateTime date, DayState hours) =>
      _call(() => _dio.put<Object>('/v1/me/special-days/${formatYmd(date)}', data: {
            'start': hours.start.toHHmm(),
            'end': hours.end.toHHmm(),
            'breaks': [for (final b in sortedBreaks(hours)) b.toJson()],
          }));

  Future<void> deleteSpecialDay(DateTime date) =>
      _call(() => _dio.delete<Object>('/v1/me/special-days/${formatYmd(date)}'));

  /// Without [from] / [to] the server uses today … today + 365.
  Future<ScheduleConflicts> conflicts({DateTime? from, DateTime? to}) =>
      _call(() async {
        final r = await _dio.get<Map<String, dynamic>>(
            '/v1/me/schedule-conflicts',
            queryParameters: {
              if (from != null) 'from': formatYmd(from),
              if (to != null) 'to': formatYmd(to),
            });
        return ScheduleConflicts.fromJson(r.data!);
      });

  Future<T> _call<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on DioException catch (e) {
      throw ApiError.from(e);
    }
  }
}
