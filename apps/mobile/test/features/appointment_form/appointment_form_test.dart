import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart' as models;
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';

import '../../core/api/fake_backend.dart';
import '../auth/auth_harness.dart';
import '../calendar/appointments_harness.dart' show appt;

/// 2026-12-02 10:00 Baku.
final now = DateTime.utc(2026, 12, 2, 6);

Map<String, Object> service(String id, String name, int min, String price) => {
      'id': id,
      'name': name,
      'durationMinutes': min,
      'priceAmount': price,
      'currency': 'AZN',
      'isActive': true,
      'createdAt': '2026-12-01T08:00:00Z',
      'updatedAt': '2026-12-01T08:00:00Z',
    };

final services = [
  service('s1', 'Manikür', 45, '30.00'),
  service('s2', 'Pedikür', 60, '45.00'),
];

const leyla = {'id': 'c1', 'name': 'Leyla Məmmədova', 'phoneNumber': '+994559876543'};

/// [overlapOnce] → the first save answers `409 APPOINTMENT_OVERLAP`.
FakeBackend api({bool overlapOnce = false}) {
  var overlap = overlapOnce;
  return FakeBackend((o) async {
    final path = o.uri.path;
    if (o.method == 'GET' && path == '/v1/services') return (200, {'items': services});
    if (o.method == 'GET' && path == '/v1/clients') return (200, {'items': [leyla]});
    if (o.method == 'GET' && path == '/v1/appointments/other') {
      return (
        200,
        appt(
            id: 'other',
            startsAt: '2026-12-02T06:00:00Z',
            endsAt: '2026-12-02T06:45:00Z',
            clientName: 'Səbinə Quliyeva')
      );
    }
    if (o.method == 'GET' && path == '/v1/appointments') return (200, {'items': <Object>[]});
    if (o.method == 'POST' || o.method == 'PATCH') {
      if (overlap) {
        overlap = false;
        return (
          409,
          {
            ...err('APPOINTMENT_OVERLAP'),
            'details': {
              'conflicts': [
                {'id': 'other', 'startsAt': '2026-12-02T06:00:00Z', 'endsAt': '2026-12-02T06:45:00Z'}
              ]
            },
          }
        );
      }
      return (o.method == 'POST' ? 201 : 200,
          appt(id: 'new', startsAt: '2026-12-02T06:00:00Z', endsAt: '2026-12-02T07:00:00Z'));
    }
    return (404, err('NOT_FOUND'));
  });
}

Future<ProviderContainer> pumpForm(WidgetTester tester, FakeBackend fake,
    {Appointment? appointment}) async {
  final c = await pumpAuth(
    tester,
    fake,
    size: const Size(390, 1200),
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () =>
                showAppointmentForm(context, appointment: appointment, now: now),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await settle(tester, 8);
  return c;
}

List<Map> sent(FakeBackend f, String method) => [
      for (final r in f.requests)
        if (r.method == method && r.path.startsWith('/v1/appointments')) r.data as Map
    ];

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await settle(tester, 6);
}

Future<void> pickLeyla(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField).first, 'Leyl');
  await settle(tester, 6); // debounce 300 ms + request
  await tap(tester, find.text('Leyla Məmmədova'));
}

