// FB-10: the mock answers `/v1/me/special-days` as the server does.
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/mock/mock_adapter.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';

void main() {
  late Dio dio;
  setUp(() => dio = Dio(BaseOptions(
      baseUrl: 'http://mock', validateStatus: (_) => true))
    ..httpClientAdapter = MockAdapter());

  // The mock's own clock. Its vacation covers today … today + 10, its one-day
  // day off is today + 20.
  final now = DateTime.now().toUtc().add(const Duration(hours: 4));
  String day(int n) => formatYmd(DateTime.utc(now.year, now.month, now.day + n));

  Map<String, Object?> hours(
          [String start = '10:00',
          String end = '17:00',
          List<(String, String)> breaks = const []]) =>
      {
        'start': start,
        'end': end,
        'breaks': [for (final b in breaks) {'start': b.$1, 'end': b.$2}],
      };

  Future<(int?, Map)> put(String date, [Map<String, Object?>? body]) async {
    final r = await dio.put<Map>('/v1/me/special-days/$date', data: body ?? hours());
    return (r.statusCode, r.data!);
  }

  Future<List<String>> dates() async => [
        for (final d in (await dio.get<Map>('/v1/me/special-days')).data!['items'] as List)
          (d as Map)['date'] as String
      ];
  Future<List> daysOff() async =>
      (await dio.get<Map>('/v1/me/days-off')).data!['items'] as List;

  test('PUT: create, replace, sorted dates and breaks', () async {
    expect((await put(day(30))).$1, 200);
    final (status, body) = await put(day(15),
        hours('10:00', '19:00', [('15:00', '15:15'), ('13:00', '14:00')]));
    expect(status, 200);
    expect(body['date'], day(15));
    expect(body['breaks'], [
      {'start': '13:00', 'end': '14:00'},
      {'start': '15:00', 'end': '15:15'},
    ]);
    await put(day(30), hours('09:00', '12:00'));
    expect(await dates(), [day(15), day(30)]);
  });

  test('date: format, min, max — before the body', () async {
    for (final (date, code) in [
      ('24-12-2026', 'format'),
      ('2026-02-30', 'format'),
      (day(-1), 'min'),
      (day(366), 'max'),
    ]) {
      final (status, body) = await put(date, {});
      expect(status, 400, reason: date);
      expect(body['code'], 'VALIDATION_ERROR');
      expect(body['details']['fields'], [
        {'field': 'date', 'code': code}
      ]);
    }
    expect((await put(day(365))).$1, 200);
  });

  test('body: every wrong field at once', () async {
    final (status, body) = await put(day(15), {
      'end': '24:00',
      'breaks': [
        {'start': '9:00', 'end': '10:00'}
      ],
    });
    expect(status, 400);
    expect(body['details']['fields'], [
      {'field': 'start', 'code': 'required'},
      {'field': 'end', 'code': 'pattern'},
      {'field': 'breaks[0].start', 'code': 'pattern'},
    ]);
    expect((await put(day(15), {'start': '10:00', 'end': '17:00'})).$2['details']['fields'],
        [
      {'field': 'breaks', 'code': 'required'}
    ]);
  });

  test('WORKING_HOURS_INVALID: reason, breakIndex, weekday', () async {
    const pause = ('12:00', '12:15');
    for (final (body, reason, index) in [
      (hours('10:10'), 'not_on_grid', null),
      (hours('17:00', '10:00'), 'start_not_before_end', null),
      (hours('10:00', '17:00', [pause, pause, pause, pause]), 'too_many_breaks', null),
      (hours('10:00', '17:00', [('12:05', '13:00')]), 'not_on_grid', 0),
      (hours('10:00', '17:00', [('13:00', '12:00')]), 'break_start_not_before_end', 0),
      (hours('10:00', '14:00', [('12:30', '15:00')]), 'break_outside_hours', 0),
      (
        hours('10:00', '17:00', [('12:30', '13:30'), ('12:00', '13:00')]),
        'break_overlap',
        1
      ),
    ]) {
      final (status, answer) = await put(day(15), body);
      expect((status, answer['code']), (400, 'WORKING_HOURS_INVALID'));
      expect(answer['details'], {
        'weekday': DateTime.parse(day(15)).weekday,
        'reason': reason,
        if (index != null) 'breakIndex': index,
      });
    }
    // Touching breaks are fine.
    expect(
        (await put(day(15),
                hours('10:00', '17:00', [('12:00', '13:00'), ('13:00', '13:15')])))
            .$1,
        200);
  });

  test('a longer day off → 409 with its id; a one-day one is deleted', () async {
    final before = await daysOff();
    final (status, body) = await put(day(5));
    expect((status, body['code']), (409, 'DAY_OFF_OVERLAP'));
    expect(body['details']['conflictingDayOffId'], before.first['id']);
    expect(await dates(), isEmpty);

    expect((await put(day(20))).$1, 200);
    expect([for (final d in await daysOff()) d['id']], [before.first['id']]);
  });

  test('a saved day off deletes the special days of its range', () async {
    await put(day(13));
    await put(day(15));
    await put(day(17));
    final r = await dio.post<Map>('/v1/me/days-off',
        data: {'startDate': day(15), 'endDate': day(16), 'label': null});
    expect(r.statusCode, 201);
    expect(await dates(), [day(13), day(17)]);
    await dio.patch<Map>('/v1/me/days-off/${r.data!['id']}', data: {'endDate': day(17)});
    expect(await dates(), [day(13)]);
  });

  test('DELETE: 204, then 404; a past date 404, a wrong one 400', () async {
    Future<int?> delete(String date) async =>
        (await dio.delete<Object>('/v1/me/special-days/$date')).statusCode;
    await put(day(15));
    expect(await delete(day(15)), 204);
    expect(await delete(day(15)), 404);
    expect(await delete(day(-1)), 404);
    expect(await delete('2026-02-30'), 400);
  });

  test('POST days-off on a past date → DAY_OFF_INVALID start_in_past', () async {
    final r = await dio.post<Map>('/v1/me/days-off',
        data: {'startDate': day(-1), 'endDate': day(-1), 'label': null});
    expect(r.statusCode, 400);
    expect(r.data!['details'], {'reason': 'start_in_past'});
  });
}
