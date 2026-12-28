// TECH-75: the client field of the appointment form — a new client by the
// typed name (№37), a taken number (№44), a deleted client (CLIENT-02).
import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_native_contact_picker/model/contact.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/api/api_models.dart' as models;
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/labeled_text_field.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/appointment_form/presentation/client_picker.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/clients/data/clients_repository.dart';
import 'package:sheasy/features/clients/domain/client_format.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/api/fake_backend.dart';
import '../../core/widgets/unsaved_close.dart';
import '../../core/widgets/visual_check.dart';
import '../auth/auth_harness.dart';
import '../calendar/appointments_harness.dart' show appt;
import '../phone_input.dart';
import 'appointment_form_test.dart' as form;

const aysel = {'id': 'c9', 'name': 'Aysel', 'phoneNumber': '+994501234567'};
const pick = 'Siyahıdan müştəri seçin və ya «Yeni müştəri» sətrinə basın';
const check =
    'Yeni müştəri kimi əlavə olunacaq. Yoxlayın və yenidən «Saxla» düyməsinə basın';
const taken = 'Bu nömrə ilə başqa müştəri var: Aysel';
const use = 'Bu müştərini seç';
const notAz = 'Azərbaycan nömrəsi lazımdır: +994 və 9 rəqəm';
const incomplete = 'Nömrə tam deyil. Nümunə: 50\u00a0123-45-67';
const nameError = 'Ad 2–60 simvoldan ibarət olmalıdır';
const gone = 'Bu müştəri silinib. Başqasını seçin';
const question = 'Dəyişikliklər saxlanılmasın?';
const movedTo = 'Qeyd mövcud müştəriyə yazıldı: Aysel';

/// Answers the searches by [search] (null = the clients whose name or number
/// has the query), everything else like [form.api]. [reply] answers saves.
class Api {
  Api({this.clients = const [aysel, form.leyla], this.search, this.reply});

  List<Object> clients;
  FutureOr<(int, Object)?> Function(String q)? search;
  (int, Object)? Function(Map body)? reply;

  late final fake = FakeBackend((o) async {
    final q = o.uri.queryParameters['query'];
    if (o.uri.path == '/v1/clients' && q != null) {
      final own = await search?.call(q);
      if (own != null) return own;
      final digits = q.replaceAll(RegExp(r'\D'), '');
      return (
        200,
        form.clientPage([
          for (final c in clients.cast<Map>())
            if ('${c['name']}'.toLowerCase().contains(q.toLowerCase()) ||
                digits.length >= 3 && '${c['phoneNumber']}'.contains(digits))
              c.cast<String, Object?>()
        ])
      );
    }
    if (o.method != 'GET') {
      final own = reply?.call(o.data as Map);
      if (own != null) return own;
    }
    return base.handler(o);
  });
  final base = form.api();

  List<String> get queries => [
        for (final r in fake.requests)
          if (r.path == '/v1/clients') '${r.queryParameters['query']}'
      ];
  List<Map> get saves => [...form.sent(fake, 'POST'), ...form.sent(fake, 'PATCH')];
}

(int, Object) empty() => (200, form.clientPage(const []));
(int, Object) savedAs(String? name, [int status = 201]) => (
      status,
      appt(
          id: 'new',
          startsAt: '2026-12-02T06:00:00Z',
          endsAt: '2026-12-02T07:00:00Z',
          clientName: name)
    );

Finder saveButton() => find
    .descendant(
        of: find.byType(AppointmentFormSheet), matching: find.byType(FilledButton))
    .last;
bool saveOn(WidgetTester t) =>
    t.widget<FilledButton>(saveButton()).onPressed != null;
bool busy(WidgetTester t) => find
    .descendant(of: saveButton(), matching: find.byType(CircularProgressIndicator))
    .evaluate()
    .isNotEmpty;

final search = find.byType(TextField).first;
final nameField = find.byType(TextField).first;
final phoneField = find.byType(TextField).at(1);
String text(WidgetTester t, Finder f) => t.widget<TextField>(f).controller!.text;
Finder row(String q) => find.text('Yeni müştəri: «$q»');

Future<void> type(WidgetTester t, String s, [int frames = 6]) async {
  await t.enterText(search, s);
  await settle(t, frames);
}

Future<void> save(WidgetTester t) => form.tap(t, find.text('Saxla'));

Appointment orphan() => Appointment.fromApi(models.Appointment.fromJson(appt(
    id: 'a1',
    startsAt: '2026-12-03T08:00:00Z',
    endsAt: '2026-12-03T08:45:00Z',
    clientName: null)));

Finder notes() => find.descendant(
    of: find.byWidgetPredicate((w) => w is LabeledTextField && w.maxLines == 4),
    matching: find.byType(TextField));

