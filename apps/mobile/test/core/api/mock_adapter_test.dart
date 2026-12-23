import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/mock/mock_adapter.dart';

void main() {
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
}
