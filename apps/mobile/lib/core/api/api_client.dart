import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:sheasy/core/api/api_config.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/auth_interceptor.dart';
import 'package:sheasy/core/api/mock/mock_adapter.dart';
import 'package:sheasy/core/storage/session_store.dart';

/// The app's Dio. [debug] and [mocks] exist so tests can build the release
/// configuration; the mock and log branches also sit behind the `kDebugMode`
/// constant, so release AOT drops them (F-11).
Dio buildApiDio({
  required SessionStore store,
  required Future<void> Function() onSessionExpired,
  String Function() languageCode = _az,
  void Function(bool offline)? onOffline,
  bool debug = kDebugMode,
  bool mocks = useMocks,
  HttpClientAdapter? adapter,
}) {
  final options = BaseOptions(
    baseUrl: apiBaseUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 20),
    contentType: Headers.jsonContentType,
    responseType: ResponseType.json,
  );
  final dio = Dio(options);
  final refreshDio = Dio(options);

  if (adapter != null) {
    dio.httpClientAdapter = adapter;
  } else if (kDebugMode && debug && mocks) {
    dio.httpClientAdapter = MockAdapter();
  }
  refreshDio.httpClientAdapter = dio.httpClientAdapter;

  final language = InterceptorsWrapper(onRequest: (o, h) {
    o.headers['Accept-Language'] = languageCode();
    h.next(o);
  });
  refreshDio.interceptors.add(language);
  dio.interceptors
    ..add(language)
    ..add(AuthInterceptor(
      store: store,
      dio: dio,
      refreshDio: refreshDio,
      onSessionExpired: onSessionExpired,
    ))
    ..add(InterceptorsWrapper(
      onResponse: (r, h) {
        onOffline?.call(false);
        // Another server's page with 200 is not a success, also where the app
        // does not read the body (TECH-116 rule 4).
        final data = r.data;
        if (data is String &&
            data.isNotEmpty &&
            !Transformer.isJsonMimeType(
                r.headers.value(Headers.contentTypeHeader))) {
          return h.reject(
              DioException(
                  requestOptions: r.requestOptions,
                  response: r,
                  error: const FormatException('not JSON')),
              true);
        }
        h.next(r);
      },
      onError: (e, h) {
        if (e.response != null || isUnreadableBody(e)) {
          onOffline?.call(false);
        } else if (!_saysNothingAboutConnection.contains(e.type)) {
          onOffline?.call(true);
        }
        h.next(e);
      },
    ));

  if (kDebugMode && debug) dio.interceptors.add(SafeLogInterceptor());
  return dio;
}

/// No response, but not «no connection» either (UI-20): the flag stays as it
/// is, or one slow request would make the strip blink (TECH-64 M-10).
const _saysNothingAboutConnection = {
  DioExceptionType.receiveTimeout,
  DioExceptionType.sendTimeout,
  DioExceptionType.cancel,
  DioExceptionType.badCertificate,
};

String _az() => 'az';

/// Debug only. Method, path and status — never headers, query or bodies, so
/// no tokens, codes or PII reach the log (UI-20 rule 3).
class SafeLogInterceptor extends Interceptor {
  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    _log(response.requestOptions, response.statusCode);
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _log(err.requestOptions, err.response?.statusCode ?? err.type.name);
    handler.next(err);
  }

  void _log(RequestOptions o, Object? status) =>
      debugPrint('[api] ${o.method} ${o.uri.path} → $status');
}