void main() {
  group('TECH-143 B: more matches than rows', () {
    String hint(int n) =>
        'İlk $n müştəri göstərilir. Adı və ya nömrəni dəqiqləşdirin';
    final anyHint = find.textContaining('müştəri göstərilir');
    (int, Object) page(int rows, int total) => (
          200,
          {
            ...form.clientPage([
              for (var i = 0; i < rows; i++) {'id': 'm$i', 'name': 'Ay $i'}
            ]),
            'totalItems': total,
          }
        );
    Future<Api> pumpPicker(WidgetTester t,
        FutureOr<(int, Object)?> Function(String q) search,
        {Size size = const Size(390, 844), Locale locale = const Locale('az')}) async {
      final a = Api(search: search);
      ClientChoice? value;
      await pumpAuth(t, a.fake,
          size: size,
          locale: locale,
          home: Scaffold(
              body: SingleChildScrollView(
                  child: StatefulBuilder(
                      builder: (_, set) => ClientPicker(
                          value: value,
                          onChanged: (v) => set(() => value = v))))));
      return a;
    }

    testWidgets('B1, B4, B6: after the last row, not tappable, read after the '
        'rows', (t) async {
      final semantics = t.ensureSemantics();
      await pumpPicker(t, (_) => page(2, 25));
      await type(t, 'Ay');
      expect(find.text(hint(2)), findsOneWidget);
      expect(t.getTopLeft(find.text(hint(2))).dy,
          greaterThan(t.getBottomLeft(find.text('Ay 1')).dy));
      expect(
          find.ancestor(of: find.text(hint(2)), matching: find.byType(InkWell)),
          findsNothing);
      final order = t.semantics
          .simulatedAccessibilityTraversal()
          .map((n) => n.label)
          .toList();
      expect(order.indexWhere((s) => s.contains(hint(2))),
          greaterThan(order.indexWhere((s) => s.contains('Ay 1'))));
      semantics.dispose();
      await drain(t);
    });

    for (final (rows, total) in [(2, 2), (2, 1), (0, 0), (0, 5)]) {
      testWidgets('B2: $rows rows of $total → no hint', (t) async {
        await pumpPicker(t, (_) => page(rows, total));
        await type(t, 'Ay');
        expect(anyHint, findsNothing);
        await drain(t);
      });
    }

    testWidgets('B2, B3: gone while searching, on error and on an empty field; '
        'a late answer brings none', (t) async {
      final late = Completer<(int, Object)>();
      await pumpPicker(
          t,
          (q) => switch (q) {
                'bad' => (500, err('INTERNAL')),
                'slow' => late.future,
                _ => page(2, 25),
              });
      await type(t, 'Ay');
      await t.enterText(search, 'slow');
      await t.pump();
      expect(anyHint, findsNothing);
      await settle(t, 6);
      expect(anyHint, findsNothing);
      await type(t, 'bad');
      expect(anyHint, findsNothing);
      late.complete(page(2, 25));
      await settle(t);
      expect(anyHint, findsNothing);
      await type(t, 'Ay');
      expect(anyHint, findsOneWidget);
      await type(t, '');
      expect(anyHint, findsNothing);
      await drain(t);
    });

    for (final (lang, text) in [
      ('az', hint(2)),
      ('ru', 'Показаны первые 2. Уточните имя или номер'),
      ('en', 'Showing the first 2. Refine the name or number'),
    ]) {
      testWidgets('B4, B5: 320, ×2, $lang: wraps inside the screen', (t) async {
        useTextScale(t, 2);
        await pumpPicker(t, (_) => page(2, 25),
            size: const Size(320, 568), locale: Locale(lang));
        await type(t, 'Ay');
        final r = t.getRect(find.text(text));
        expect(r.left, greaterThanOrEqualTo(0));
        expect(r.right, lessThanOrEqualTo(320));
        expect(r.height, greaterThan(40));
        expect(t.takeException(), isNull);
        await drain(t);
      });
    }
  });

  /// The form with «Manikür» chosen: only the client is left.
  Future<Api> open(WidgetTester t, [Api? api, List<Contact>? contacts]) async {
    final a = api ?? Api();
    await form.pumpForm(t, a.fake, overrides: [
      if (contacts != null)
        contactPickerProvider.overrideWithValue(() async => contacts.single),
    ]);
    await form.tap(t, find.text('Manikür'));
    return a;
  }

  /// The new client card with a name, then the number.
  Future<Api> card(WidgetTester t, String phone, [Api? api]) async {
    final a = await open(t, api);
    await form.newClient(t, 'Leyla K.');
    a.fake.requests.clear();
    await insertAt(t, phoneField, phone);
    return a;
  }

  group('№37 the field', () {
    testWidgets('AC1: «Yeni müştəri» is first and does not move', (t) async {
      final answer = Completer<(int, Object)>();
      await open(t, Api(search: (_) => answer.future));
      await t.enterText(search, 'Kam');
      await t.pump();
      // From the field: the sheet itself grows with its content.
      Rect place(Finder f) => t.getRect(f).shift(-t.getTopLeft(search));
      final at = place(row('Kam'));
      expect(t.getSize(find.ancestor(of: row('Kam'), matching: find.byType(InkWell)).first)
          .height, greaterThanOrEqualTo(52));
      await settle(t, 5);
      expect(place(row('Kam')), at);
      answer.complete((
        200,
        form.clientPage([
          for (var i = 1; i <= 5; i++) {'id': 'k$i', 'name': 'Kamran $i'}
        ])
      ));
      await settle(t, 3);
      expect(place(row('Kam')), at);
      for (var i = 1; i <= 5; i++) {
        expect(place(find.text('Kamran $i')).top, greaterThan(at.bottom));
      }
      final dividers = find.descendant(
          of: find.byType(ClientPicker), matching: find.byType(Divider));
      expect(dividers, findsNWidgets(5));
      expect(t.widget<Divider>(dividers.first).color,
          t.element(dividers.first).tokens.borderDefault);
      await drain(t);
    });

    testWidgets('rule 1: hint and the permanent label', (t) async {
      final semantics = t.ensureSemantics();
      await open(t);
      expect(find.text('Ad və ya nömrə yazın'), findsOneWidget);
      const label = 'Müştəri, Ad və ya nömrə yazın';
      expect(t.getSemantics(search).label, label);
      await type(t, 'Kam');
      expect(t.getSemantics(search).label, label);
      semantics.dispose();
      await drain(t);
    });

    testWidgets('AC2: empty → err_appt_client', (t) async {
      final a = await open(t);
      await save(t);
      expect(find.text('Müştəri seçin'), findsOneWidget);
      // Right under its field, above «Kontaktlardan seç».
      final error = t.getRect(find.text('Müştəri seçin'));
      expect(error.top - t.getRect(search).bottom, inInclusiveRange(0, 12));
      expect(error.bottom,
          lessThanOrEqualTo(t.getRect(find.text('Kontaktlardan seç')).top));
      expect(saveOn(t), isFalse);
      expect(a.saves, isEmpty);
      await drain(t);
    });

    testWidgets('AC3: nobody found → the card, then one POST', (t) async {
      final a = await open(t);
      await type(t, ' Kamran 2 ');
      await save(t);
      expect(text(t, nameField), 'Kamran 2');
      expect(find.text(check), findsOneWidget);
      final icon = t.widget<Icon>(find.byIcon(LucideIcons.info));
      expect((icon.size, icon.color),
          (16, t.element(find.byIcon(LucideIcons.info)).tokens.textAccent));
      expect(a.saves, isEmpty);
      await save(t);
      expect(a.saves.single['client'], {'name': 'Kamran 2'});
      expect(find.byType(AppointmentFormSheet), findsNothing);
      await drain(t);
    });

    testWidgets('AC4: a number → the phone, the name is missing', (t) async {
      final a = await open(t, Api(clients: const []));
      await type(t, '50 123 45 67');
      await save(t);
      expect(text(t, nameField), '');
      expect(text(t, phoneField), '50 123-45-67');
      expect(find.text(nameError), findsOneWidget);
      expect(find.text(check), findsNothing);
      expect(a.saves, isEmpty);
      await drain(t);
    });

    testWidgets('AC5, AC10: clients found → pick; an edit hides it', (t) async {
      final a = await open(t);
      await type(t, 'Ay');
      await save(t);
      expect(find.text(pick), findsOneWidget);
      expect(find.text('Aysel'), findsOneWidget);
      expect(t.getTopLeft(find.text(pick)).dy,
          greaterThan(t.getBottomLeft(find.text('Aysel')).dy));
      expect(saveOn(t), isFalse);
      expect(a.saves, isEmpty);
      await t.enterText(search, 'Ays');
      await t.pump();
      expect(find.text(pick), findsNothing);
      expect(saveOn(t), isTrue);
      await drain(t);
    });

    testWidgets('AC6: «Saxla» before the answer; nobody → the error goes',
        (t) async {
      final answer = Completer<(int, Object)>();
      final a = await open(t, Api(search: (_) => answer.future));
      await t.enterText(search, 'Kamran 2');
      await t.pump();
      await t.tap(find.text('Saxla'));
      await t.pump();
      expect(find.text(pick), findsOneWidget);
      await settle(t, 5);
      expect(find.text(pick), findsOneWidget);
      expect(saveOn(t), isFalse);
      answer.complete(empty());
      await settle(t, 3);
      expect(find.text(pick), findsNothing);
      expect(saveOn(t), isTrue);
      expect(find.text(check), findsNothing);
      expect(a.saves, isEmpty);
      await drain(t);
    });

    testWidgets('AC6: … clients found → the error stays', (t) async {
      final answer = Completer<(int, Object)?>();
      await open(t, Api(search: (_) => answer.future));
      await t.enterText(search, 'Ay');
      await t.pump();
      await t.tap(find.text('Saxla'));
      answer.complete(null);
      await settle(t, 5);
      expect(find.text('Aysel'), findsOneWidget);
      expect(find.text(pick), findsOneWidget);
      await drain(t);
    });

    testWidgets('AC7: a failed search is not «nobody»', (t) async {
      final a =
          await open(t, Api(search: (_) => throw const SocketException('offline')));
      await type(t, 'Kamran 2');
      expect(
          (t.widget<ClientPicker>(find.byType(ClientPicker)).value as ClientQuery)
              .search,
          ClientSearch.failed);
      await save(t);
      expect(find.text(pick), findsOneWidget);
      expect(find.text(check), findsNothing);
      await form.tap(t, row('Kamran 2'));
      expect(text(t, nameField), 'Kamran 2');
      expect(find.text(check), findsNothing);
      expect(a.saves, isEmpty);
      await drain(t);
    });

    testWidgets('155-AC8: a new text after a failed search: neither the clients '
        'found before nor the error', (t) async {
      final answer = Completer<(int, Object)?>();
      await open(
          t,
          Api(
              search: (q) => switch (q) {
                    'ays' => (500, err('INTERNAL')),
                    'kam' => answer.future,
                    _ => null,
                  }));
      await type(t, 'ley');
      expect(find.text('Leyla Məmmədova'), findsOneWidget);
      await type(t, 'ays');
      expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsOneWidget);
      await t.enterText(search, 'kam');
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 100));
        expect(find.text('Leyla Məmmədova'), findsNothing);
        expect(find.text('Aysel'), findsNothing);
        expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsNothing);
        expect(row('kam'), findsOneWidget);
      }
      answer.complete(null);
      await settle(t);
      await drain(t);
    });

    testWidgets('a late answer to the text before is not the answer to this one',
        (t) async {
      final first = Completer<(int, Object)>();
      await open(t, Api(search: (q) => q == 'Kam' ? first.future : null));
      await type(t, 'Kam', 4);
      await t.enterText(search, 'Kamr');
      first.complete(empty());
      await t.pump(const Duration(milliseconds: 50));
      await t.tap(find.text('Saxla'));
      await t.pump();
      expect(find.text(pick), findsOneWidget);
      await drain(t);
    });

    for (final (how, close) in sheetCloseWays) {
      testWidgets('AC8, AC9: the typed name is input: $how', (t) async {
        await form.pumpForm(t, Api().fake);
        expect(saveOn(t), isFalse);
        await type(t, 'Kamran');
        expect(saveOn(t), isTrue);
        await close(t);
        await settle(t, 6);
        expect(find.text(question), findsOneWidget);
        await form.tap(t, find.text('Geri'));
        expect(text(t, search), 'Kamran');
        await type(t, '   ');
        expect(saveOn(t), isFalse);
        await close(t);
        await settle(t, 6);
        expect(find.text(question), findsNothing);
        expect(find.byType(AppointmentFormSheet), findsNothing);
        await drain(t);
      });
    }

    testWidgets('AC11: the check line goes with an edit of name or phone',
        (t) async {
      await open(t);
      for (final f in [nameField, phoneField]) {
        await type(t, 'Kamran 2');
        await save(t);
        expect(find.text(check), findsOneWidget);
        await insertAt(t, f, '5');
        expect(find.text(check), findsNothing);
        await form.tap(t, find.text('Mövcuddan seç'));
      }
      await drain(t);
    });

    testWidgets('rule 9: a refused paste replaces the check line', (t) async {
      await open(t);
      await type(t, 'Kamran 2');
      await save(t);
      await insertAt(t, phoneField, '+7 912 345 67 89');
      expect(find.text(check), findsNothing);
      expect(find.text(notAz), findsOneWidget);
      await drain(t);
    });

    testWidgets('a number typed into the card «Saxla» opened is not an error '
        'from the first digit', (t) async {
      await open(t);
      await type(t, 'Ay');
      await save(t);
      expect(find.text(pick), findsOneWidget);
      await type(t, 'Kamran 2');
      await save(t);
      await insertAt(t, phoneField, '5');
      expect(find.text(incomplete), findsNothing);
      expect(saveOn(t), isTrue);
      await save(t);
      expect(find.text(incomplete), findsOneWidget);
      await drain(t);
    });

    testWidgets('AC12: «Mövcuddan seç» gives the name, else the number, back',
        (t) async {
      final a = await open(t);
      await form.newClient(t, 'Kamran', phone: '55');
      a.fake.requests.clear();
      await form.tap(t, find.text('Mövcuddan seç'));
      expect(text(t, search), 'Kamran');
      expect(a.queries, ['Kamran']);

      await form.tap(t, row('Kamran'));
      await t.enterText(nameField, ' ');
      await t.enterText(phoneField, '50123');
      await form.tap(t, find.text('Mövcuddan seç'));
      expect(text(t, search), '50 123');

      await form.tap(t, row('50 123'));
      await t.enterText(phoneField, '');
      await form.tap(t, find.text('Mövcuddan seç'));
      expect(text(t, search), '');
      expect(find.byIcon(LucideIcons.plus), findsOneWidget); // «Başqa xidmət»
      await drain(t);
    });

    testWidgets('AC13: scrolls to the first error, all are shown', (t) async {
      final a = Api();
      await form.pumpForm(t, a.fake, size: const Size(390, 500));
      await type(t, 'Ay');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.ensureVisible(notes());
      await settle(t, 2);
      expect(search.hitTestable(), findsNothing);
      t.testTextInput.hide();
      await t.tap(find.text('Saxla'));
      await settle(t, 3);
      expect(find.text('MÜŞTƏRİ').hitTestable(), findsOneWidget);
      expect(find.text(pick), findsOneWidget);
      expect(find.text('Xidmət seçin və ya adını yazın'), findsOneWidget);
      expect(find.text('Qiymət daxil edin'), findsOneWidget);
      expect(t.testTextInput.isVisible, isFalse);

      await form.tap(t, find.text('Aysel'));
      await form.enterPrice(t, '5');
      await t.ensureVisible(notes());
      await settle(t, 2);
      // «Saxla» is off until a service is chosen; the error is above.
      expect(saveOn(t), isFalse);
      expect(a.saves, isEmpty);
      await drain(t);
    });

    testWidgets('AC13: the client is fine, no service → the service', (t) async {
      final a = Api();
      await form.pumpForm(t, a.fake, size: const Size(390, 420));
      await type(t, 'Ay');
      await form.tap(t, find.text('Aysel'));
      await t.ensureVisible(notes());
      await settle(t, 2);
      expect(find.text('XİDMƏT').hitTestable(), findsNothing);
      await t.tap(find.text('Saxla'));
      await settle(t, 3);
      expect(find.text('XİDMƏT').hitTestable(), findsOneWidget);
      expect(a.saves, isEmpty);
      await drain(t);
    });

    testWidgets('a client taken off by ✕ leaves an empty field', (t) async {
      await open(t);
      await type(t, 'Ays');
      await form.tap(t, find.text('Aysel'));
      await form.removeClient(t);
      expect(text(t, search), '');
      expect(row('Ays'), findsNothing);
      await drain(t);
    });

    testWidgets('AC14: edit, two «Saxla» → one PATCH', (t) async {
      final a = Api();
      await form.pumpEdit(t, a.fake);
      await type(t, 'Kamran');
      await save(t);
      expect(find.text(check), findsOneWidget);
      expect(a.saves, isEmpty);
      await save(t);
      expect(a.saves, [
        {
          'client': {'name': 'Kamran'}
        }
      ]);
      await drain(t);
    });

    testWidgets('AC15: no client: empty is fine, text is not', (t) async {
      final a = Api();
      await form.pumpForm(t, a.fake, appointment: orphan());
      await type(t, 'Ay');
      await save(t);
      expect(find.text(pick), findsOneWidget);
      await t.binding.handlePopRoute();
      await settle(t, 4);
      expect(find.text(question), findsOneWidget);
      await form.tap(t, find.text('Geri'));
      await type(t, '');
      await t.enterText(notes(), 'x');
      await settle(t, 2);
      await save(t);
      expect(a.saves, [
        {'notes': 'x'}
      ]);
      await drain(t);
    });
  });

  group('№44 a taken number', () {
    testWidgets('AC16, AC19: 300 ms, one request, the name; choose him',
        (t) async {
      final a = await card(t, '501234567');
      await t.pump(const Duration(milliseconds: 290));
      expect(a.queries, isEmpty);
      await settle(t, 3);
      expect(a.queries, ['501234567']);
      expect(find.text(taken), findsOneWidget);
      final t0 = t.element(find.text(taken)).tokens;
      expect(textColor(t, find.text(taken)), t0.statusError);
      final side =
          t.widget<TextField>(phoneField).decoration!.focusedBorder!.borderSide;
      expect((side.color, side.width), (t0.statusError, 2));
      final button = find.ancestor(of: find.text(use), matching: find.bySubtype<TextButton>());
      expect(t.getSize(button).height, greaterThanOrEqualTo(44));
      final icon = t.widget<Icon>(find.byIcon(LucideIcons.userCheck));
      expect(icon.size, 20);
      expect(find.text('Mövcuddan seç'), findsOneWidget);

      expect(t.testTextInput.isVisible, isTrue);
      await form.tap(t, find.text(use));
      expect(t.testTextInput.isVisible, isFalse);
      expect(find.text('Aysel'), findsOneWidget);
      expect(find.text('Leyla K.'), findsNothing);
      await save(t);
      expect(a.saves.single['clientId'], 'c9');
      expect(a.saves.single.containsKey('client'), isFalse);
      expect(find.byType(SnackBar), findsNothing);
      await drain(t);
    });

    testWidgets('AC17: only a part matches → nothing', (t) async {
      final a = await card(
          t,
          '501234567',
          Api(
              search: (q) => (
                    200,
                    form.clientPage([
                      {'id': 'x', 'name': 'Aysel', 'phoneNumber': '+994450123456'},
                      {'id': 'y', 'name': 'Aysel'},
                    ])
                  )));
      await settle(t, 6);
      expect(a.queries, hasLength(1));
      expect(find.textContaining('başqa müştəri'), findsNothing);
      await drain(t);
    });

    testWidgets('AC18, AC26: «Saxla» sends nothing, scrolls to the error',
        (t) async {
      final a = Api();
      await form.pumpForm(t, a.fake, size: const Size(390, 400));
      await form.newClient(t, 'Leyla K.', phone: '501234567');
      await form.tap(t, find.text('Manikür'));
      await t.enterText(nameField, '');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pump();
      await t.ensureVisible(notes());
      await settle(t, 4);
      expect(find.text(taken).hitTestable(), findsNothing);
      expect(saveOn(t), isTrue);
      await t.tap(find.text('Saxla'));
      await settle(t, 3);
      expect(find.text(nameError), findsOneWidget);
      expect(find.text(taken), findsOneWidget);

      await t.enterText(nameField, 'Leyla K.');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.ensureVisible(notes());
      await settle(t, 2);
      expect(saveOn(t), isTrue);
      await t.tap(find.text('Saxla'));
      await settle(t, 3);
      expect(find.text(taken).hitTestable(), findsOneWidget);
      expect(a.saves, isEmpty);
      await drain(t);
    });

    testWidgets('AC20: a digit removed → gone at once; a late answer is dropped',
        (t) async {
      final late = Completer<(int, Object)?>();
      var held = false;
      await card(t, '501234567', Api(search: (q) => held ? late.future : null));
      await settle(t, 6);
      expect(find.text(taken), findsOneWidget);
      await t.enterText(phoneField, '50 123-45-6');
      await t.pump();
      expect(find.text(taken), findsNothing);
      expect(find.text(use), findsNothing);
      held = true;
      await insertAt(t, phoneField, '7');
      await settle(t, 4); // asked
      await t.enterText(phoneField, '50 123-45-6');
      late.complete(null);
      await settle(t, 4);
      expect(find.text(taken), findsNothing);
      await drain(t);
    });

    for (final isTaken in [true, false]) {
      testWidgets('AC21, AC22: «Saxla» in the pause → checked at once, once; '
          'taken: $isTaken', (t) async {
        final answer = Completer<(int, Object)?>();
        final a = await card(
            t, '501234567', Api(search: (q) => q == '501234567' ? answer.future : null));
        await t.tap(find.text('Saxla'));
        await settle(t, 1);
        expect(a.queries, ['501234567']);
        await settle(t, 6);
        expect(a.queries, hasLength(1));
        expect(busy(t), isTrue);
        expect(t.widgetList<TextField>(find.byType(TextField)).every((f) => f.readOnly),
            isTrue);
        await t.tapAt(const Offset(195, 12));
        await t.binding.handlePopRoute();
        await settle(t, 3);
        expect(find.text(question), findsNothing);
        expect(find.byType(AppointmentFormSheet), findsOneWidget);
        expect(a.saves, isEmpty);
        answer.complete(isTaken ? null : empty());
        await settle(t, 6);
        if (isTaken) {
          expect(a.saves, isEmpty);
          expect(busy(t), isFalse);
          expect(find.text(taken), findsOneWidget);
        } else {
          expect(a.saves, hasLength(1));
          expect(a.saves.single['client'],
              {'name': 'Leyla K.', 'phoneNumber': '+994501234567'});
        }
        await drain(t);
      });
    }

    for (final (what, answer) in <(String, (int, Object) Function())>[
      ('500', () => (500, err('INTERNAL'))),
      ('429', () => (429, err('RATE_LIMITED'))),
      ('no network', () => throw const SocketException('offline')),
    ]) {
      testWidgets('AC23: the check fails ($what) → saved', (t) async {
        final a = await card(t, '501234567',
            Api(search: (q) => q == '501234567' ? answer() : null));
        await settle(t, 6);
        expect(find.textContaining('başqa müştəri'), findsNothing);
        await save(t);
        expect(a.saves, hasLength(1));
        await drain(t);
      });
    }

    Contact contact(String phone) =>
        Contact(fullName: 'Aysel Q.', selectedPhoneNumber: phone);

    testWidgets('AC24: a contact who is a client', (t) async {
      final a = await open(t, null, [contact('050 123 45 67')]);
      await form.tap(t, find.text('Kontaktlardan seç'));
      expect(find.text('Aysel'), findsOneWidget);
      expect(a.queries, ['501234567']);
      await drain(t);
    });

    testWidgets('AC24: a contact who is not → no second request', (t) async {
      final a = await open(t, Api(clients: const []), [contact('050 123 45 67')]);
      await form.tap(t, find.text('Kontaktlardan seç'));
      expect(text(t, phoneField), '50 123-45-67');
      await save(t);
      expect(a.queries, ['501234567']);
      expect(a.saves, hasLength(1));
      await drain(t);
    });

    testWidgets('rule 14: a contact whose lookup failed → checked at once',
        (t) async {
      var n = 0;
      final a = await open(
          t,
          Api(search: (_) => n++ == 0 ? (500, err('INTERNAL')) : null),
          [contact('050 123 45 67')]);
      await t.tap(find.text('Kontaktlardan seç'));
      await settle(t, 2);
      expect(a.queries, hasLength(2));
      expect(find.text(taken), findsOneWidget);
      await drain(t);
    });

    testWidgets('AC25: edit, her own number → choose her again', (t) async {
      const own = {'id': 'c-a1', 'name': 'Aysel', 'phoneNumber': '+994502221409'};
      final a = Api(clients: const [own]);
      await form.pumpEdit(t, a.fake);
      await form.newClient(t, 'Kamran', phone: '502221409');
      await settle(t, 4);
      expect(find.text(taken), findsOneWidget);
      await form.tap(t, find.text(use));
      await save(t);
      expect(a.saves, isEmpty);
      expect(find.byType(AppointmentFormSheet), findsNothing);
      await drain(t);
    });

    testWidgets('rule 40: a refused paste over «taken»; «Saxla» brings it back',
        (t) async {
      final a = await card(t, '501234567');
      await settle(t, 6);
      await insertAt(t, phoneField, '+7 916 123 45 67');
      expect(find.text(notAz), findsOneWidget);
      expect(find.text(taken), findsNothing);
      expect(find.text(use), findsNothing);
      await save(t);
      expect(find.text(notAz), findsNothing);
      expect(find.text(taken), findsOneWidget);
      expect(a.saves, isEmpty);
      await drain(t);
    });
  });

  group('after the save', () {
    /// The check failed; the server put the appointment on [kept].
    Api failing(String? kept, {String? overlapFirst}) {
      var n = 0;
      return Api(
          search: (q) => q == '501234567' ? (500, err('INTERNAL')) : null,
          reply: (body) => overlapFirst != null && n++ == 0
              ? (409, {...err('APPOINTMENT_OVERLAP'), 'details': {'conflicts': <Object>[]}})
              : savedAs(kept));
    }

    testWidgets('AC27: POST', (t) async {
      await card(t, '501234567', failing('Aysel'));
      await save(t);
      expect(find.byType(AppointmentFormSheet), findsNothing);
      expect(find.text(movedTo).hitTestable(), findsOneWidget);
      await drain(t);
    });

    testWidgets('AC27: PATCH', (t) async {
      await form.pumpEdit(t, failing('Aysel').fake);
      await form.newClient(t, 'Leyla K.', phone: '501234567');
      await save(t);
      expect(find.text(movedTo), findsOneWidget);
      await drain(t);
    });

    testWidgets('AC27: with allowOverlap', (t) async {
      final a = await card(t, '501234567', failing('Aysel', overlapFirst: ''));
      await save(t);
      await form.tap(t, find.text('Yenə də saxla'));
      expect(a.saves.last['allowOverlap'], isTrue);
      expect(a.queries, hasLength(1));
      expect(find.text(movedTo), findsOneWidget);
      await drain(t);
    });

    testWidgets('AC28: the same name, or no client → no message', (t) async {
      for (final kept in ['Leyla  k.', null]) {
        await card(t, '501234567', failing(kept));
        await save(t);
        expect(find.byType(AppointmentFormSheet), findsNothing);
        expect(find.byType(SnackBar), findsNothing);
        await drain(t);
      }
    });

    testWidgets('AC29: no number → no message', (t) async {
      final a = await open(t, failing('Aysel'));
      await form.newClient(t, 'Leyla K.');
      await save(t);
      expect(a.saves, hasLength(1));
      expect(find.byType(SnackBar), findsNothing);
      await drain(t);
    });

    test('rule 25: the same name', () {
      expect(isSameClientName('  aysel   m. ', 'Aysel M.'), isTrue);
      expect(isSameClientName('O\u2019Neil\u00A0A', "o'neil a"), isTrue);
      expect(isSameClientName('Aysel', 'Aysel M.'), isFalse);
    });
  });

  group('the number from the search', () {
    Future<Api> fromSearch(WidgetTester t, String q) async {
      final a = await open(t, Api(clients: const []));
      await t.enterText(search, q);
      await t.pump();
      a.fake.requests.clear();
      await t.ensureVisible(row(q));
      await t.tap(row(q));
      await t.pump();
      return a;
    }

    for (final q in [
      '+7 912 345 67 89',
      '+90 532 123 45 67',
      '5012345678',
      '+994 50 123',
    ]) {
      testWidgets('AC39: «$q» → never a wrong number', (t) async {
        final a = await fromSearch(t, q);
        expect((text(t, nameField), text(t, phoneField)), ('', ''));
        expect(find.text(notAz), findsOneWidget);
        await settle(t, 6);
        expect(a.queries, isEmpty);
        await drain(t);
      });
    }

    for (final (q, phone) in [
      ('501234567', '50 123-45-67'),
      ('050 123-45-67', '50 123-45-67'),
      ('994501234567', '50 123-45-67'),
      ('+994 (50) 123 45 67', '50 123-45-67'),
      ('00994501234567', '50 123-45-67'),
      ('994501234', '99 450-12-34'), // AC42
    ]) {
      testWidgets('AC40, AC42: «$q» → $phone, checked at once', (t) async {
        final a = await fromSearch(t, q);
        expect((text(t, nameField), text(t, phoneField)), ('', phone));
        expect(find.text(notAz), findsNothing);
        await settle(t, 1);
        expect(a.queries, [phone.replaceAll(RegExp(r'\D'), '')]);
        await settle(t, 6);
        expect(a.queries, hasLength(1));
        await drain(t);
      });
    }

    testWidgets('TECH-161: a searched number with dashes → the phone field, '
        'saved as +994', (t) async {
      final a = await fromSearch(t, '050 123\u201345\u201367');
      expect((text(t, nameField), text(t, phoneField)), ('', '50 123-45-67'));
      expect(find.text(notAz), findsNothing);
      await t.enterText(nameField, 'Leyla K.');
      await settle(t, 6);
      await save(t);
      expect(a.saves.single['client'],
          {'name': 'Leyla K.', 'phoneNumber': '+994501234567'});
      await drain(t);
    });

    for (final (q, name, phone) in [
      ('50 123', '', '50 123'),
      ('Kamran 2', 'Kamran 2', ''),
      ('12', '12', ''),
    ]) {
      testWidgets('AC41: «$q»', (t) async {
        await fromSearch(t, q);
        expect((text(t, nameField), text(t, phoneField)), (name, phone));
        expect(find.text(notAz), findsNothing);
        await drain(t);
      });
    }

    testWidgets('AC43: foreign, nobody found, «Saxla»', (t) async {
      final a = await open(t);
      await type(t, '+7 912 345 67 89');
      await save(t);
      expect((text(t, nameField), text(t, phoneField)), ('', ''));
      expect(find.text(notAz), findsOneWidget);
      expect(find.text(nameError), findsOneWidget);
      expect(find.text(check), findsNothing);
      expect(a.saves, isEmpty);
      // AC49: the hint does not stop the save.
      await t.enterText(nameField, 'Ivan');
      await settle(t, 2);
      expect(find.text(notAz), findsOneWidget);
      await save(t);
      expect(a.saves.single['client'], {'name': 'Ivan'});
      await drain(t);
    });

    testWidgets('AC49, AC51: an unfinished number replaces the hint on «Saxla»',
        (t) async {
      final a = await card(t, '050123456');
      await settle(t, 6);
      expect(a.queries, isEmpty);
      await insertAt(t, phoneField, '+7 912 345 67 89');
      expect(find.text(notAz), findsOneWidget);
      await save(t);
      expect(find.text(notAz), findsNothing);
      expect(find.text(incomplete), findsOneWidget);
      expect(a.saves, isEmpty);
      await drain(t);
    });

    testWidgets('AC52: a foreign contact', (t) async {
      await open(t, null, [
        Contact(fullName: 'Mehmet', selectedPhoneNumber: '+90 532 123 45 67')
      ]);
      await form.tap(t, find.text('Kontaktlardan seç'));
      expect((text(t, nameField), text(t, phoneField)), ('Mehmet', ''));
      expect(find.text(notAz), findsOneWidget);
      await drain(t);
    });
  });

  group('CLIENT_NOT_FOUND', () {
    Api missing() {
      var n = 0;
      return Api(reply: (_) => n++ == 0 ? (404, err('CLIENT_NOT_FOUND')) : null);
    }

    testWidgets('AC53: the field starts anew', (t) async {
      final a = await open(t, missing());
      await type(t, 'Ays');
      await form.tap(t, find.text('Aysel'));
      await save(t);
      expect(text(t, search), '');
      expect(find.textContaining('Yeni müştəri'), findsNothing);
      expect(find.text(gone), findsOneWidget);
      await save(t);
      expect(a.saves, hasLength(1));
      expect(find.text(gone), findsOneWidget);
      expect(find.text('Müştəri seçin'), findsNothing);
      a.fake.requests.clear();
      await type(t, 'Kam');
      expect(find.text(gone), findsNothing);
      expect(a.queries, contains('Kam'));
      expect(saveOn(t), isTrue);
      await drain(t);
    });

    testWidgets('AC54: an appointment without a client can stay so', (t) async {
      final a = missing();
      await form.pumpForm(t, a.fake, appointment: orphan());
      await type(t, 'Ays');
      await form.tap(t, find.text('Aysel'));
      await save(t);
      expect(find.text(gone), findsOneWidget);
      await t.enterText(notes(), 'x');
      await settle(t, 2);
      await save(t);
      expect(a.saves.last, {'notes': 'x'});
      await drain(t);
    });

    testWidgets('AC55: chosen by «$use»', (t) async {
      final a = await card(t, '501234567', missing());
      await settle(t, 6);
      await form.tap(t, find.text(use));
      await save(t);
      expect(a.saves, hasLength(1));
      expect(text(t, search), '');
      expect(find.text(gone), findsOneWidget);
      expect(find.text('Leyla K.'), findsNothing);
      expect(find.text(taken), findsNothing);
      await drain(t);
    });
  });

  testWidgets('AC36: read once; the reader goes to the name, then to the client',
      (t) async {
    final semantics = t.ensureSemantics();
    final focused = <int>[];
    t.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(
        SystemChannels.accessibility, (m) async {
      if (m is Map && m['type'] == 'focus') focused.add(m['nodeId'] as int);
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger
        .setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, null));
    await open(t);
    await type(t, 'Kamran 2');
    await save(t);
    final name = t.getSemantics(
        find.descendant(of: nameField, matching: find.byType(EditableText)));
    expect(name, containsSemantics(isTextField: true, value: 'Kamran 2'));
    expect(focused, [name.id]);
    expect(t.getSemantics(find.text(check)),
        containsSemantics(label: check, isLiveRegion: true));
    expect(t.testTextInput.isVisible, isFalse);

    await insertAt(t, phoneField, '501234567');
    await settle(t, 6);
    expect(t.getSemantics(find.text(taken)),
        containsSemantics(label: taken, isLiveRegion: true));
    final button = find.bySemanticsLabel('$use: Aysel');
    expect(t.getSemantics(button),
        containsSemantics(isButton: true, hasTapAction: true));
    t.semantics.tap(find.semantics.byLabel('$use: Aysel'));
    await settle(t, 3);
    expect(focused, hasLength(2));
    final node = t.getSemantics(find.text('Aysel'));
    expect(focused.last, node.id);
    expect(node.label, contains('Aysel'));
    semantics.dispose();
    await drain(t);
  });

  test('AC33: the debug log has the path only', () async {
    final lines = <String>[];
    final print = debugPrint;
    debugPrint = (s, {wrapWidth}) => lines.add('$s');
    addTearDown(() => debugPrint = print);
    final dio = Dio(BaseOptions(baseUrl: 'http://mock'))
      ..httpClientAdapter = Api().fake
      ..interceptors.add(SafeLogInterceptor());
    final found = await ClientsRepository(dio).findByPhone('501234567');
    expect(found?.id, 'c9');
    expect(lines, ['[api] GET /v1/clients → 200']);
    expect('$found', isNot(contains('Aysel')));
  });

  for (final lang in ['az', 'ru', 'en']) {
    for (final dark in [true, false]) {
      testWidgets('AC37: 320, ×2, $lang, dark: $dark: nothing is cut', (t) async {
        useTextScale(t, 2);
        final l = lookupAppLocalizations(Locale(lang));
        final long = 'Aysel ${'Məmmədova ' * 6}'.substring(0, 59).padRight(60, 'x');
        final a = Api(clients: [
          {...aysel, 'name': long}
        ]);
        await form.pumpForm(t, a.fake,
            locale: Locale(lang), dark: dark, size: const Size(320, 568));
        void whole(String s) {
          final p = t.renderObject<RenderParagraph>(
              find.descendant(of: find.text(s), matching: find.byType(RichText)));
          expect(p.didExceedMaxLines, isFalse, reason: s);
          expect(p.size.height,
              greaterThanOrEqualTo(p.getMaxIntrinsicHeight(p.size.width)),
              reason: s);
        }

        await type(t, long);
        whole(l.appt_new_client_q(long));
        await form.tap(t, find.text(l.save));
        whole(l.err_appt_client_pick);
        await form.tap(t, find.text(l.appt_new_client_q(long)));
        await insertAt(t, phoneField, '501234567');
        await settle(t, 6);
        whole(l.err_client_phone_exists_name(long));
        whole(l.appt_use_client);
        expect(t.takeException(), isNull);
        await drain(t);
      });
    }
  }
}
