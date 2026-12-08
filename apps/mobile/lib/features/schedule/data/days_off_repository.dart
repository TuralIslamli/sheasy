import 'package:dio/dio.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';

/// `GET/POST /v1/me/days-off`, `PATCH/DELETE /v1/me/days-off/{id}` and
/// `GET /v1/me/schedule-conflicts` (OpenAPI 0.5.0, D-43).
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
