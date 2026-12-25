// TECH-69: everything that changes `bookingReadiness` on the server is seen by
// Home (`meProvider`) and by «Online qeyd» without a pull to refresh.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/features/online_booking/presentation/online_booking_screen.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/presentation/schedule_screen.dart';
import 'package:sheasy/features/services/presentation/services_screen.dart';

import '../../core/api/fake_backend.dart';
import '../auth/auth_harness.dart';
import '../schedule/schedule_harness.dart';
import 'online_booking_harness.dart';

const _services = 'Ən azı 1 xidmət əlavə edin';
const _hidden = 'Ən azı 1 xidməti online qeyddə göstərin';
const _hours = 'İş saatlarını təyin edin';

/// Computes the readiness from what was saved, like `ProfileService.missing`.
class _Server {
  _Server({this.services = const [], bool working = true})
      : week = weekW(override: {
          if (!working) for (var d = 1; d <= 7; d++) d: whDay(d, on: false)
        });

  List<Map<String, Object?>> services;
  List<Object> week;
  bool enabled = true;
  bool loseAnswer = false;

  Map<String, Object> _me() {
    final missing = [
      if (!services.any((s) => s['publicVisible'] == true)) 'services',
      if (!week.any((d) => (d as Map)['isWorking'] == true)) 'working_hours',
      if (!enabled) 'booking_disabled',
    ];
    return meJson(readyMe.copyWith(
        profile: readyMe.profile.copyWith(bookingEnabled: enabled),
        bookingReadiness:
            BookingReadiness(ready: missing.isEmpty, missing: missing)));
  }

  late final fake = FakeBackend((o) async {
    final body = o.data is Map ? Map<String, Object?>.from(o.data as Map) : null;
    switch ('${o.method} ${o.uri.path}') {
      case 'GET /v1/me':
        return (200, _me());
      case 'PATCH /v1/me/profile':
        enabled = body!['bookingEnabled'] as bool? ?? enabled;
        if (loseAnswer) {
          throw DioException.connectionError(
              requestOptions: o, reason: 'offline');
        }
        return (200, _me());
      case 'GET /v1/services':
        return (200, {'items': services});
      case 'POST /v1/services':
        services = [...services, service(body!)];
        return (201, services.last);
      case 'PATCH /v1/services/s1':
        services = [{...services.single, ...body!}];
        return (200, services.single);
      case 'GET /v1/me/working-hours':
        return (200, {'days': week});
      case 'PUT /v1/me/working-hours':
        week = (body!['days'] as List).cast<Object>();
        return (200, body);
      case 'GET /v1/me/days-off':
      case 'GET /v1/me/special-days':
        return (200, {'items': <Object>[]});
      case 'GET /v1/me/schedule-conflicts':
        return (200, conflictsBody([]));
    }
    return (404, err('NOT_FOUND'));
  });

  static Map<String, Object?> service(Map<String, Object?> body) => {
        'id': 's1',
        'currency': 'AZN',
        'isActive': true,
        'createdAt': '2026-12-01T08:00:00Z',
        'updatedAt': '2026-12-01T08:00:00Z',
        ...body,
      };
}

final _manikur = _Server.service({
  'name': 'Manikür',
  'durationMinutes': 45,
  'priceAmount': '30.00',
  'publicVisible': true,
});

/// Stands for Home: shows what `currentMeProvider` says and opens the screens.
Future<void> _pump(WidgetTester t, _Server s) => pumpAuth(t, s.fake,
        size: const Size(390, 1600),
        overrides: [
          bakuTodayProvider.overrideWithValue(testToday),
          secureCacheProvider.overrideWithValue(NoCache()),
          // The real provider, not the fixed one of the harness.
          meProvider.overrideWith((ref) async {
            final r = await ref
                .watch(apiClientProvider)
                .get<Map<String, dynamic>>('/v1/me');
            return MeResponse.fromJson(r.data!);
          }),
        ],
        home: Consumer(builder: (context, ref, _) {
          final ready = ref.watch(currentMeProvider)?.bookingReadiness.ready;
          return Scaffold(
            body: Column(children: [
              Text('ready: $ready'),
              for (final (name, screen) in const [
                ('online', OnlineBookingScreen()),
                ('services', ServicesScreen()),
                ('hours', ScheduleScreen()),
              ])
                TextButton(
                  onPressed: () => Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => screen)),
                  child: Text(name),
                ),
            ]),
          );
        }));

