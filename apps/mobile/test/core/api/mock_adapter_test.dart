import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/mock/mock_adapter.dart';

void main() {
  test('BOOK-04: `unseen=true` and POST /seen', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://mock'))
      ..httpClientAdapter = MockAdapter();
    Future<List> unseen() async => (await dio.get<Map>('/v1/appointments',
            queryParameters: {'unseen': true}))
        .data!['items'] as List;
    final a = (await unseen()).single as Map;
    expect(a['source'], 'online');
    for (var i = 0; i < 2; i++) {
      final r = await dio.post<Object>('/v1/appointments/${a['id']}/seen');
      expect(r.statusCode, 204);
      expect(await unseen(), isEmpty);
    }
  });

  test('TECH-56: PATCH /v1/appointments/{id} applies clientId and client', () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://mock'))
      ..httpClientAdapter = MockAdapter();
    Future<Map> get(String path) async => (await dio.get<Map>(path)).data!;
    final items = (await get('/v1/appointments'))['items'] as List;
    final a = items.firstWhere((x) => x['status'] == 'scheduled') as Map;
    final other = items.firstWhere((x) =>
        x['client']['id'] != a['client']['id'] &&
        x['client']['phoneNumber'] != null) as Map;
    // allowOverlap: the mock asks about overlaps on any edit.
    Future<Map> patch(Map<String, Object?> body) async => (await dio.patch<Map>(
            '/v1/appointments/${a['id']}',
            data: {...body, 'allowOverlap': true}))
        .data!['client'] as Map;

    expect(await patch({'notes': 'x'}), a['client']);
    expect(await patch({'clientId': other['client']['id']}), other['client']);

    final kamran = await patch({
      'client': {'name': 'Kamran', 'phoneNumber': '+994509998877'}
    });
    expect(kamran['name'], 'Kamran');
    expect(kamran['phoneNumber'], '+994509998877');
    expect((await get('/v1/clients/${kamran['id']}'))['name'], 'Kamran');

    // A known number is that client with the stored name (rule 3).
    expect(
        await patch({
          'client': {'name': 'Someone', 'phoneNumber': other['client']['phoneNumber']}
        }),
        other['client']);
    final noPhone = await patch({
      'client': {'name': 'Aysel'}
    });
    expect(noPhone['name'], 'Aysel');
    expect(noPhone['phoneNumber'], isNull);
    expect(noPhone['id'], isNot(kamran['id']));
  });

  test('FB-13a: priceAmount with the status and on a completed appointment',
      () async {
    final dio = Dio(BaseOptions(
        baseUrl: 'http://mock', validateStatus: (_) => true))
      ..httpClientAdapter = MockAdapter();
    final past = (await dio.post<Map>('/v1/appointments', data: {
      'client': {'name': 'Aysel'},
      'serviceName': 'Manikür',
      'priceAmount': '20.00',
      'startsAt': DateTime.now()
          .toUtc()
          .subtract(const Duration(days: 2))
          .toIso8601String(),
      'allowOverlap': true,
    }))
        .data!;
    final url = '/v1/appointments/${past['id']}';
    Future<Response<Map>> status(Map<String, Object?> body) =>
        dio.post<Map>('$url/status', data: body);
    Future<Response<Map>> patch(Map<String, Object?> body) =>
        dio.patch<Map>(url, data: body);
    Map field(Response<Map> r) => ((r.data!['details'] as Map)['fields']
        as List).single as Map;

    // Before the transition check: cancelled → cancelled would be allowed.
    for (final next in ['cancelled', 'no_show']) {
      final r = await status({'status': next, 'priceAmount': '10.00'});
      expect(r.statusCode, 400);
      expect(field(r), {'field': 'priceAmount', 'code': 'format'});
    }
    for (final (value, code) in [
      ('1.234', 'pattern'),
      ('10000.01', 'max'),
      (25, 'format'),
    ]) {
      final r = await status({'status': 'completed', 'priceAmount': value});
      expect(r.statusCode, 400);
      expect(field(r), {'field': 'priceAmount', 'code': code});
    }

    var r = await status({'status': 'completed', 'priceAmount': '25'});
    expect(r.data!['status'], 'completed');
    expect(r.data!['priceAmount'], '25.00');

    r = await patch({'priceAmount': '30.00', 'allowOverlap': true});
    expect(r.statusCode, 200);
    expect(r.data!['priceAmount'], '30.00');
    expect(r.data!['status'], 'completed');

    // FB-13b: undo brings back the price too; the filter knows the status.
    r = await status({'status': 'scheduled', 'priceAmount': '20'});
    expect((r.data!['status'], r.data!['priceAmount']), ('scheduled', '20.00'));
    final day = (past['startsAt'] as String).substring(0, 10);
    Future<Iterable> ids(String status) async => ((await dio.get<Map>(
            '/v1/appointments',
            queryParameters: {'from': day, 'to': day, 'status': status}))
        .data!['items'] as List)
        .map((a) => a['id']);
    expect(await ids('scheduled'), contains(past['id']));
    expect(await ids('completed'), isNot(contains(past['id'])));
    r = await status({'status': 'completed', 'priceAmount': '30'});

    r = await patch({'priceAmount': '40.00', 'notes': 'x'});
    expect(r.statusCode, 409);
    expect(r.data!['code'], 'APPOINTMENT_NOT_EDITABLE');

    await status({'status': 'no_show'});
    expect((await patch({'priceAmount': '40.00'})).statusCode, 409);
    expect((await dio.get<Map>(url)).data!['priceAmount'], '30.00');
  });

  test('CLIENT-02 M13: delete a client, then every list still answers', () async {
    final dio = Dio(BaseOptions(
        baseUrl: 'http://mock', validateStatus: (_) => true))
      ..httpClientAdapter = MockAdapter();
    Future<Map> get(String path) async => (await dio.get<Map>(path)).data!;
    Future<Map> add(String name, String phone, int days) async =>
        (await dio.post<Map>('/v1/appointments', data: {
          'client': {'name': name, 'phoneNumber': phone},
          'serviceName': 'Manikür',
          'priceAmount': '20.00',
          'notes': 'x',
          'startsAt': DateTime.now()
              .toUtc()
              .add(Duration(days: days))
              .toIso8601String(),
          'allowOverlap': true,
        }))
            .data!;
    Future<Response<Object?>> delete(Object? id) =>
        dio.delete<Object?>('/v1/clients/$id');

    // A future appointment: refused, nothing changes.
    final future = await add('Kamran', '+994501112233', 3);
    var r = await delete(future['client']['id']);
    expect(r.statusCode, 409);
    expect((r.data! as Map)['code'], 'CLIENT_HAS_APPOINTMENTS');
    expect((await get('/v1/appointments/${future['id']}'))['client'], isNotNull);

    final past = await add('Aysel', '+994501112244', -2);
    final id = past['client']['id'];
    final before = (await get('/v1/clients'))['totalItems'] as int;
    r = await delete(id);
    expect(r.statusCode, 204);
    expect((await delete(id)).statusCode, 404);
    expect((await get('/v1/clients'))['totalItems'], before - 1);
    expect((await get('/v1/clients/$id'))['code'], 'NOT_FOUND');
    final url = '/v1/appointments/${past['id']}';
    expect(await get(url), {
      ...past,
      'client': null,
      'bookedName': null,
      'notes': null,
    });
    expect((await get('/v1/appointments'))['items'], isNotEmpty);
    expect((await get('/v1/me/schedule-conflicts'))['items'], isNotEmpty);
    expect((await get('/v1/clients/${future['client']['id']}/appointments'))['items'],
        hasLength(1));

    // TECH-75: a known number is that client, as on the server.
    expect((await add('Nigar', '+994501112233', 4))['client'], future['client']);

    Future<Response<Map>> patch(Map<String, Object?> body) =>
        dio.patch<Map>(url, data: {...body, 'allowOverlap': true});
    expect((await patch({'notes': 'y'})).data!['client'], isNull);
    expect((await patch({'clientId': id})).data!['code'], 'CLIENT_NOT_FOUND');
    expect((await patch({'clientId': future['client']['id']})).data!['client'],
        future['client']);
    expect(
        (await dio.post<Map>('/v1/appointments', data: {
          'clientId': id,
          'serviceName': 'Manikür',
          'startsAt': '2026-12-01T08:00:00Z',
          'allowOverlap': true,
        }))
            .data!['code'],
        'CLIENT_NOT_FOUND');
  });
}
