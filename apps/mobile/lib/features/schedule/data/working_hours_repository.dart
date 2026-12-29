import 'package:dio/dio.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';

/// `GET /v1/me/working-hours` and `PUT /v1/me/working-hours` (PROFILE-03).
class WorkingHoursRepository {
  WorkingHoursRepository(this._dio);

  final Dio _dio;

  Future<WeekState> get() => apiCall(() async {
        final r = await _dio.get<Map<String, dynamic>>('/v1/me/working-hours');
        return parseWeekFromApi(r.data!['days'] as List);
      });

  Future<void> put(WeekState week) => apiCall(() async {
        final days = [
          for (var i = 0; i < week.length; i++) week[i].toApiDay(i + 1),
        ];
        await _dio.put<Object>(
          '/v1/me/working-hours',
          data: {'days': days},
        );
      });
}