void main() {
  setUpAll(initBakuTime);

  testWidgets('existing client + service → POST clientId, serviceId, no client; '
      '2026-12-02 10:00 → 2026-12-02T06:00:00Z', (tester) async {
    final fake = api();
    final c = await pumpForm(tester, fake);
    expect(find.text('Yeni qeyd'), findsOneWidget);
    expect(find.text('10:00'), findsOneWidget);

    await pickLeyla(tester);
    await tap(tester, find.text('Pedikür'));
    await tap(tester, find.text('Saxla'));

    final body = sent(fake, 'POST').single;
    expect(body['clientId'], 'c1');
    expect(body['serviceId'], 's2');
    expect(body.containsKey('client'), isFalse);
    expect(body['startsAt'], '2026-12-02T06:00:00Z');
    expect(body['durationMinutes'], 60);
    expect(body['priceAmount'], '45.00');
    expect(find.byType(AppointmentFormSheet), findsNothing);
    // Rule 5: the Calendar shows the saved day.
    expect(c.read(mainTabIndexProvider), 1);
    expect(c.read(calendarFocusDayProvider), DateTime(2026, 12, 2));
    await drain(tester);
  });

  testWidgets('new client without phone → client.phoneNumber absent', (tester) async {
    final fake = api();
    await pumpForm(tester, fake);
    await tester.enterText(find.byType(TextField).first, 'Aynur');
    await settle(tester, 6);
    await tap(tester, find.text('Yeni müştəri: «Aynur»'));
    await tap(tester, find.text('Manikür'));
    await tap(tester, find.text('Saxla'));

    final body = sent(fake, 'POST').single;
    expect(body['client'], {'name': 'Aynur'});
    expect(body.containsKey('clientId'), isFalse);
    expect(find.byType(AppointmentFormSheet), findsNothing);
    await drain(tester);
  });

  testWidgets('service prefills duration and price; both stay editable', (tester) async {
    final fake = api();
    await pumpForm(tester, fake);
    await pickLeyla(tester);
    await tap(tester, find.text('Pedikür'));
    expect(find.text('1 saat'), findsOneWidget);
    final price = find.descendant(
        of: find.byType(AppointmentFormSheet), matching: find.byType(TextField));
    final priceField = price.at(0); // client chosen: fields are price, notes
    expect(tester.widget<TextField>(priceField).controller!.text, '45');

    await tester.enterText(priceField, '40');
    await tap(tester, find.text('1 saat')); // open the duration wheel
    await tester.drag(find.byType(ListWheelScrollView).last, const Offset(0, -40));
    await settle(tester, 8);
    await tap(tester, find.text('Saxla'));

    final body = sent(fake, 'POST').single;
    expect(body['priceAmount'], '40.00');
    expect(body['durationMinutes'], 65);
    await drain(tester);
  });

  testWidgets('overlap → dialog with the other appointment; «Yenə də saxla» '
      'resends with allowOverlap', (tester) async {
    final fake = api(overlapOnce: true);
    await pumpForm(tester, fake);
    await pickLeyla(tester);
    await tap(tester, find.text('Manikür'));
    await tap(tester, find.text('Saxla'));

    expect(find.text('Bu vaxtda artıq qeyd var. Yenə də saxlansın?'), findsOneWidget);
    expect(find.textContaining('Səbinə Quliyeva'), findsOneWidget);
    await tap(tester, find.text('Yenə də saxla'));

    final posts = sent(fake, 'POST');
    expect(posts, hasLength(2));
    expect(posts.first.containsKey('allowOverlap'), isFalse);
    expect(posts.last['allowOverlap'], isTrue);
    expect(find.byType(AppointmentFormSheet), findsNothing);
    await drain(tester);
  });

  testWidgets('overlap → «Geri» keeps the form, nothing resent', (tester) async {
    final fake = api(overlapOnce: true);
    await pumpForm(tester, fake);
    await pickLeyla(tester);
    await tap(tester, find.text('Manikür'));
    await tap(tester, find.text('Saxla'));
    await tap(tester, find.text('Geri'));
    expect(sent(fake, 'POST'), hasLength(1));
    expect(find.byType(AppointmentFormSheet), findsOneWidget);
    await drain(tester);
  });

  testWidgets('validation: no client → err_appt_client, nothing sent', (tester) async {
    final fake = api();
    await pumpForm(tester, fake);
    await tap(tester, find.text('Manikür'));
    await tap(tester, find.text('Saxla'));
    expect(find.text('Müştəri seçin'), findsOneWidget);
    expect(sent(fake, 'POST'), isEmpty);
    await drain(tester);
  });

  testWidgets('custom service needs a name → err_appt_service', (tester) async {
    final fake = api();
    await pumpForm(tester, fake);
    await pickLeyla(tester);
    await tap(tester, find.text('+ Başqa xidmət'));
    await tap(tester, find.text('Saxla'));
    expect(find.text('Xidmət seçin və ya adını yazın'), findsOneWidget);
    expect(sent(fake, 'POST'), isEmpty);
    await drain(tester);
  });

  testWidgets('FB-05: custom service → POST body unchanged, services refetched after save',
      (tester) async {
    final fake = api();
    await pumpForm(tester, fake);
    await pickLeyla(tester);
    await tap(tester, find.text('+ Başqa xidmət'));
    await tester.enterText(find.widgetWithText(TextField, 'Məs.: Manikür'), 'Kaş laminasiya');
    await settle(tester, 2);
    final before = fake.count('/v1/services');
    await tap(tester, find.text('Saxla'));
    await drain(tester);

    final body = sent(fake, 'POST').single;
    expect(body['serviceName'], 'Kaş laminasiya');
    expect(body.containsKey('serviceId'), isFalse);
    expect(fake.count('/v1/services'), greaterThan(before));
  });

  testWidgets('FB-05: custom service save fails offline → no services refetch, form stays',
      (tester) async {
    final ok = api();
    final fake = FakeBackend((o) async {
      if (o.method == 'POST' && o.path == '/v1/appointments') {
        throw DioException.connectionError(requestOptions: o, reason: 'offline');
      }
      return ok.handler(o);
    });
    await pumpForm(tester, fake);
    await pickLeyla(tester);
    await tap(tester, find.text('+ Başqa xidmət'));
    await tester.enterText(find.widgetWithText(TextField, 'Məs.: Manikür'), 'Kaş laminasiya');
    await settle(tester, 2);
    final before = fake.count('/v1/services');
    await tap(tester, find.text('Saxla'));

    expect(find.byType(AppointmentFormSheet), findsOneWidget);
    expect(find.text('Kaş laminasiya'), findsOneWidget);
    expect(fake.count('/v1/services'), before);
    await drain(tester);
  });

  testWidgets('edit: prefilled; PATCH sends only the changed note', (tester) async {
    final fake = api();
    final a = Appointment.fromApi(models.Appointment.fromJson(appt(
        id: 'a1',
        startsAt: '2026-12-03T08:00:00Z',
        endsAt: '2026-12-03T08:45:00Z',
        clientName: 'Leyla Məmmədova')));
    await pumpForm(tester, fake, appointment: a);
    expect(find.text('Qeydi redaktə et'), findsOneWidget);
    expect(find.text('Leyla Məmmədova'), findsOneWidget);
    expect(find.text('12:00'), findsOneWidget);

    final fields = find.descendant(
        of: find.byType(AppointmentFormSheet), matching: find.byType(TextField));
    await tester.enterText(fields.last, 'Açıq rəng');
    await settle(tester, 2);
    await tap(tester, find.text('Saxla'));

    final patch = fake.requests.singleWhere((r) => r.method == 'PATCH');
    expect(patch.path, '/v1/appointments/a1');
    expect(patch.data, {'notes': 'Açıq rəng'});
    await drain(tester);
  });
}
