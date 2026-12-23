import 'package:dio/dio.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart' as api;
import 'package:sheasy/features/calendar/domain/appointment.dart';

/// `GET /v1/clients`, `GET/PATCH/DELETE /v1/clients/{id}`,
/// `GET /v1/clients/{id}/appointments` (OpenAPI 0.5.0).
///
/// Nothing is cached on disk: the first page is cheap and client data is PII
/// (D-48). The query string is never logged (SafeLogInterceptor).
class ClientsRepository {
  ClientsRepository(this._dio);

  static const pageSize = 20;

  final Dio _dio;

  Future<api.ClientPage> list({String? query, int page = 0}) => _call(() async {
        final r = await _dio.get<Map<String, dynamic>>('/v1/clients',
            queryParameters: {
              if (query != null) 'query': query,
              'page': page,
              'size': pageSize,
            });
        return api.ClientPage.fromJson(r.data!);
      });

  /// The client with exactly this number (9 national digits), if any.
  Future<api.ClientRef?> findByPhone(String digits) async {
    final phone = '+994$digits';
    for (final c in (await list(query: digits)).items) {
      if (c.phoneNumber == phone) {
        return api.ClientRef(id: c.id, name: c.name, phoneNumber: phone);
      }
    }
    return null;
  }

  Future<api.Client> get(String id) => _call(() async {
        final r = await _dio.get<Map<String, dynamic>>('/v1/clients/$id');
        return api.Client.fromJson(r.data!);
      });

  Future<api.Client> update(String id, Map<String, Object?> body) =>
      _call(() async {
        final r =
            await _dio.patch<Map<String, dynamic>>('/v1/clients/$id', data: body);
        return api.Client.fromJson(r.data!);
      });

  /// `NOT_FOUND` is a success: deleted on another phone, or the first answer
  /// got lost (CLIENT-02 rule 22).
  Future<void> delete(String id) async {
    try {
      await _call(() => _dio.delete<void>('/v1/clients/$id'));
    } on ApiError catch (e) {
      if (e.code != 'NOT_FOUND') rethrow;
    }
  }

  /// Newest first. shortcut: one page of 100 (API maximum), no «load more»
  /// for the history; add paging if a client can have more than 100 visits.
  Future<List<Appointment>> history(String id) => _call(() async {
        final r = await _dio.get<Map<String, dynamic>>(
            '/v1/clients/$id/appointments',
            queryParameters: {'size': 100});
        return [
          for (final j in (r.data!['items'] as List).cast<Map<String, dynamic>>())
            Appointment.fromApi(api.Appointment.fromJson(j))
        ];
      });

  Future<T> _call<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on DioException catch (e) {
      throw ApiError.from(e);
    }
  }
}
