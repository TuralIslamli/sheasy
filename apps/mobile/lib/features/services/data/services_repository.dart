import 'package:dio/dio.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart';

/// `GET/POST /v1/services`, `PATCH/DELETE /v1/services/{id}` (OpenAPI 0.5.0).
class ServicesRepository {
  ServicesRepository(this._dio);

  final Dio _dio;

  Future<List<Service>> list() => _call(() async {
        final r = await _dio.get<Map<String, dynamic>>('/v1/services');
        return [
          for (final j in r.data!['items'] as List)
            Service.fromJson(j as Map<String, dynamic>)
        ];
      });

  Future<Service> create(Map<String, Object> body) => _call(() async {
        final r = await _dio.post<Map<String, dynamic>>('/v1/services', data: body);
        return Service.fromJson(r.data!);
      });

  Future<Service> update(String id, Map<String, Object> body) => _call(() async {
        final r =
            await _dio.patch<Map<String, dynamic>>('/v1/services/$id', data: body);
        return Service.fromJson(r.data!);
      });

  Future<void> delete(String id) =>
      _call(() => _dio.delete<Object>('/v1/services/$id'));

  Future<T> _call<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on DioException catch (e) {
      throw ApiError.from(e);
    }
  }
}
