import 'package:dio/dio.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';

/// `GET /v1/me/working-hours` and `PUT /v1/me/working-hours` (PROFILE-03).
class WorkingHoursRepository {
  WorkingHoursRepository(this._dio);

  final Dio _dio;

  Future<WeekState> get() => _call(() async {
        final r = await _dio.get<Map<String, dynamic>>('/v1/me/working-hours');
        final items = r.data!['days'] as List? ?? r.data!['items'] as List? ?? [];
        return parseWeekFromApi(items);
      });

  Future<void> put(WeekState week) => _call(() async {
        final days = [
          for (var i = 0; i < week.length; i++) week[i].toApiDay(i + 1),
        ];
        await _dio.put<Object>(
          '/v1/me/working-hours',
          data: {'days': days},
        );
      });

  Future<T> _call<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on DioException catch (e) {
      throw ApiError.from(e);
    }
  }
}