Future<void> _back(WidgetTester t) async {
  await t.binding.handlePopRoute();
  await settle(t);
}

Future<void> _addService(WidgetTester t) async {
  await tapText(t, 'İlk xidməti əlavə edin');
  await t.enterText(find.byType(TextField).at(0), 'Masaj');
  await t.enterText(find.byType(TextField).at(1), '30');
  await settle(t, 2);
  await tapText(t, 'Saxla');
}

Future<void> _toggleMonday(WidgetTester t) async {
  await tapText(t, 'Bazar ertəsi');
  await t.tap(find.byType(Switch));
  await settle(t, 3);
  await tapText(t, 'Saxla');
}

void main() {
  testWidgets('a service added outside «Online qeyd»: Home and the reopened '
      'checklist know', (t) async {
    await _pump(t, _Server());
    expect(find.text('ready: false'), findsOneWidget);
    await tapText(t, 'online');
    expect(find.text(_services), findsOneWidget);
    await _back(t);

    await tapText(t, 'services');
    await _addService(t);
    await _back(t);
    expect(find.text('ready: true'), findsOneWidget);
    await tapText(t, 'online');
    expect(find.text(_services), findsNothing);
    await drain(t);
  });

  testWidgets('a hidden service made visible from the checklist', (t) async {
    await _pump(t, _Server(services: [{..._manikur, 'publicVisible': false}]));
    await tapText(t, 'online');
    await tapText(t, _hidden);
    await tapText(t, 'Manikür');
    await t.tap(find.byType(Switch));
    await settle(t, 3);
    await tapText(t, 'Saxla');
    await _back(t);
    expect(find.text(_hidden), findsNothing);
    await _back(t);
    expect(find.text('ready: true'), findsOneWidget);
    await drain(t);
  });

  testWidgets('hours set from the checklist: the line goes, Home knows', (t) async {
    await _pump(t, _Server(services: [_manikur], working: false));
    await tapText(t, 'online');
    await tapText(t, _hours);
    await _toggleMonday(t);
    await _back(t);
    expect(find.text(_hours), findsNothing);
    await _back(t);
    expect(find.text('ready: true'), findsOneWidget);
    await drain(t);
  });

  testWidgets('the booking switch off and on again: Home knows', (t) async {
    await _pump(t, _Server(services: [_manikur]));
    expect(find.text('ready: true'), findsOneWidget);
    await tapText(t, 'online');
    await t.tap(find.byType(Switch));
    await settle(t);
    await _back(t);
    expect(find.text('ready: false'), findsOneWidget);
    await tapText(t, 'online');
    await tapText(t, 'Online qeyd qəbulu');
    await _back(t);
    expect(find.text('ready: true'), findsOneWidget);
    await drain(t);
  });

  testWidgets('switched off, the answer lost: Home knows too', (t) async {
    final s = _Server(services: [_manikur])..loseAnswer = true;
    await _pump(t, s);
    await tapText(t, 'online');
    await tapText(t, 'Online qeyd qəbulu');
    await _back(t);
    expect(find.text('ready: false'), findsOneWidget);
    await drain(t);
  });

  testWidgets('«Online qeyd» never opened: a saved service asks /v1/me once',
      (t) async {
    final s = _Server();
    await _pump(t, s);
    final before = s.fake.count('/v1/me');
    await tapText(t, 'services');
    await _addService(t);
    expect(s.fake.count('/v1/me'), before + 1);
    await drain(t);
  });
}
