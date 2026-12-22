import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart' as models;
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/labeled_text_field.dart';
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
      'publicVisible': true,
      'createdAt': '2026-12-01T08:00:00Z',
      'updatedAt': '2026-12-01T08:00:00Z',
    };

final services = [
  service('s1', 'Manikür', 45, '30.00'),
  service('s2', 'Pedikür', 60, '45.00'),
];

const leyla = {'id': 'c1', 'name': 'Leyla Məmmədova', 'phoneNumber': '+994559876543'};

/// [overlapOnce] → the first save answers `409 APPOINTMENT_OVERLAP`.
/// Like the server (FB-05), a POST with `serviceName` adds that service to the list.
FakeBackend api({bool overlapOnce = false, List<Map<String, Object>> more = const []}) {
  var overlap = overlapOnce;
  final list = [...services, ...more];
  return FakeBackend((o) async {
    final path = o.uri.path;
    if (o.method == 'GET' && path == '/v1/services') return (200, {'items': list});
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
      final name = (o.data as Map)['serviceName'];
      if (o.method == 'POST' && name != null) list.add(service('s3', '$name', 60, '0.00'));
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

/// A service chip by its label, optionally by its selected state.
Finder chip(String label, {bool? selected}) => find.byWidgetPredicate((w) =>
    w is Semantics &&
    w.properties.label == label &&
    (selected == null || w.properties.selected == selected));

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

  testWidgets('new client with phone → client.phoneNumber in +994 format', (tester) async {
    final fake = api();
    await pumpForm(tester, fake);
    await tester.enterText(find.byType(TextField).first, 'Aynur');
    await settle(tester, 6);
    await tap(tester, find.text('Yeni müştəri: «Aynur»'));
    // New client card: name, phone, then price, notes.
    await tester.enterText(find.byType(TextField).at(1), '501234567');
    await settle(tester, 2);
    await tap(tester, find.text('Manikür'));
    await tap(tester, find.text('Saxla'));

    final body = sent(fake, 'POST').single;
    expect(body['client'], {'name': 'Aynur', 'phoneNumber': '+994501234567'});
    await drain(tester);
  });

  testWidgets('empty new form → «Saxla» disabled (D-94)', (tester) async {
    await pumpForm(tester, api());
    final save = find.widgetWithText(FilledButton, 'Saxla');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);

    await tap(tester, find.text('Manikür'));
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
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

  // FB-05 AC16: the server saves a custom service, so the services list is refetched.
  testWidgets('custom service saved → services list is requested again', (tester) async {
    final fake = api();
    await pumpForm(tester, fake);
    await pickLeyla(tester);
    await tap(tester, find.text('+ Başqa xidmət'));
    final name = find.descendant(
        of: find.byWidgetPredicate((w) => w is LabeledTextField && w.label == 'Xidmətin adı'),
        matching: find.byType(TextField));
    await tester.enterText(name, 'Saç boyama');
    await settle(tester, 2);
    final before = fake.count('/v1/services');
    await tap(tester, find.text('Saxla'));

    expect(sent(fake, 'POST').single['serviceName'], 'Saç boyama');
    expect(fake.count('/v1/services'), before + 1);

    // A new form shows the saved service as a chip.
    await tap(tester, find.text('open'));
    expect(chip('Saç boyama'), findsOneWidget);
    await drain(tester);
  });

  // FB-05 AC19: no network → err_network, the form stays, the services list is not refetched.
  testWidgets('custom service offline → err_network, nothing refetched', (tester) async {
    final online = api();
    final fake = FakeBackend((o) async {
      if (o.method == 'POST') throw DioException.connectionError(requestOptions: o, reason: 'offline');
      return online.handler(o);
    });
    await pumpForm(tester, fake);
    await pickLeyla(tester);
    await tap(tester, find.text('+ Başqa xidmət'));
    await tester.enterText(
        find.descendant(
            of: find.byWidgetPredicate((w) => w is LabeledTextField && w.label == 'Xidmətin adı'),
            matching: find.byType(TextField)),
        'Saç boyama');
    await settle(tester, 2);
    final before = fake.count('/v1/services');
    await tap(tester, find.text('Saxla'));

    expect(find.text('İnternet bağlantısı yoxdur'), findsOneWidget);
    expect(find.text('Yeni qeyd'), findsOneWidget);
    expect(fake.count('/v1/services'), before);
    await drain(tester);
  });

  // FB-05 AC17: a listed service creates nothing, so no extra request.
  testWidgets('listed service saved → services list is not requested again', (tester) async {
    final fake = api();
    await pumpForm(tester, fake);
    await pickLeyla(tester);
    await tap(tester, find.text('Pedikür'));
    final before = fake.count('/v1/services');
    await tap(tester, find.text('Saxla'));

    expect(sent(fake, 'POST'), hasLength(1));
    expect(fake.count('/v1/services'), before);
    await drain(tester);
  });

  // FB-05 AC18: the saved appointment now has serviceId → its chip is selected, no name field.
  testWidgets('edit: appointment with a saved custom service → chip selected', (tester) async {
    final fake = api(more: [service('s3', 'Saç boyama', 60, '0.00')]);
    final a = Appointment.fromApi(models.Appointment.fromJson({
      ...appt(
          id: 'a1',
          startsAt: '2026-12-03T08:00:00Z',
          endsAt: '2026-12-03T09:00:00Z',
          serviceName: 'Saç boyama',
          durationMinutes: 60,
          priceAmount: '0.00'),
      'serviceId': 's3',
    }));
    await pumpForm(tester, fake, appointment: a);

    expect(chip('Saç boyama', selected: true), findsOneWidget);
    expect(chip('+ Başqa xidmət', selected: false), findsOneWidget);
    expect(find.text('Xidmətin adı'), findsNothing);
    await drain(tester);
  });

  // FB-05 AC35: hidden from online booking ≠ inactive; the form filters only by isActive.
  testWidgets('hidden service (publicVisible=false) → chip shown and selectable', (tester) async {
    final fake = api(more: [
      {...service('s3', 'Saç boyama', 60, '0.00'), 'publicVisible': false},
      {...service('s4', 'Köhnə', 30, '10.00'), 'isActive': false},
    ]);
    await pumpForm(tester, fake);
    await pickLeyla(tester);

    expect(chip('Köhnə'), findsNothing);
    await tap(tester, find.text('Saç boyama'));
    expect(chip('Saç boyama', selected: true), findsOneWidget);
    await tap(tester, find.text('Saxla'));

    expect(sent(fake, 'POST').single['serviceId'], 's3');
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
