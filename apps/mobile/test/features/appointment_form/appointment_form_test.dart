import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_native_contact_picker/model/contact.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart' as models;
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/labeled_text_field.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/appointment_form/presentation/client_picker.dart';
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
/// [clients] → `GET /v1/clients` items; [clientsFail] / [saveFail] → no network.
FakeBackend api({
  bool overlapOnce = false,
  List<Map<String, Object>> more = const [],
  List<Object> clients = const [leyla],
  bool clientsFail = false,
  bool saveFail = false,
}) {
  var overlap = overlapOnce;
  final list = [...services, ...more];
  return FakeBackend((o) async {
    final path = o.uri.path;
    if (o.method == 'GET' && path == '/v1/services') return (200, {'items': list});
    if (o.method == 'GET' && path == '/v1/clients') {
      if (clientsFail) throw const SocketException('offline');
      return (200, {'items': clients});
    }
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
      if (saveFail) throw const SocketException('offline');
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
    {Appointment? appointment, List<Override> overrides = const []}) async {
  final c = await pumpAuth(
    tester,
    fake,
    overrides: overrides,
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

  group('FB-06 pick the client from phone contacts', () {
    const c1 = {'id': 'C1', 'name': 'Leyla M.', 'phoneNumber': '+994551112233'};
    const pickBtn = 'Kontaktlardan seç';

    /// Fake system picker; [calls] counts `selectPhoneNumber`.
    var calls = 0;
    Override picker(FutureOr<Contact?> Function() f) =>
        contactPickerProvider.overrideWithValue(() async {
          calls++;
          return f();
        });
    Contact contact(String? name, String? phone, [List<String>? all]) =>
        Contact(fullName: name, selectedPhoneNumber: phone, phoneNumbers: all);
    setUp(() => calls = 0);

    Iterable<RequestOptions> clientRequests(FakeBackend f) =>
        f.requests.where((r) => r.path == '/v1/clients');
    String nameField(WidgetTester t) =>
        t.widget<TextField>(find.byType(TextField).at(0)).controller!.text;
    String phoneField(WidgetTester t) =>
        t.widget<TextField>(find.byType(TextField).at(1)).controller!.text;

    testWidgets('AC-C1/C2/S3: existing client by phone → clientId; only the '
        'selected number is used', (tester) async {
      final fake = api(clients: [c1]);
      await pumpForm(tester, fake, overrides: [
        picker(() => contact('Leyla Məmmədova', '+994 55 111 22 33',
            ['+994 50 999 88 77', '+994 55 111 22 33', '+7 916 123 45 67'])),
      ]);
      expect(find.text(pickBtn), findsOneWidget);
      await tap(tester, find.text(pickBtn));

      expect(clientRequests(fake).single.queryParameters['query'], '551112233');
      expect(find.text('Leyla M.'), findsOneWidget);
      expect(find.text('Leyla Məmmədova'), findsNothing); // stored name wins
      expect(find.text(pickBtn), findsNothing);

      await tap(tester, find.text('Manikür'));
      await tap(tester, find.text('Saxla'));
      final body = sent(fake, 'POST').single;
      expect(body['clientId'], 'C1');
      expect(body.containsKey('client'), isFalse);
      // The contact's other numbers are not in any request.
      final all = fake.requests.map((r) => '${r.uri} ${r.data}').join();
      expect(all, isNot(contains('999')));
      expect(all, isNot(contains('916')));
      await drain(tester);
    });

    testWidgets('AC-C3/V4: no exact phone match → prefilled new client, '
        'name trimmed', (tester) async {
      final fake = api(clients: [
        {'id': 'C9', 'name': 'Other', 'phoneNumber': '+994551112230'}
      ]);
      await pumpForm(tester, fake,
          overrides: [picker(() => contact('  Leyla   Məmmədova ', '+994 55 111 22 33'))]);
      await tap(tester, find.text(pickBtn));
      expect(nameField(tester), 'Leyla Məmmədova');
      expect(phoneField(tester), '55 111-22-33');
      expect(find.text(pickBtn), findsNothing);

      await tap(tester, find.text('Manikür'));
      await tap(tester, find.text('Saxla'));
      final body = sent(fake, 'POST').single;
      expect(body['client'], {'name': 'Leyla Məmmədova', 'phoneNumber': '+994551112233'});
      expect(body.containsKey('clientId'), isFalse);
      await drain(tester);
    });

    testWidgets('AC-C4/E2: lookup offline → prefilled silently; save offline '
        'keeps the form', (tester) async {
      final fake = api(clientsFail: true, saveFail: true);
      await pumpForm(tester, fake,
          overrides: [picker(() => contact('Leyla Məmmədova', '0551112233'))]);
      await tap(tester, find.text(pickBtn));
      expect(nameField(tester), 'Leyla Məmmədova');
      expect(phoneField(tester), '55 111-22-33');
      expect(find.byType(SnackBar), findsNothing);

      await tap(tester, find.text('Manikür'));
      await tap(tester, find.text('Saxla'));
      expect(find.byType(AppointmentFormSheet), findsOneWidget);
      expect(nameField(tester), 'Leyla Məmmədova');
      expect(phoneField(tester), '55 111-22-33');
      await drain(tester);
    });

    testWidgets('AC-V4: 75-character name → first 60', (tester) async {
      final fake = api();
      await pumpForm(tester, fake, overrides: [picker(() => contact('a' * 75, '551112233'))]);
      await tap(tester, find.text(pickBtn));
      expect(nameField(tester), 'a' * 60);
      await drain(tester);
    });

    testWidgets('AC-V4: no name → empty name, save asks for the client', (tester) async {
      final fake = api();
      await pumpForm(tester, fake, overrides: [picker(() => contact(null, '551112233'))]);
      await tap(tester, find.text(pickBtn));
      expect(nameField(tester), '');
      await tap(tester, find.text('Manikür'));
      await tap(tester, find.text('Saxla'));
      expect(find.text('Müştəri seçin'), findsOneWidget);
      expect(sent(fake, 'POST'), isEmpty);
      await drain(tester);
    });

    testWidgets('AC-C6: foreign number → name only + hint, no lookup; '
        'editing the phone hides the hint', (tester) async {
      final fake = api();
      await pumpForm(tester, fake,
          overrides: [picker(() => contact('Ivan Petrov', '+7 916 123 45 67'))]);
      await tap(tester, find.text(pickBtn));
      expect(nameField(tester), 'Ivan Petrov');
      expect(phoneField(tester), '');
      expect(find.text('Nömrə +994 formatında deyil — əl ilə yazın'), findsOneWidget);
      expect(clientRequests(fake), isEmpty);

      await tester.enterText(find.byType(TextField).at(1), '50');
      await settle(tester, 2);
      expect(find.text('Nömrə +994 formatında deyil — əl ilə yazın'), findsNothing);
      await drain(tester);
    });

    testWidgets('AC-C7: cancel → form unchanged, no request', (tester) async {
      final fake = api();
      await pumpForm(tester, fake, overrides: [picker(() => null)]);
      await tap(tester, find.text(pickBtn));
      expect(find.text(pickBtn), findsOneWidget);
      expect(clientRequests(fake), isEmpty);
      expect(find.byType(SnackBar), findsNothing);
      await drain(tester);
    });

    testWidgets('AC-C8: ✕ on a picked client → search with the button again',
        (tester) async {
      final fake = api(clients: [c1]);
      await pumpForm(tester, fake,
          overrides: [picker(() => contact('Leyla', '551112233'))]);
      await tap(tester, find.text(pickBtn));
      expect(find.text('Leyla M.'), findsOneWidget);
      await tap(tester,
          find.descendant(of: find.byType(ClientPicker), matching: find.byType(IconButton)));
      expect(find.text('Leyla M.'), findsNothing);
      expect(find.text(pickBtn), findsOneWidget);
      await drain(tester);
    });

    testWidgets('AC-C9: edit → clear client, pick C2 → PATCH clientId C2', (tester) async {
      final fake = api(clients: [
        {'id': 'C2', 'name': 'Aynur', 'phoneNumber': '+994501234567'}
      ]);
      final a = Appointment.fromApi(models.Appointment.fromJson(appt(
          id: 'a1',
          startsAt: '2026-12-03T08:00:00Z',
          endsAt: '2026-12-03T08:45:00Z',
          clientName: 'Leyla Məmmədova')));
      await pumpForm(tester, fake,
          appointment: a, overrides: [picker(() => contact('Aynur Q.', '+994 50 123 45 67'))]);
      expect(find.text(pickBtn), findsNothing);
      await tap(tester,
          find.descendant(of: find.byType(ClientPicker), matching: find.byType(IconButton)));
      await tap(tester, find.text(pickBtn));
      expect(find.text('Aynur'), findsOneWidget);
      await tap(tester, find.text('Saxla'));

      final patch = fake.requests.singleWhere((r) => r.method == 'PATCH');
      expect(patch.path, '/v1/appointments/a1');
      expect((patch.data as Map)['clientId'], 'C2');
      expect((patch.data as Map).containsKey('client'), isFalse);
      await drain(tester);
    });

    testWidgets('AC-C10: second tap while the picker is open does nothing',
        (tester) async {
      final fake = api();
      final open = Completer<Contact?>();
      await pumpForm(tester, fake, overrides: [picker(() => open.future)]);
      await tester.tap(find.text(pickBtn));
      await tester.pump();
      await tester.tap(find.text(pickBtn));
      await tester.pump();
      expect(calls, 1);
      open.complete(null);
      await settle(tester, 2);
      await drain(tester);
    });

    testWidgets('AC-E1: picker failure → snackbar, form unchanged', (tester) async {
      final fake = api();
      await pumpForm(tester, fake,
          overrides: [picker(() => throw PlatformException(code: 'intent_error'))]);
      await tap(tester, find.text(pickBtn));
      expect(find.text('Kontaktları açmaq olmadı'), findsOneWidget);
      expect(find.text(pickBtn), findsOneWidget);
      expect(clientRequests(fake), isEmpty);
      await drain(tester);
    });
  });
}
