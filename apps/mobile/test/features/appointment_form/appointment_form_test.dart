import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_native_contact_picker/model/contact.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart' as models;
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/labeled_text_field.dart';
import 'package:sheasy/core/widgets/time_wheel.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/appointment_form/presentation/client_picker.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/api/fake_backend.dart';
import '../../core/widgets/unsaved_close.dart';
import '../../core/widgets/visual_check.dart';
import '../auth/auth_harness.dart';
import '../calendar/appointments_harness.dart' show appt;
import '../schedule/schedule_harness.dart' show NoCache;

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

/// `GET /v1/clients` answer: [clients] need only id, name and phoneNumber.
Map<String, Object> clientPage(List<Object> clients) => {
      'items': [
        for (final c in clients)
          {
            'phoneNumber': null,
            'notes': null,
            'visitsCount': 0,
            'lastVisitAt': null,
            'nextAppointmentAt': null,
            'totalSpentAmount': '0.00',
            'currency': 'AZN',
            'createdAt': '2026-12-01T08:00:00Z',
            'updatedAt': '2026-12-01T08:00:00Z',
            ...c as Map<String, Object?>,
          }
      ],
      'page': 0,
      'size': 20,
      'totalItems': clients.length,
    };

/// [overlapOnce] → the first save answers `409 APPOINTMENT_OVERLAP`.
/// Like the server (FB-05), a POST with `serviceName` adds that service to the list.
/// [clients] → `GET /v1/clients` items; [clientsFail] → no network there.
/// [saveReply] answers every save; [offline] → saves get no response.
FakeBackend api({
  bool overlapOnce = false,
  List<Map<String, Object>> more = const [],
  List<Object> clients = const [leyla],
  bool clientsFail = false,
  (int, Object)? saveReply,
  bool offline = false,
  String? otherClient = 'Səbinə Quliyeva',
}) {
  var overlap = overlapOnce;
  final list = [...services, ...more];
  return FakeBackend((o) async {
    if (o.method == 'POST' || o.method == 'PATCH') {
      if (offline) throw DioException.connectionError(requestOptions: o, reason: 'offline');
      if (saveReply != null) return saveReply;
    }
    final path = o.uri.path;
    if (o.method == 'GET' && path == '/v1/services') return (200, {'items': list});
    if (o.method == 'GET' && path == '/v1/clients') {
      if (clientsFail) throw const SocketException('offline');
      return (200, clientPage(clients));
    }
    if (o.method == 'GET' && path == '/v1/appointments/other') {
      return (
        200,
        appt(
            id: 'other',
            startsAt: '2026-12-02T06:00:00Z',
            endsAt: '2026-12-02T06:45:00Z',
            clientName: otherClient)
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
    {Appointment? appointment,
    List<Override> overrides = const [],
    bool dark = true,
    Locale locale = const Locale('az'),
    DateTime? day,
    Size size = const Size(390, 1200)}) async {
  final c = await pumpAuth(
    tester,
    fake,
    overrides: overrides,
    dark: dark,
    locale: locale,
    size: size,
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () => showAppointmentForm(context,
                appointment: appointment, now: now, day: day),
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

/// A scheduled appointment of Aysel (client `c-a1`), 2026-12-03 12:00 Baku.
Appointment editable() => Appointment.fromApi(models.Appointment.fromJson(appt(
    id: 'a1',
    startsAt: '2026-12-03T08:00:00Z',
    endsAt: '2026-12-03T08:45:00Z',
    clientName: 'Aysel')));

Future<void> removeClient(WidgetTester tester) => tap(tester,
    find.descendant(of: find.byType(ClientPicker), matching: find.byType(IconButton)));

/// The edit form of [editable] with its client removed.
Future<ProviderContainer> pumpEdit(WidgetTester tester, FakeBackend fake,
    {List<Override> overrides = const []}) async {
  final c = await pumpForm(tester, fake, appointment: editable(), overrides: overrides);
  await removeClient(tester);
  return c;
}

/// «Yeni müştəri» from the search, then the phone.
Future<void> newClient(WidgetTester tester, String name, {String phone = ''}) async {
  await tester.enterText(find.byType(TextField).first, name);
  await settle(tester, 6);
  await tap(tester, find.text('Yeni müştəri: «$name»'));
  if (phone.isNotEmpty) {
    await tester.enterText(find.byType(TextField).at(1), phone);
    await settle(tester, 2);
  }
}

List<Map> sent(FakeBackend f, String method) => [
      for (final r in f.requests)
        if (r.method == method && r.path.startsWith('/v1/appointments')) r.data as Map
    ];

Future<void> enterPrice(WidgetTester tester, String price) async {
  final field = find.descendant(
      of: find.byWidgetPredicate((w) => w is LabeledTextField && w.label == 'Qiymət'),
      matching: find.byType(TextField));
  await tester.ensureVisible(field);
  await tester.enterText(field, price);
  await settle(tester, 2);
}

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

(int, Object) invalid(String field, String code) => (
      400,
      {
        ...err('VALIDATION_ERROR'),
        'details': {
          'fields': [
            {'field': field, 'code': code}
          ]
        }
      }
    );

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
    expectConfirmDialog(tester, destructive: false);
    await tap(tester, find.text('Geri'));
    expect(sent(fake, 'POST'), hasLength(1));
    expect(find.byType(AppointmentFormSheet), findsOneWidget);
    await drain(tester);
  });

  testWidgets('overlap with a malformed conflicts → the dialog still asks '
      '(Nigar, PR #202)', (tester) async {
    final fake = api(saveReply: (
      409,
      {...err('APPOINTMENT_OVERLAP'), 'details': {'conflicts': 'other'}}
    ));
    await pumpForm(tester, fake);
    await pickLeyla(tester);
    await tap(tester, find.text('Manikür'));
    await tap(tester, find.text('Saxla'));
    expect(find.text('Bu vaxtda artıq qeyd var. Yenə də saxlansın?'), findsOneWidget);
    await tap(tester, find.text('Geri'));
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
    await tap(tester, find.text('Başqa xidmət'));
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
    await tap(tester, find.text('Başqa xidmət'));
    final name = find.descendant(
        of: find.byWidgetPredicate((w) => w is LabeledTextField && w.label == 'Xidmətin adı'),
        matching: find.byType(TextField));
    await tester.enterText(name, 'Saç boyama');
    await settle(tester, 2);
    await enterPrice(tester, '20');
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
    await tap(tester, find.text('Başqa xidmət'));
    await tester.enterText(
        find.descendant(
            of: find.byWidgetPredicate((w) => w is LabeledTextField && w.label == 'Xidmətin adı'),
            matching: find.byType(TextField)),
        'Saç boyama');
    await settle(tester, 2);
    await enterPrice(tester, '20');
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
    expect(chip('Başqa xidmət', selected: false), findsOneWidget);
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

    testWidgets('TECH-161: a contact number with dashes finds the client',
        (tester) async {
      final fake = api(clients: [c1]);
      await pumpForm(tester, fake, overrides: [
        picker(() => contact('Leyla', '+994 55 111\u201322\u201333')),
      ]);
      await tap(tester, find.text(pickBtn));
      expect(clientRequests(fake).single.queryParameters['query'], '551112233');
      expect(find.text('Leyla M.'), findsOneWidget);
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
      final fake = api(clientsFail: true, offline: true);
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

    testWidgets('AC-V4: no name → empty name, save asks for the name', (tester) async {
      final fake = api();
      await pumpForm(tester, fake, overrides: [picker(() => contact(null, '551112233'))]);
      await tap(tester, find.text(pickBtn));
      expect(nameField(tester), '');
      await tap(tester, find.text('Manikür'));
      await tap(tester, find.text('Saxla'));
      expect(find.text('Ad 2–60 simvoldan ibarət olmalıdır'), findsOneWidget);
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
      expect(find.text('Azərbaycan nömrəsi lazımdır: +994 və 9 rəqəm'), findsOneWidget);
      expect(clientRequests(fake), isEmpty);

      await tester.enterText(find.byType(TextField).at(1), '50');
      await settle(tester, 2);
      expect(find.text('Azərbaycan nömrəsi lazımdır: +994 və 9 rəqəm'), findsNothing);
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

    testWidgets('AC-E1: picker failure → error visible in the form, form unchanged', (tester) async {
      final fake = api();
      await pumpForm(tester, fake,
          overrides: [picker(() => throw PlatformException(code: 'intent_error'))]);
      await tap(tester, find.text(pickBtn));
      // Not a SnackBar: it would be drawn under the sheet (ACC-D1).
      expect(find.text('Kontaktları açmaq olmadı').hitTestable(), findsOneWidget);
      expect(find.text(pickBtn), findsOneWidget);
      expect(clientRequests(fake), isEmpty);
      await drain(tester);
    });

    testWidgets('edit: a contact that is no client yet → prefilled new client, '
        'PATCH client', (tester) async {
      final fake = api(clients: const []);
      await pumpEdit(tester, fake,
          overrides: [picker(() => contact('Kamran', '+994 50 123 45 67'))]);
      await tap(tester, find.text(pickBtn));
      expect(nameField(tester), 'Kamran');
      expect(phoneField(tester), '50 123-45-67');
      await tap(tester, find.text('Saxla'));
      expect(sent(fake, 'PATCH').single, {
        'client': {'name': 'Kamran', 'phoneNumber': '+994501234567'}
      });
      await drain(tester);
    });

    testWidgets('edit: a contact with a foreign number → name + hint, PATCH '
        'client without phoneNumber', (tester) async {
      final fake = api();
      await pumpEdit(tester, fake,
          overrides: [picker(() => contact('Ivan Petrov', '+7 916 123 45 67'))]);
      await tap(tester, find.text(pickBtn));
      expect(nameField(tester), 'Ivan Petrov');
      expect(phoneField(tester), '');
      expect(find.text('Azərbaycan nömrəsi lazımdır: +994 və 9 rəqəm'), findsOneWidget);
      await tap(tester, find.text('Saxla'));
      expect(sent(fake, 'PATCH').single, {
        'client': {'name': 'Ivan Petrov'}
      });
      await drain(tester);
    });
  });

  testWidgets('audit №6: any visible characters in a new client name are sent '
      '(Tural, 22.12)', (tester) async {
    final fake = api();
    await pumpForm(tester, fake);
    await newClient(tester, 'Nərmin (salon) 2 🌸');
    await tap(tester, find.text('Manikür'));
    await tap(tester, find.text('Saxla'));
    expect(sent(fake, 'POST').single['client'], {'name': 'Nərmin (salon) 2 🌸'});
    await drain(tester);
  });

  test('client name: 2–60 code points after trim; an emoji counts as one', () {
    expect(const NewClient('🌸🌸', '').nameOk, isTrue); // 4 UTF-16 units
    expect(const NewClient(' A ', '').nameOk, isFalse);
    expect(NewClient('🌸' * 60, '').nameOk, isTrue); // 120 UTF-16 units
    expect(NewClient('a' * 61, '').nameOk, isFalse);
    expect(const NewClient('Aysel 2', '').nameOk, isTrue);
  });

  testWidgets('audit №12: incomplete phone → «Nömrə…» under the phone, not '
      '«Müştəri seçin»', (tester) async {
    final fake = api();
    await pumpForm(tester, fake);
    await newClient(tester, 'Aynur', phone: '50123');
    await tap(tester, find.text('Manikür'));
    await tap(tester, find.text('Saxla'));
    expect(find.text('Nömrə tam deyil. Nümunə: 50\u00a0123-45-67'), findsOneWidget);
    expect(find.text('Müştəri seçin'), findsNothing);
    expect(sent(fake, 'POST'), isEmpty);
    await drain(tester);
  });

  testWidgets('audit №7: VALIDATION_ERROR client.name → the text under the name, '
      'no «Xəta baş verdi»', (tester) async {
    final fake = api(saveReply: invalid('client.name', 'pattern'));
    await pumpForm(tester, fake);
    await newClient(tester, 'Aysel 2');
    await tap(tester, find.text('Manikür'));
    await tap(tester, find.text('Saxla'));
    expect(find.text('Ad 2–60 hərfdən ibarət olmalıdır'), findsOneWidget);
    expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsNothing);
    expect(find.byType(AppointmentFormSheet), findsOneWidget);
    // Editing the client clears the server error.
    await tester.enterText(find.byType(TextField).first, 'Aysel');
    await settle(tester, 2);
    expect(find.text('Ad 2–60 hərfdən ibarət olmalıdır'), findsNothing);
    await drain(tester);
  });

  testWidgets('VALIDATION_ERROR client.name format (invisible characters) → '
      'the text under the name', (tester) async {
    await pumpForm(tester, api(saveReply: invalid('client.name', 'format')));
    await newClient(tester, 'Aysel\u200d\u200d');
    await tap(tester, find.text('Manikür'));
    await tap(tester, find.text('Saxla'));
    expect(find.text('Adda görünməyən simvol var. Silib yenidən yazın'), findsOneWidget);
    expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsNothing);
    await drain(tester);
  });

  testWidgets('a 61-unit search is cut to ≤ 60 UTF-16 units without splitting '
      'an emoji', (tester) async {
    final fake = api();
    await pumpForm(tester, fake);
    await tester.enterText(find.byType(TextField).first, '${'a' * 59}🌸');
    await settle(tester, 6);
    final query = fake.requests
        .lastWhere((r) => r.path == '/v1/clients')
        .uri
        .queryParameters['query'];
    expect(query, 'a' * 59);
    await drain(tester);
  });

  testWidgets('VALIDATION_ERROR on a field the form does not show → the line '
      'above «Saxla»', (tester) async {
    await pumpForm(tester, api(saveReply: invalid('notes', 'too_long')));
    await pickLeyla(tester);
    await tap(tester, find.text('Manikür'));
    await tap(tester, find.text('Saxla'));
    expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsOneWidget);
    await drain(tester);
  });

  testWidgets('offline save → «İnternet bağlantısı yoxdur»', (tester) async {
    await pumpForm(tester, api(offline: true));
    await pickLeyla(tester);
    await tap(tester, find.text('Manikür'));
    await tap(tester, find.text('Saxla'));
    expect(find.text('İnternet bağlantısı yoxdur'), findsOneWidget);
    expect(find.byType(AppointmentFormSheet), findsOneWidget);
    await drain(tester);
  });

  testWidgets('audit №13: ✕ with changes asks «Dəyişikliklər saxlanılmasın?»; '
      '«Geri» keeps, «Saxlama» closes', (tester) async {
    final fake = api();
    await pumpForm(tester, fake);
    await tap(tester, find.text('Manikür'));
    await tap(tester, find.byTooltip('Bağla'));
    expect(find.text('Dəyişikliklər saxlanılmasın?'), findsOneWidget);
    expectConfirmDialog(tester);
    await tap(tester, find.text('Geri'));
    expect(find.byType(AppointmentFormSheet), findsOneWidget);
    expect(find.text('Manikür'), findsOneWidget);

    await tap(tester, find.byTooltip('Bağla'));
    await tap(tester, find.text('Saxlama'));
    expect(find.byType(AppointmentFormSheet), findsNothing);
    expect(sent(fake, 'POST'), isEmpty);
    await drain(tester);
  });

  testWidgets('✕ on an untouched form closes at once; the sheet has no drag '
      'dismiss', (tester) async {
    await pumpForm(tester, api());
    final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
    expect(sheet.enableDrag, isFalse);
    await tap(tester, find.byTooltip('Bağla'));
    expect(find.text('Dəyişikliklər saxlanılmasın?'), findsNothing);
    expect(find.byType(AppointmentFormSheet), findsNothing);
    await drain(tester);
  });

  group('TECH-56: edit replaces the client with a new one', () {
    const question = 'Dəyişikliklər saxlanılmasın?';
    String field(WidgetTester t, int i) =>
        t.widget<TextField>(find.byType(TextField).at(i)).controller!.text;

    testWidgets('«Yeni müştəri: «Kamran»» is the first row → PATCH only '
        '{client: {name}}', (tester) async {
      final fake = api();
      await pumpEdit(tester, fake);
      await tester.enterText(find.byType(TextField).first, 'Kamran');
      await settle(tester, 6);
      final row = find.text('Yeni müştəri: «Kamran»');
      expect(tester.getTopLeft(row).dy,
          lessThan(tester.getTopLeft(find.text('Leyla Məmmədova')).dy));
      expect(find.text('Redaktədə yalnız mövcud müştərini seçmək olar'), findsNothing);
      await tap(tester, row);
      await tap(tester, find.text('Saxla'));
      expect(sent(fake, 'PATCH').single, {
        'client': {'name': 'Kamran'}
      });
      expect(find.byType(AppointmentFormSheet), findsNothing);
      await drain(tester);
    });

    testWidgets('with a phone → phoneNumber in +994 format', (tester) async {
      final fake = api();
      await pumpEdit(tester, fake);
      await newClient(tester, 'Kamran', phone: '501234567');
      await tap(tester, find.text('Saxla'));
      expect(sent(fake, 'PATCH').single, {
        'client': {'name': 'Kamran', 'phoneNumber': '+994501234567'}
      });
      await drain(tester);
    });

    testWidgets('a number typed in the search goes to the phone field', (tester) async {
      await pumpEdit(tester, api());
      await newClient(tester, '501234567');
      expect(field(tester, 0), '');
      expect(field(tester, 1), '50 123-45-67');
      await drain(tester);
    });

    testWidgets('client and time changed → one PATCH with client and startsAt',
        (tester) async {
      final fake = api();
      await pumpEdit(tester, fake);
      await newClient(tester, 'Kamran');
      await tap(tester, find.text('Vaxt'));
      await tester.drag(
          find.descendant(
              of: find.byType(TimeWheel), matching: find.byType(ListWheelScrollView)).first,
          const Offset(0, -60));
      await settle(tester);
      await tap(tester, find.text('Saxla'));
      final body = sent(fake, 'PATCH').single;
      expect(body.keys, unorderedEquals(['client', 'startsAt']));
      expect(body['client'], {'name': 'Kamran'});
      expect(body['startsAt'], isNot('2026-12-03T08:00:00Z'));
      await drain(tester);
    });

    testWidgets('an existing client → PATCH only clientId (audit №4)', (tester) async {
      final fake = api();
      await pumpEdit(tester, fake);
      await pickLeyla(tester);
      await tap(tester, find.text('Saxla'));
      expect(sent(fake, 'PATCH').single, {'clientId': 'c1'});
      await drain(tester);
    });

    testWidgets('new client started, then the first one picked again → closes '
        'with no request', (tester) async {
      final fake = api(clients: [
        {'id': 'c-a1', 'name': 'Aysel', 'phoneNumber': '+994502221409'}
      ]);
      await pumpEdit(tester, fake);
      await newClient(tester, 'Kamran');
      await tap(tester, find.text('Mövcuddan seç'));
      await tester.enterText(find.byType(TextField).first, 'Ays');
      await settle(tester, 6);
      await tap(tester, find.text('Aysel'));
      await tap(tester, find.text('Saxla'));
      expect(sent(fake, 'PATCH'), isEmpty);
      expect(find.byType(AppointmentFormSheet), findsNothing);
      await drain(tester);
    });

    testWidgets('one letter or a short phone → error at the field, no request',
        (tester) async {
      final fake = api();
      await pumpEdit(tester, fake);
      await newClient(tester, 'K', phone: '50123');
      await tap(tester, find.text('Saxla'));
      expect(find.text('Ad 2–60 simvoldan ibarət olmalıdır'), findsOneWidget);
      expect(find.text('Nömrə tam deyil. Nümunə: 50\u00a0123-45-67'), findsOneWidget);
      expect(sent(fake, 'PATCH'), isEmpty);
      await drain(tester);
    });

    testWidgets('400 client.name format → error under the name, form unlocked',
        (tester) async {
      final fake = api(saveReply: invalid('client.name', 'format'));
      await pumpEdit(tester, fake);
      await newClient(tester, 'Kamran');
      await tap(tester, find.text('Saxla'));
      expect(find.text('Adda görünməyən simvol var. Silib yenidən yazın'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tap(tester, find.text('Saxla'));
      expect(sent(fake, 'PATCH'), hasLength(2));
      await drain(tester);
    });

    testWidgets('no answer → error, input kept; «Saxla» again sends the same body',
        (tester) async {
      final fake = api(offline: true);
      await pumpEdit(tester, fake);
      await newClient(tester, 'Kamran', phone: '501234567');
      await tap(tester, find.text('Saxla'));
      expect(find.text('İnternet bağlantısı yoxdur'), findsOneWidget);
      expect(field(tester, 0), 'Kamran');
      expect(field(tester, 1), '50 123-45-67');
      await tap(tester, find.text('Saxla'));
      final bodies = sent(fake, 'PATCH');
      expect(bodies, hasLength(2));
      expect(bodies.last, bodies.first);
      expect(bodies.last, {
        'client': {'name': 'Kamran', 'phoneNumber': '+994501234567'}
      });
      await drain(tester);
    });

    for (final (way, close) in sheetCloseWays) {
      testWidgets('a started new client: $way asks', (tester) async {
        await pumpEdit(tester, api());
        await newClient(tester, 'Kamran');
        await close(tester);
        await settle(tester, 6);
        expect(find.text(question), findsOneWidget);
        await tap(tester, find.text('Geri'));
        expect(field(tester, 0), 'Kamran');
        await drain(tester);
      });
    }

    testWidgets('saved → the Calendar on the day with the name from the answer, '
        'the clients list reloaded', (tester) async {
      var saved = false;
      Map<String, Object?> answer() => appt(
          id: 'a1',
          startsAt: '2026-12-03T08:00:00Z',
          endsAt: '2026-12-03T08:45:00Z',
          clientName: saved ? 'Leyla' : 'Aysel');
      final inner = api();
      final fake = FakeBackend((o) async {
        if (o.method == 'PATCH') {
          saved = true;
          return (200, answer());
        }
        if (o.uri.path == '/v1/appointments') return (200, {'items': [answer()]});
        if (o.uri.path == '/v1/clients' && o.uri.queryParameters['query'] == null) {
          final json = {
            'id': 'c9',
            'name': 'Leyla',
            'phoneNumber': '+994501234567',
            'notes': null,
            'visitsCount': 0,
            'lastVisitAt': null,
            'nextAppointmentAt': null,
            'totalSpentAmount': '0.00',
            'currency': 'AZN',
            'createdAt': '2026-12-01T08:00:00Z',
            'updatedAt': '2026-12-01T08:00:00Z',
          };
          final items = [if (saved) json];
          return (200, {'items': items, 'page': 0, 'size': 20, 'totalItems': items.length});
        }
        return inner.handler(o);
      });
      final c = await pumpEdit(tester, fake,
          overrides: [secureCacheProvider.overrideWithValue(NoCache())]);
      final day = DateTime(2026, 12, 3);
      final range = appointmentsProvider(DateRange(day, day));
      c.listen(range, (_, __) {});
      c.listen(clientsListProvider, (_, __) {});
      await settle(tester);
      expect(c.read(range).value!.single.clientName, 'Aysel');
      expect(c.read(clientsListProvider).value!.items, isEmpty);

      // The number is Leyla's: her stored name comes back (rule 18).
      await newClient(tester, 'Kamran', phone: '501234567');
      await tap(tester, find.text('Saxla'));
      await settle(tester);
      expect(c.read(mainTabIndexProvider), 1);
      expect(c.read(calendarFocusDayProvider), day);
      expect(c.read(range).value!.single.clientName, 'Leyla');
      expect(c.read(clientsListProvider).value!.items.single.name, 'Leyla');
      await drain(tester);
    });

    for (final locale in ['az', 'ru', 'en']) {
      for (final dark in [false, true]) {
        testWidgets('the new client card is the same as in create · $locale · '
            'dark: $dark', (tester) async {
          /// Every text of the card with its style.
          Future<List<(String, TextStyle?)>> card({required bool edit}) async {
            await pumpForm(tester, api(),
                appointment: edit ? editable() : null, dark: dark, locale: Locale(locale));
            if (edit) await removeClient(tester);
            await tester.enterText(find.byType(TextField).first, 'Kamran');
            await settle(tester, 6);
            await tap(tester, find.textContaining('«Kamran»').evaluate().isEmpty
                ? find.textContaining('“Kamran”')
                : find.textContaining('«Kamran»'));
            final texts = [
              for (final r in tester.renderObjectList<RenderParagraph>(find.descendant(
                  of: find.byType(ClientPicker), matching: find.byType(RichText))))
                (r.text.toPlainText(), r.text.style)
            ];
            expect(field(tester, 0), 'Kamran');
            await drain(tester);
            return texts;
          }

          final create = await card(edit: false);
          expect(create, isNotEmpty);
          expect(await card(edit: true), create);
        });
      }
    }
  });

  testWidgets('audit №9: AZ labels upper-case «i» as «İ»', (tester) async {
    await pumpForm(tester, api());
    expect(find.text('MÜŞTƏRİ'), findsOneWidget);
    expect(find.text('XİDMƏT'), findsOneWidget);
    await drain(tester);
  });

  group('M-4: an empty price is an error', () {
    const required_ = 'Qiymət daxil edin';
    Finder price() => find.byWidgetPredicate(
        (w) => w is LabeledTextField && w.label == 'Qiymət');
    Finder priceInput() =>
        find.descendant(of: price(), matching: find.byType(TextField));
    bool saveOn(WidgetTester t) =>
        t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Saxla')).onPressed !=
        null;
    Appointment edited() => Appointment.fromApi(models.Appointment.fromJson(appt(
        id: 'a1',
        startsAt: '2026-12-03T08:00:00Z',
        endsAt: '2026-12-03T08:45:00Z',
        priceAmount: '30.00')));
    Future<void> type(WidgetTester t, String v) async {
      await t.ensureVisible(priceInput());
      await t.enterText(priceInput(), v);
      await settle(t, 2);
    }

    Future<void> leave(WidgetTester t) async {
      FocusManager.instance.primaryFocus?.unfocus();
      await settle(t, 2);
    }

    testWidgets('create: erased → nothing while typing; after leaving, error and no save',
        (tester) async {
      await pumpForm(tester, api());
      expect(
          find.byWidgetPredicate(
              (w) => w is LabeledTextField && w.label == 'Şərh'),
          findsOneWidget); // M-1
      await pickLeyla(tester);
      await tap(tester, find.text('Manikür'));
      await type(tester, '');
      expect(find.text(required_), findsNothing);
      await leave(tester);
      expect(find.text(required_), findsOneWidget);
      expect(saveOn(tester), isFalse);
      await drain(tester);
    });

    testWidgets('edit: erased → «Saxla» → no request, error under the field',
        (tester) async {
      final fake = api();
      await pumpForm(tester, fake, appointment: edited());
      await type(tester, '');
      await tap(tester, find.text('Saxla'));
      expect(find.text(required_), findsOneWidget);
      expect(sent(fake, 'PATCH'), isEmpty);
      expect(find.byType(AppointmentFormSheet), findsOneWidget);
      await drain(tester);
    });

    for (final (name, close) in sheetCloseWays) {
      testWidgets('edit: erased price is a change → $name asks', (tester) async {
        await pumpForm(tester, api(), appointment: edited());
        await type(tester, '');
        // The client card has a «Bağla» of its own: take the header's ✕.
        name == '✕' ? await tester.tap(find.byTooltip('Bağla').first) : await close(tester);
        await settle(tester, 6);
        expect(find.text('Dəyişikliklər saxlanılmasın?'), findsOneWidget);
        await drain(tester);
      });
    }

    testWidgets('edit: «0» → priceAmount 0.00', (tester) async {
      final fake = api();
      await pumpForm(tester, fake, appointment: edited());
      await type(tester, '0');
      await tap(tester, find.text('Saxla'));
      expect(sent(fake, 'PATCH').single['priceAmount'], '0.00');
      await drain(tester);
    });

    testWidgets('create with «Başqa xidmət»: price required, 0 allowed', (tester) async {
      final fake = api();
      await pumpForm(tester, fake);
      await pickLeyla(tester);
      await tap(tester, find.text('Başqa xidmət'));
      await tester.enterText(
          find.descendant(
              of: find.byWidgetPredicate(
        (w) => w is LabeledTextField && w.label == 'Xidmətin adı'),
              matching: find.byType(TextField)),
          'Saç boyama');
      await settle(tester, 2);
      await tap(tester, find.text('Saxla'));
      expect(find.text(required_), findsOneWidget);
      expect(sent(fake, 'POST'), isEmpty);
      await type(tester, '0');
      await tap(tester, find.text('Saxla'));
      expect(sent(fake, 'POST').single['priceAmount'], '0.00');
      await drain(tester);
    });
  });

  testWidgets('TECH-69: appointment note of flags is cut at 500 code points',
      (tester) async {
    final fake = api();
    await pumpForm(tester, fake);
    await pickLeyla(tester);
    await tap(tester, find.text('Manikür'));
    final note = find.descendant(
        of: find.byWidgetPredicate(
            (w) => w is LabeledTextField && w.label == 'Şərh'),
        matching: find.byType(TextField));
    await tester.ensureVisible(note);
    await tester.enterText(note, '🇦🇿' * 251);
    await settle(tester, 2);
    expect(find.text('500/500'), findsOneWidget);
    await tap(tester, find.text('Saxla'));
    expect(sent(fake, 'POST').single['notes'], '🇦🇿' * 250);
    await drain(tester);
  });

  group('TECH-73 refusals', () {
    const serviceGone = 'Bu xidmət silinib. Başqasını seçin';
    const clientGone = 'Bu müştəri silinib. Başqasını seçin';
    const generic = 'Xəta baş verdi. Yenidən cəhd edin';

    int gets(FakeBackend f, String path) => f.requests
        .where((r) => r.method == 'GET' && r.uri.path == path)
        .length;

    FakeBackend refusing(String code) =>
        api(saveReply: (404, err(code)));

    Future<FakeBackend> filled(WidgetTester tester, FakeBackend fake) async {
      await pumpForm(tester, fake);
      await pickLeyla(tester);
      await tap(tester, find.text('Manikür'));
      return fake;
    }

    testWidgets('A-9, A-10: SERVICE_NOT_FOUND', (tester) async {
      final fake = await filled(tester, refusing('SERVICE_NOT_FOUND'));
      final loads = gets(fake, '/v1/services');
      await tap(tester, find.text('Saxla'));
      expect(find.text(serviceGone), findsOneWidget);
      expect(find.text(generic), findsNothing);
      expect(chip('Manikür', selected: true), findsNothing);
      expect(gets(fake, '/v1/services'), greaterThan(loads));
      expect(find.text('Leyla Məmmədova'), findsOneWidget);
      expect(find.text('30'), findsOneWidget);

      await tap(tester, find.text('Saxla'));
      expect(sent(fake, 'POST'), hasLength(1));
      expect(find.text(serviceGone), findsOneWidget);
      expect(find.text('Xidmət seçin və ya adını yazın'), findsNothing);

      await tap(tester, find.text('Pedikür'));
      expect(find.text(serviceGone), findsNothing);
      await drain(tester);
    });

    testWidgets('A-10: «+ Başqa xidmət» removes the text too', (tester) async {
      await filled(tester, refusing('SERVICE_NOT_FOUND'));
      await tap(tester, find.text('Saxla'));
      await tap(tester, find.text('Başqa xidmət'));
      expect(find.text(serviceGone), findsNothing);
      await drain(tester);
    });

    testWidgets('A-11: the same on PATCH', (tester) async {
      final fake = refusing('SERVICE_NOT_FOUND');
      await pumpForm(tester, fake, appointment: editable());
      await tap(tester, find.text('Pedikür'));
      await tap(tester, find.text('Saxla'));
      expect(sent(fake, 'PATCH'), hasLength(1));
      expect(find.text(serviceGone), findsOneWidget);
      expect(chip('Pedikür', selected: true), findsNothing);
      expect(find.text(generic), findsNothing);
      await drain(tester);
    });

    testWidgets('A-12, A-13: CLIENT_NOT_FOUND', (tester) async {
      final fake = await filled(tester, refusing('CLIENT_NOT_FOUND'));
      // Rule A6: the open Clients list reloads.
      final sub = ProviderScope.containerOf(
              tester.element(find.byType(AppointmentFormSheet)))
          .listen(clientsListProvider, (_, __) {});
      addTearDown(sub.close);
      await settle(tester, 2);
      final loads = gets(fake, '/v1/clients');
      await tap(tester, find.text('Saxla'));
      expect(gets(fake, '/v1/clients'), greaterThan(loads));
      expect(find.text(clientGone), findsOneWidget);
      expect(find.text(generic), findsNothing);
      expect(find.text('Müştəri seçin'), findsNothing);
      expect(chip('Manikür', selected: true), findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(ClientPicker), matching: find.byType(TextField)),
          findsOneWidget);

      await newClient(tester, 'Aysel');
      expect(find.text(clientGone), findsNothing);
      await tap(tester, find.text('Saxla'));
      expect(sent(fake, 'POST').last['client'], {'name': 'Aysel'});
      await drain(tester);
    });

    testWidgets('A-12: the same on PATCH', (tester) async {
      final fake = refusing('CLIENT_NOT_FOUND');
      await pumpEdit(tester, fake);
      await pickLeyla(tester);
      await tap(tester, find.text('Saxla'));
      expect(sent(fake, 'PATCH'), hasLength(1));
      expect(find.text(clientGone), findsOneWidget);
      expect(find.text(generic), findsNothing);
      await drain(tester);
    });

    for (final (code, text) in [
      ('SERVICE_NOT_FOUND', serviceGone),
      ('CLIENT_NOT_FOUND', clientGone),
      ('APPOINTMENT_NOT_EDITABLE',
          'Qeydin statusu dəyişib. Onu redaktə etmək olmaz'),
    ]) {
      testWidgets('A-14: $code after «Yenə də saxla»', (tester) async {
        final fake = api(overlapOnce: true);
        await filled(tester, fake);
        await tap(tester, find.text('Saxla'));
        fake.write = Completer()
          ..complete((code.endsWith('FOUND') ? 404 : 409, err(code)));
        await tap(tester, find.text('Yenə də saxla'));
        expect(find.text(text), findsOneWidget);
        expect(find.text(generic), findsNothing);
        await drain(tester);
      });
    }
  });

  group('CLIENT-02', () {
    Appointment orphan() => Appointment.fromApi(models.Appointment.fromJson(appt(
        id: 'a1',
        startsAt: '2026-12-03T08:00:00Z',
        endsAt: '2026-12-03T08:45:00Z',
        clientName: null)));
    final notes = find.descendant(
        of: find.byWidgetPredicate((w) => w is LabeledTextField && w.maxLines == 4),
        matching: find.byType(TextField));
    final picker = find.byType(ClientPicker);

    testWidgets('M10: the client field is empty; ✕ closes without a question',
        (tester) async {
      await pumpForm(tester, api(), appointment: orphan());
      expect(find.text('Qeydi redaktə et'), findsOneWidget);
      expect(tester.widget<ClientPicker>(picker).value, isNull);
      expect(find.text('Silinmiş müştəri'), findsNothing);
      await tap(tester, find.byTooltip('Bağla'));
      expect(find.text('Dəyişikliklər saxlanılmasın?'), findsNothing);
      expect(find.byType(AppointmentFormSheet), findsNothing);
      await drain(tester);
    });

    testWidgets('M10: only the note → PATCH exactly {notes}', (tester) async {
      final fake = api();
      await pumpForm(tester, fake, appointment: orphan());
      await tester.ensureVisible(notes);
      await tester.enterText(notes, 'yeni');
      await settle(tester, 2);
      await tap(tester, find.text('Saxla'));
      expect(sent(fake, 'PATCH'), [
        {'notes': 'yeni'}
      ]);
      expect(find.text('Müştəri seçin'), findsNothing);
      expect(find.byType(AppointmentFormSheet), findsNothing);
      await drain(tester);
    });

    testWidgets('M10: a client is chosen → {clientId}; removed again → optional',
        (tester) async {
      final fake = api();
      await pumpForm(tester, fake, appointment: orphan());
      await pickLeyla(tester);
      await removeClient(tester);
      await tester.ensureVisible(notes);
      await tester.enterText(notes, 'x');
      await settle(tester, 2);
      await tester.enterText(notes, '');
      await settle(tester, 2);
      await pickLeyla(tester);
      await tap(tester, find.text('Saxla'));
      expect(sent(fake, 'PATCH'), [
        {'clientId': 'c1'}
      ]);
      await drain(tester);
    });

    testWidgets('a new client can be created there', (tester) async {
      final fake = api();
      await pumpForm(tester, fake, appointment: orphan());
      await newClient(tester, 'Aysel');
      await tap(tester, find.text('Saxla'));
      expect(sent(fake, 'PATCH'), [
        {
          'client': {'name': 'Aysel'}
        }
      ]);
      await drain(tester);
    });

    testWidgets('M10: a client removed by ✕ is still required', (tester) async {
      final fake = api();
      await pumpEdit(tester, fake);
      await tap(tester, find.text('Saxla'));
      expect(find.text('Müştəri seçin'), findsOneWidget);
      expect(sent(fake, 'PATCH'), isEmpty);
      await drain(tester);
    });

    testWidgets('M9: the overlapping appointment has no client', (tester) async {
      final fake = api(overlapOnce: true, otherClient: null);
      await pumpForm(tester, fake);
      await pickLeyla(tester);
      await tap(tester, find.text('Manikür'));
      await tap(tester, find.text('Saxla'));
      expect(find.text('10:00 – 10:45 · Silinmiş müştəri · Manikür'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('after CLIENT_NOT_FOUND the search starts anew', (tester) async {
      final fake = api(saveReply: (404, err('CLIENT_NOT_FOUND')));
      await pumpForm(tester, fake);
      await pickLeyla(tester);
      await tap(tester, find.text('Manikür'));
      await tap(tester, find.text('Saxla'));
      expect(find.text('Bu müştəri silinib. Başqasını seçin'), findsOneWidget);
      expect(find.text('Leyla Məmmədova'), findsNothing);
      expect(
          tester
              .widget<TextField>(
                  find.descendant(of: picker, matching: find.byType(TextField)))
              .controller!
              .text,
          '');
      await drain(tester);
    });
  });

  group('TECH-73 service name', () {
    const family = '👩‍👩‍👧'; // 5 code points, 1 grapheme
    const tooLong =
        'Ad 1–60 simvoldan ibarət olmalıdır. Bir emoji bir neçə simvol sayıla bilər';

    Future<Finder> custom(WidgetTester tester, FakeBackend fake) async {
      await pumpForm(tester, fake);
      await pickLeyla(tester);
      await tap(tester, find.text('Başqa xidmət'));
      await enterPrice(tester, '10');
      return find.descendant(
          of: find.byWidgetPredicate(
              (w) => w is LabeledTextField && w.label == 'Xidmətin adı'),
          matching: find.byType(TextField));
    }

    testWidgets('B-1, B-2: 60 code points, no emoji cut in half',
        (tester) async {
      final fake = api();
      final field = await custom(tester, fake);
      String text() => tester.widget<TextField>(field).controller!.text;
      await tester.enterText(field, 'a' * 61);
      expect(text(), 'a' * 60);
      await tester.enterText(field, '');
      await tester.enterText(field, family * 13);
      await settle(tester, 2);
      expect(text(), family * 12);
      await tap(tester, find.text('Saxla'));
      expect(sent(fake, 'POST').single['serviceName'], family * 12);
      await drain(tester);
    });

    testWidgets('B-4: the server refuses serviceName → err_service_name',
        (tester) async {
      final field = await custom(
          tester, api(saveReply: invalid('serviceName', 'too_long')));
      await tester.enterText(field, 'Masaj');
      await tap(tester, find.text('Saxla'));
      expect(find.text(tooLong), findsOneWidget);
      expect(find.text('Xidmət seçin və ya adını yazın'), findsNothing);
      await drain(tester);
    });
  });

  group('CAL-03: further than a year from today (2 Dec 2026)', () {
    const range = 'Tarix bu gündən ən çox 1 il əvvəl və ya sonra ola bilər';

    bool canSave(WidgetTester t) =>
        t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Saxla'))
            .onPressed !=
        null;

    Future<FakeBackend> filled(WidgetTester tester, DateTime day,
        [FakeBackend? backend]) async {
      final fake = backend ?? api();
      await pumpForm(tester, fake, day: day);
      await pickLeyla(tester);
      await tap(tester, find.text('Manikür'));
      return fake;
    }

    for (final (name, day) in [
      ('D-1', DateTime(2027, 12, 2)),
      ('D-2', DateTime(2025, 12, 2)),
    ]) {
      testWidgets('$name: outside → the text at once, «Saxla» off',
          (tester) async {
        await pumpForm(tester, api(), day: day);
        expect(find.text(range), findsOneWidget);
        await pickLeyla(tester);
        await tap(tester, find.text('Manikür'));
        expect(canSave(tester), isFalse);
        await drain(tester);
      });
    }

    for (final day in [DateTime(2027, 12, 1), DateTime(2025, 12, 3)]) {
      testWidgets('D-3: $day is allowed', (tester) async {
        final fake = await filled(tester, day);
        expect(find.text(range), findsNothing);
        await tap(tester, find.text('Saxla'));
        expect(sent(fake, 'POST'), hasLength(1));
        await drain(tester);
      });
    }

    testWidgets('D-4: a day inside, picked in «Tarix», clears it',
        (tester) async {
      final fake = await filled(tester, DateTime(2027, 12, 2));
      expect(find.text(range), findsOneWidget);
      await tap(tester, find.text('Tarix'));
      // The sheet opens on the last allowed month, December 2027.
      await tap(tester, find.text('1').last);
      expect(find.text(range), findsNothing);
      await tap(tester, find.text('Saxla'));
      expect(sent(fake, 'POST').single['startsAt'], startsWith('2027-12-01'));
      await drain(tester);
    });

    Appointment old() => Appointment.fromApi(models.Appointment.fromJson(appt(
        id: 'a1',
        startsAt: '2025-11-01T08:00:00Z',
        endsAt: '2025-11-01T08:45:00Z')));

    testWidgets('D-5: only the note of an old appointment changes → saved',
        (tester) async {
      final fake = api();
      await pumpForm(tester, fake, appointment: old());
      await tester.enterText(find.byType(TextField).last, 'x');
      await settle(tester, 2);
      expect(find.text(range), findsNothing);
      await tap(tester, find.text('Saxla'));
      expect(sent(fake, 'PATCH').single, {'notes': 'x'});
      await drain(tester);
    });

    testWidgets('D-6: its time changed → the text; restored → gone',
        (tester) async {
      await pumpForm(tester, api(), appointment: old());
      await tap(tester, find.text('Vaxt'));
      TimeWheel wheel() => tester.widget<TimeWheel>(find.byType(TimeWheel));
      final was = wheel().minutes;
      wheel().onChanged(was + 5);
      await settle(tester, 2);
      expect(find.text(range), findsOneWidget);
      expect(canSave(tester), isFalse);
      wheel().onChanged(was);
      await settle(tester, 2);
      expect(find.text(range), findsNothing);
      await drain(tester);
    });

    for (final code in ['min', 'max']) {
      testWidgets('D-7: the server refuses startsAt ($code) → at the date',
          (tester) async {
        await filled(tester, DateTime(2026, 12, 3),
            api(saveReply: invalid('startsAt', code)));
        await tap(tester, find.text('Saxla'));
        expect(find.text(range), findsOneWidget);
        expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsNothing);
        await tap(tester, find.text('Vaxt'));
        tester.widget<TimeWheel>(find.byType(TimeWheel)).onChanged(600 + 30);
        await settle(tester, 2);
        expect(find.text(range), findsNothing);
        await drain(tester);
      });
    }

    for (final lang in ['az', 'ru', 'en']) {
      testWidgets('L-1: 320 pt, $lang: the date text fits', (tester) async {
        await pumpForm(tester, api(),
            day: DateTime(2027, 12, 2),
            locale: Locale(lang),
            size: const Size(320, 900));
        expect(
            find.text(lookupAppLocalizations(Locale(lang)).err_appt_date_range),
            findsOneWidget);
        expect(tester.takeException(), isNull);
        await drain(tester);
      });
    }
  });

  for (final lang in ['az', 'ru', 'en']) {
    final l = lookupAppLocalizations(Locale(lang));
    for (final (reply, text) in [
      ((404, err('SERVICE_NOT_FOUND')), l.err_service_gone),
      ((404, err('CLIENT_NOT_FOUND')), l.err_client_gone),
      ((409, err('APPOINTMENT_NOT_EDITABLE')), l.err_appt_not_editable),
      (invalid('serviceName', 'too_long'), l.err_service_name),
    ]) {
      testWidgets('TECH-73 L-1: 320 pt, text ×2, $lang: «$text» fits',
          (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpForm(tester, api(saveReply: reply),
            appointment: editable(),
            locale: Locale(lang),
            size: const Size(320, 568));
        await tap(tester, find.text('Pedikür'));
        await tap(tester, find.text(l.save));
        expect(find.text(text), findsOneWidget);
        expect(tester.takeException(), isNull);
        await drain(tester);
      });
    }
  }

  group('AUD-08 service chips', () {
    Finder box(String label) => find.descendant(
        of: chip(label), matching: find.byType(Container));
    const other = 'Başqa xidmət';

    for (final lang in ['az', 'ru', 'en']) {
      for (final width in [320.0, 393.0]) {
        for (final scale in [1.0, 2.0]) {
          testWidgets('AC1, AC3: $lang, $width, ×$scale: as wide as the text, '
              'the long name whole', (tester) async {
            useTextScale(tester, scale);
            final long = 'Uzun xidmət adı ' * 3 + 'və daha nəsə';
            expect(long.length, 60);
            AppTextStyles.labelLg();
            await loadInter(tester);
            await pumpForm(tester, api(more: [service('s3', long, 60, '0.00')]),
                locale: Locale(lang), size: Size(width, 1600));
            await loadInter(tester);
            final wrap = find.ancestor(
                of: chip(long), matching: find.byType(Wrap));
            expect(tester.getSize(box('Manikür')).width,
                lessThan(tester.getSize(wrap).width));
            expect(tester.getSize(box(long)).width,
                lessThanOrEqualTo(tester.getSize(wrap).width));
            expectNotCut(tester, box(long));
            expect(tester.takeException(), isNull);
            await drain(tester);
          });
        }
      }
    }

    testWidgets('AC1: two short services share a row, «other» is last',
        (tester) async {
      AppTextStyles.labelLg();
      await loadInter(tester);
      await pumpForm(tester, api(), size: const Size(393, 1200));
      await loadInter(tester);
      final a = tester.getRect(box('Manikür'));
      final b = tester.getRect(box('Pedikür'));
      final last = tester.getRect(box(lookupAppLocalizations(const Locale('az'))
          .appt_other_service));
      expect(b.top, a.top);
      expect(b.left - a.right, 8);
      expect(last.top > b.top || last.left > b.right, isTrue);
      await drain(tester);
    });

    testWidgets('AC2: no services → only «other»', (tester) async {
      final base = api();
      await pumpForm(
          tester,
          FakeBackend((o) async => o.uri.path == '/v1/services'
              ? (200, {'items': <Object>[]})
              : base.handler(o)));
      expect(tester.widgetList(find.descendant(
          of: find.ancestor(of: chip(other), matching: find.byType(Wrap)),
          matching: find.byType(InkWell))), hasLength(1));
      await drain(tester);
    });

    testWidgets('AC4: a one-letter name is at least 44 × 44', (tester) async {
      await pumpForm(tester, api(more: [service('s3', 'i', 60, '0.00')]));
      final size = tester.getSize(box('i'));
      expect(size.width, 44);
      expect(size.height, 44);
      await drain(tester);
    });

    for (final dark in [false, true]) {
      testWidgets('AC5, AC6, AC28: «other» outlined, then as selected, '
          'dark: $dark', (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpForm(tester, api(), dark: dark);
        final t = tester.element(chip(other)).tokens;
        BoxDecoration deco(String label) =>
            tester.widget<Container>(box(label)).decoration! as BoxDecoration;
        Icon plus() => tester.widget<Icon>(find.descendant(
            of: chip(other), matching: find.byType(Icon)));
        final text = find.descendant(of: chip(other), matching: find.text(other));

        expect(deco(other).color, isNull);
        expect(deco(other).border, Border.all(color: t.borderStrong));
        expect(deco(other).borderRadius, BorderRadius.circular(20));
        expect(textColor(tester, text), t.textAccent);
        expect((plus().icon, plus().size, plus().color),
            (LucideIcons.plus, 16, t.textAccent));
        expect(deco('Manikür').color, t.bgSurfaceRaised);
        expect(textColor(tester,
            find.descendant(of: chip('Manikür'), matching: find.text('Manikür'))),
            t.textPrimary);
        for (final (text, fill) in [
          (t.textAccent, t.bgSurface),
          (t.textPrimary, t.bgSurfaceRaised),
          (t.textOnAccent, t.accentFill),
        ]) {
          expect(contrast(text, fill, t.bgSurface), greaterThanOrEqualTo(4.5));
        }
        expect(tester.getSemantics(chip(other)),
            containsSemantics(label: other, isButton: true, isSelected: false));

        await tap(tester, chip(other));
        expect(deco(other).color, t.accentFill);
        expect(deco(other).border, Border.all(color: t.accentFill));
        expect(textColor(tester, text), t.textOnAccent);
        expect(plus().color, t.textOnAccent);
        expect(
            find.byWidgetPredicate(
                (w) => w is LabeledTextField && w.label == 'Xidmətin adı'),
            findsOneWidget);
        expect(tester.getSemantics(chip(other)),
            containsSemantics(label: other, isButton: true, isSelected: true));
        semantics.dispose();
        await drain(tester);
      });
    }

    testWidgets('AC8: while saving a chip tap changes nothing', (tester) async {
      final base = api();
      final reply = Completer<(int, Object)>();
      await pumpForm(
          tester,
          FakeBackend((o) async =>
              o.method == 'POST' ? reply.future : base.handler(o)));
      await pickLeyla(tester);
      await tap(tester, find.text('Manikür'));
      await tap(tester, find.text('Saxla'));
      await tester.tap(chip('Pedikür'), warnIfMissed: false);
      await tester.pump();
      expect(chip('Manikür', selected: true), findsOneWidget);
      expect(chip('Pedikür', selected: false), findsOneWidget);
      reply.complete((500, err('INTERNAL')));
      await settle(tester, 6);
      await drain(tester);
    });
  });
}
