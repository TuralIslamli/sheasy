import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'openapi_contract.dart';

typedef Handler = Future<(int, Object)> Function(RequestOptions o);

/// Test HttpClientAdapter: records requests, answers through [handler]. A
/// request that `specs/api.openapi.yaml` does not know fails the test (TECH-71).
class FakeBackend implements HttpClientAdapter {
  FakeBackend(this.handler, {this.checkContract = true});

  final Handler handler;

  /// false only where the test sends a made-up request, not one of the app.
  final bool checkContract;
  final requests = <RequestOptions>[];

  /// Set → a write (not GET) waits for it and gets its answer; null in it → the
  /// answer of [handler].
  Completer<(int, Object)?>? write;

  /// Extra response headers of the next answers (e.g. `retry-after`).
  final headers = <String, String>{};

  int count(String path) => requests.where((r) => r.path == path).length;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    if (checkContract) {
      // Not thrown here: the app would catch it as a failed request. The same
      // for a spec that is missing or cannot be read.
      List<String> problems;
      try {
        problems = contractProblems(options);
      } catch (e) {
        problems = ['${options.method} ${options.uri.path}: the check failed: $e'];
      }
      if (problems.isNotEmpty) {
        addTearDown(() => fail('OpenAPI contract:\n${problems.join('\n')}'));
      }
    }
    final held = options.method == 'GET' ? null : await write?.future;
    final (status, body) = held ?? await handler(options);
    final raw = body is RawBody ? body : null;
    return ResponseBody.fromString(raw?.text ?? jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [raw?.type ?? Headers.jsonContentType],
      for (final h in headers.entries) h.key: [h.value],
    });
  }

  @override
  void close({bool force = false}) {}
}

/// An answer sent as it is, not as JSON.
class RawBody {
  const RawBody(this.text, [this.type = Headers.jsonContentType]);

  final String text;
  final String type;
}

/// TECH-116: what may come with 200 instead of the body of the contract. The
/// page quotes data that must not reach the log.
const offContract = <String, Object>{
  'an empty body': RawBody(''),
  '{}': <String, Object>{},
  'a JSON list': <Object>[],
  'HTML': RawBody('<html>$leaked</html>', 'text/html; charset=utf-8'),
  'broken JSON': RawBody('{"name": "$leaked'),
};
const leaked = 'Leyla +994501112233 leyla@salon.az';

Map<String, Object> err(String code) =>
    {'code': code, 'message': code, 'traceId': 't'};

Map<String, Object> tokens(String access, String refresh) => {
      'accessToken': access,
      'refreshToken': refresh,
      'tokenType': 'Bearer',
      'expiresInSeconds': 900,
      'refreshExpiresInSeconds': 2592000,
    };
