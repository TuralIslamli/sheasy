import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

typedef Handler = Future<(int, Object)> Function(RequestOptions o);

/// Test HttpClientAdapter: records requests, answers through [handler].
class FakeBackend implements HttpClientAdapter {
  FakeBackend(this.handler);

  final Handler handler;
  final requests = <RequestOptions>[];

  /// Set → a write (not GET) waits for it and gets its answer; null in it → the
  /// answer of [handler].
  Completer<(int, Object)?>? write;

  int count(String path) => requests.where((r) => r.path == path).length;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final held = options.method == 'GET' ? null : await write?.future;
    final (status, body) = held ?? await handler(options);
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

Map<String, Object> err(String code) =>
    {'code': code, 'message': code, 'traceId': 't'};

Map<String, Object> tokens(String access, String refresh) => {
      'accessToken': access,
      'refreshToken': refresh,
      'tokenType': 'Bearer',
      'expiresInSeconds': 900,
      'refreshExpiresInSeconds': 2592000,
    };
