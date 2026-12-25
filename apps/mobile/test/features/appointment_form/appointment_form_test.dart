import 'package:dio/dio.dart' show DioException;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart' as models;
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/appointment_form/presentation/client_picker.dart' show NewClient;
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

/// [overlapOnce] → the first save answers `409 APPOINTMENT_OVERLAP`;
/// [saveReply] answers every save; [offline] → saves get no response.
FakeBackend api({bool overlapOnce = false, (int, Object)? saveReply, bool offline = false}) {
  var overlap = overlapOnce;
  return FakeBackend((o) async {
    if (o.method == 'POST' || o.method == 'PATCH') {
      if (offline) throw DioException.connectionError(requestOptions: o, reason: 'offline');
      if (saveReply != null) return saveReply;
    }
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
    await tap(tester, find.text('+ Başqa xidmət'));
    await tap(tester, find.text('Saxla'));
    expect(find.text('Xidmət seçin və ya adını yazın'), findsOneWidget);
    expect(sent(fake, 'POST'), isEmpty);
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

  Future<void> newClient(WidgetTester tester, String name, {String phone = ''}) async {
    await tester.enterText(find.byType(TextField).first, name);
    await settle(tester, 6);
    await tap(tester, find.text('Yeni müştəri: «$name»'));
    if (phone.isNotEmpty) {
      await tester.enterText(find.byType(TextField).at(1), phone);
      await settle(tester, 2);
    }
  }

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
    expect(find.text('Nömrə 9 rəqəmdən ibarət olmalıdır'), findsOneWidget);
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
    await pumpForm(tester, api(saveReply: invalid('startsAt', 'min')));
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

  testWidgets('audit №4: edit offers no new client (PATCH takes only clientId), '
      'so nothing is silently dropped', (tester) async {
    final a = Appointment.fromApi(models.Appointment.fromJson(appt(
        id: 'a1',
        startsAt: '2026-12-03T08:00:00Z',
        endsAt: '2026-12-03T08:45:00Z',
        clientName: 'Leyla Məmmədova')));
    final fake = api();
    await pumpForm(tester, fake, appointment: a);
    await tap(tester, find.byTooltip('Bağla').last); // ✕ on the client row
    await tester.enterText(find.byType(TextField).first, 'Kamran');
    await settle(tester, 6);
    expect(find.text('Yeni müştəri: «Kamran»'), findsNothing);
    expect(find.text('Redaktədə yalnız mövcud müştərini seçmək olar'), findsOneWidget);

    // Another existing client is saved.
    await tap(tester, find.text('Leyla Məmmədova'));
    await tap(tester, find.text('Saxla'));
    expect(fake.requests.singleWhere((r) => r.method == 'PATCH').data, {'clientId': 'c1'});
    await drain(tester);
  });

  testWidgets('audit №9: AZ labels upper-case «i» as «İ»', (tester) async {
    await pumpForm(tester, api());
    expect(find.text('MÜŞTƏRİ'), findsOneWidget);
    expect(find.text('XİDMƏT'), findsOneWidget);
    await drain(tester);
  });
}
