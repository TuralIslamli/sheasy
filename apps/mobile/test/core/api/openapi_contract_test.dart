import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'openapi_contract.dart';

void main() {
  List<String> check(String method, String path,
          {Map<String, Object>? query, Object? body}) =>
      contractProblems(RequestOptions(
          baseUrl: 'https://api.test',
          method: method,
          path: path,
          queryParameters: query,
          data: body));

  const slug = '/v1/me/profile/slug-availability';
  const service = {'name': 'Masaj', 'durationMinutes': 60, 'priceAmount': '30.00'};

  test('requests of the spec have no problems', () {
    expect(check('GET', slug, query: {'slug': 'a-b'}), isEmpty);
    expect(check('GET', '/v1/appointments/a1'), isEmpty);
    expect(check('POST', '/v1/services', body: service), isEmpty);
    expect(check('POST', '/v1/auth/logout-all'), isEmpty);
  });

  test('unknown path, unknown method', () {
    expect(check('GET', '/v1/nope'), ['GET /v1/nope is not in the spec']);
    expect(check('PUT', '/v1/services'), ['PUT /v1/services is not in the spec']);
  });

  test('query: unknown and missing required (SLUG-01)', () {
    expect(check('GET', slug, query: {'value': 'a-b'}), [
      'GET $slug: query parameter «value» is not in the spec',
      'GET $slug: required query parameter «slug» is missing',
    ]);
  });

  test('body: unknown field, missing required, no body, unexpected body', () {
    expect(check('POST', '/v1/services', body: {...service, 'price': 1}),
        ['POST /v1/services: body field «price» is not in the spec']);
    expect(check('POST', '/v1/services', body: {...service}..remove('name')),
        ['POST /v1/services: required body field «name» is missing']);
    expect(check('POST', '/v1/services'), hasLength(3));
    expect(check('POST', '/v1/auth/logout-all', body: {'a': 1}),
        ['POST /v1/auth/logout-all: a body is sent, the spec has none']);
  });

  test('oneOf: one whole variant fits, a mix or a part does not', () {
    expect(check('DELETE', '/v1/me', body: {'challengeId': 'c', 'code': '1'}), isEmpty);
    expect(check('DELETE', '/v1/me', body: {'challengeId': 'c'}),
        ['DELETE /v1/me: required body field «code» is missing']);
    expect(
        check('DELETE', '/v1/me',
            body: {'challengeId': 'c', 'code': '1', 'rawNonce': 'n'}),
        ['DELETE /v1/me: body field «rawNonce» is not in the spec']);
  });
}
