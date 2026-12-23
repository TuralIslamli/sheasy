// CAND4-2 (D-189): the form stays locked from «Saxla» until the overlap
// question is answered, and from «Yenə də saxla» until the server answers.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_native_contact_picker/model/contact.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart' as models;
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/time_wheel.dart';
import 'package:sheasy/features/appointment_form/presentation/client_picker.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/schedule/presentation/date_range_picker.dart';
import 'package:sheasy/features/services/presentation/widgets/duration_picker.dart';

import '../../core/api/fake_backend.dart';
import '../../core/widgets/unsaved_close.dart';
import '../auth/auth_harness.dart';
import '../calendar/appointments_harness.dart' show appt;
import 'appointment_form_test.dart' as form;

const _question = 'Dəyişikliklər saxlanılmasın?';
const _overlap = 'Bu vaxtda artıq qeyd var. Yenə də saxlansın?';

/// While busy it shows a spinner instead of «Saxla».
final _saveButton = find
    .descendant(
        of: find.byType(AppointmentFormSheet), matching: find.byType(FilledButton))
    .last;

void main() {
  for (final (name, method) in [('new', 'POST'), ('edit', 'PATCH')]) {
    /// Saves into an overlap; [other] holds the load of the other appointment.
    Future<(FakeBackend, Completer<(int, Object)?>)> gap(WidgetTester t,
        {Future<void> Function()? before}) async {
      final inner = form.api();
      final other = Completer<(int, Object)?>();
      final fake = FakeBackend((o) async {
        if (o.method == 'GET' && o.uri.path == '/v1/appointments/other') {
          return await other.future ?? await inner.handler(o);
        }
        if (o.method == method && (o.data as Map)['allowOverlap'] != true) {
          return (
            409,
            {
              ...err('APPOINTMENT_OVERLAP'),
              'details': {
                'conflicts': [
                  {
                    'id': 'other',
                    'startsAt': '2026-12-02T06:00:00Z',
                    'endsAt': '2026-12-02T06:45:00Z'
                  }
                ]
              },
            }
          );
        }
        return inner.handler(o);
      });
      if (method == 'POST') {
        await form.pumpForm(t, fake);
        await form.pickLeyla(t);
        await form.tap(t, find.text('Manikür'));
      } else {
        await form.pumpForm(t, fake,
            appointment: Appointment.fromApi(models.Appointment.fromJson(appt(
                id: 'a1',
                startsAt: '2026-12-03T08:00:00Z',
                endsAt: '2026-12-03T08:45:00Z',
                priceAmount: '30.00'))));
      }
      await form.enterPrice(t, '20');
      await before?.call();
      await form.tap(t, find.text('Saxla'));
      expect(find.text(_overlap), findsNothing);
      return (fake, other);
    }

    Future<void> closeEveryWay(WidgetTester t) async {
      for (final (way, close) in sheetCloseWays) {
        // The client card has a «Bağla» of its own.
        way == '✕'
            ? await t.tap(find.byTooltip('Bağla').first)
            : await close(t);
        await settle(t, 6);
        expect(find.text(_question), findsNothing, reason: way);
        expect(find.byType(AppointmentFormSheet), findsOneWidget, reason: way);
      }
    }

    int allowed(FakeBackend f) =>
        form.sent(f, method).where((b) => b['allowOverlap'] == true).length;

    testWidgets('$name: «Saxla» again before the question → one question, one '
        'request with allowOverlap', (t) async {
      final (fake, other) = await gap(t);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await t.tap(_saveButton, warnIfMissed: false);
      await settle(t, 6);
      expect(form.sent(fake, method), hasLength(1));
      other.complete(null);
      await settle(t);
      expect(find.text(_overlap), findsOneWidget);

      final answer = fake.write = Completer();
      await t.tap(find.text('Yenə də saxla'));
      await settle(t, 6);
      expect(find.text(_overlap), findsNothing);
      // Still locked until the server answers.
      await closeEveryWay(t);
      await t.tap(_saveButton, warnIfMissed: false);
      await settle(t, 6);
      answer.complete(null);
      await settle(t);
      expect(allowed(fake), 1);
      expect(form.sent(fake, method), hasLength(2));
      expect(find.byType(AppointmentFormSheet), findsNothing);
      expect(find.text(_overlap), findsNothing);
      await drain(t);
    });

    testWidgets('$name: closing before the question is ignored; «Geri» in it '
        'unlocks the form', (t) async {
      final (fake, other) = await gap(t);
      await closeEveryWay(t);
      other.complete(null);
      await settle(t);
      expect(find.text(_overlap), findsOneWidget);
      await form.tap(t, find.text('Geri'));
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('20'), findsOneWidget); // the typed price
      expect(allowed(fake), 0);
      await t.binding.handlePopRoute();
      await settle(t, 6);
      expect(find.text(_question), findsOneWidget);
      await form.tap(t, find.text('Geri'));
      // «Saxla» works again.
      await form.tap(t, find.text('Saxla'));
      expect(find.text(_overlap), findsOneWidget);
      await drain(t);
    });

    // The question is asked anyway (release-1 UI-26), with the times only.
    for (final (what, reply) in <(String, (int, Object)?)>[
      ('500', (500, err('INTERNAL'))),
      ('no answer', null),
      ('a malformed answer', (200, <String, Object>{})),
    ]) {
      testWidgets('$name: the other appointment does not load ($what) → the '
          'question without the name', (t) async {
        final (fake, other) = await gap(t);
        await t.tap(_saveButton, warnIfMissed: false);
        await closeEveryWay(t);
        reply == null
            ? other.completeError(DioException.connectionError(
                requestOptions: RequestOptions(), reason: 'offline'))
            : other.complete(reply);
        await settle(t);
        expect(find.text(_overlap), findsOneWidget);
        expect(find.text('10:00 – 10:45'), findsOneWidget);
        expect(find.textContaining('Səbinə'), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        await form.tap(t, find.text('Geri'));
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text('20'), findsOneWidget);
        expect(form.sent(fake, method), hasLength(1));

        await form.tap(t, find.text('Saxla'));
        await settle(t);
        await form.tap(t, find.text('Yenə də saxla'));
        await settle(t);
        expect(allowed(fake), 1);
        expect(find.byType(AppointmentFormSheet), findsNothing);
        await drain(t);
      });
    }

    for (final (label, picker) in [('Vaxt', TimeWheel), ('Müddət', DurationPicker)]) {
      testWidgets('$name: an open «$label» picker closes on «Saxla»; the same '
          'values are sent after the question', (t) async {
        final (fake, other) = await gap(t, before: () async {
          await form.tap(t, find.text(label));
          expect(find.byType(picker), findsOneWidget);
        });
        expect(find.byType(picker), findsNothing);
        other.complete(null);
        await settle(t);
        await form.tap(t, find.text('Yenə də saxla'));
        final sent = form.sent(fake, method);
        expect(sent.last, {...sent.first, 'allowOverlap': true});
        await drain(t);
      });
    }

    testWidgets('$name: no field can be changed before the question', (t) async {
      final (fake, other) = await gap(t);
      for (final f in [
        find.text('Pedikür'),
        find.text('+ Başqa xidmət'),
        find.text('Tarix'),
        find.text('Vaxt'),
        find.text('Müddət'),
        find.byTooltip('Bağla').last, // «remove the client»
      ]) {
        await t.ensureVisible(f);
        await t.tap(f, warnIfMissed: false);
        await settle(t, 3);
        // Here: the next tap would close an open date sheet.
        expect(find.byType(DateRangePicker), findsNothing);
      }
      expect(find.byType(TimeWheel), findsNothing);
      expect(find.byType(DurationPicker), findsNothing);
      final fields = t.widgetList<TextField>(find.byType(TextField));
      expect(fields, isNotEmpty);
      expect(fields.every((f) => f.readOnly), isTrue);
      other.complete(null);
      await settle(t);
      await form.tap(t, find.text('Yenə də saxla'));
      final sent = form.sent(fake, method);
      expect(sent.last, {...sent.first, 'allowOverlap': true});
      await drain(t);
    });
  }

  for (final anyway in [true, false]) {
    testWidgets('edit with a new client (TECH-56): one question, the card is '
        'read-only until it is answered; anyway: $anyway', (t) async {
      final fake = form.api(overlapOnce: true);
      await form.pumpEdit(t, fake);
      await form.newClient(t, 'Kamran', phone: '551112233');
      final first = fake.write = Completer();
      await form.tap(t, find.text('Saxla'));

      Future<void> locked() async {
        final card = t.widgetList<TextField>(find.descendant(
            of: find.byType(ClientPicker), matching: find.byType(TextField)));
        expect(card, hasLength(2));
        expect(card.every((f) => f.readOnly), isTrue);
        await t.tap(find.text('Mövcuddan seç'), warnIfMissed: false);
        await settle(t, 3);
        expect(find.text('Kamran'), findsOneWidget);
      }

      await locked();
      fake.write = null;
      first.complete(null);
      await settle(t);
      expect(find.text(_overlap), findsOneWidget);
      expect(
          t.widget<TextButton>(find.widgetWithText(TextButton, 'Mövcuddan seç')).onPressed,
          isNull);

      const client = {'name': 'Kamran', 'phoneNumber': '+994551112233'};
      if (anyway) {
        final second = fake.write = Completer();
        await form.tap(t, find.text('Yenə də saxla'));
        await locked();
        second.complete(null);
        await settle(t);
        expect(form.sent(fake, 'PATCH'), [
          {'client': client},
          {'client': client, 'allowOverlap': true},
        ]);
        expect(find.text(_overlap), findsNothing);
        expect(find.byType(AppointmentFormSheet), findsNothing);
      } else {
        await form.tap(t, find.text('Geri'));
        expect(form.sent(fake, 'PATCH'), [
          {'client': client}
        ]);
        expect(find.text('Kamran'), findsOneWidget);
        expect(find.text('55 111-22-33'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
      }
      await drain(t);
    });
  }

  testWidgets('edit: a phone contact found late does not replace the new client '
      'being typed (TECH-56, D-201)', (t) async {
    final byPhone = Completer<void>();
    final inner = form.api();
    final fake = FakeBackend((o) async {
      if (o.uri.queryParameters['query'] != '501112233') return inner.handler(o);
      await byPhone.future;
      return (200, {'items': <Object>[]});
    });
    await form.pumpEdit(t, fake, overrides: [
      contactPickerProvider.overrideWithValue(() async =>
          Contact(fullName: 'Nigar', selectedPhoneNumber: '+994501112233')),
    ]);
    await form.tap(t, find.text('Kontaktlardan seç'));
    await form.newClient(t, 'Kamran');
    byPhone.complete();
    await settle(t);
    expect(find.text('Nigar'), findsNothing);
    await form.tap(t, find.text('Saxla'));
    expect(form.sent(fake, 'PATCH').single, {
      'client': {'name': 'Kamran'}
    });
    await drain(t);
  });

  for (final dark in [true, false]) {
    testWidgets('«Yenə də saxla» is a primary button, dark: $dark', (t) async {
      await form.pumpForm(t, form.api(overlapOnce: true), dark: dark);
      await form.pickLeyla(t);
      await form.tap(t, find.text('Manikür'));
      await form.tap(t, find.text('Saxla'));
      final label = find.text('Yenə də saxla');
      final tokens = t.element(label).tokens;
      expect(
          t.renderObject<RenderParagraph>(
                  find.descendant(of: label, matching: find.byType(RichText)))
              .text.style!.color,
          tokens.textOnAccent);
      expect(
          t.widget<Material>(find
                  .ancestor(of: label, matching: find.byType(Material)).first)
              .color,
          tokens.accentFill);
      await drain(t);
    });
  }

  testWidgets('a picked contact found while the form saves does not replace '
      'the client', (t) async {
    final byPhone = Completer<void>();
    final inner = form.api();
    final fake = FakeBackend((o) async {
      if (o.uri.path == '/v1/clients' && '${o.uri}'.contains('501112233')) {
        await byPhone.future;
        return (
          200,
          {
            'items': [
              {'id': 'c9', 'name': 'Aysel', 'phoneNumber': '+994501112233'}
            ]
          }
        );
      }
      return inner.handler(o);
    });
    await form.pumpForm(t, fake, overrides: [
      contactPickerProvider.overrideWithValue(() async =>
          Contact(fullName: 'Aysel', selectedPhoneNumber: '+994501112233')),
    ]);
    await form.tap(t, find.text('Kontaktlardan seç'));
    await form.pickLeyla(t);
    await form.tap(t, find.text('Manikür'));
    final answer = fake.write = Completer();
    await form.tap(t, find.text('Saxla'));
    byPhone.complete();
    await settle(t);
    expect(find.text('Leyla Məmmədova'), findsOneWidget);
    expect(find.text('Aysel'), findsNothing);
    answer.complete((500, err('INTERNAL')));
    await settle(t);
    expect(find.text('Leyla Məmmədova'), findsOneWidget);
    await drain(t);
  });

  group('a phone contact found late', () {
    late Completer<void> byPhone;

    /// The form with the lookup of the picked contact (Aysel) still running.
    Future<FakeBackend> openPicking(WidgetTester t) async {
      byPhone = Completer();
      final inner = form.api();
      final fake = FakeBackend((o) async {
        if (o.uri.queryParameters['query'] != '501112233') return inner.handler(o);
        await byPhone.future;
        return (
          200,
          {
            'items': [
              {'id': 'c9', 'name': 'Aysel', 'phoneNumber': '+994501112233'}
            ]
          }
        );
      });
      await form.pumpForm(t, fake, overrides: [
        contactPickerProvider.overrideWithValue(() async =>
            Contact(fullName: 'Aysel', selectedPhoneNumber: '+994501112233')),
      ]);
      await form.tap(t, find.text('Kontaktlardan seç'));
      return fake;
    }

    Future<void> answer(WidgetTester t) async {
      byPhone.complete();
      await settle(t);
    }

    testWidgets('nothing touched → it is the client', (t) async {
      await openPicking(t);
      await answer(t);
      expect(find.text('Aysel'), findsOneWidget);
      await drain(t);
    });

    testWidgets('another client chosen → that one stays and is saved', (t) async {
      final fake = await openPicking(t);
      await form.pickLeyla(t);
      await answer(t);
      expect(find.text('Leyla Məmmədova'), findsOneWidget);
      expect(find.text('Aysel'), findsNothing);
      await form.tap(t, find.text('Manikür'));
      await form.tap(t, find.text('Saxla'));
      expect(form.sent(fake, 'POST').single['clientId'], isNot('c9'));
      await drain(t);
    });

    testWidgets('typing in the search → the text stays, the button works again',
        (t) async {
      await openPicking(t);
      await t.enterText(find.byType(TextField).first, 'Ley');
      await answer(t);
      expect(find.text('Ley'), findsOneWidget);
      expect(find.text('Aysel'), findsNothing);
      await form.tap(t, find.text('Kontaktlardan seç'));
      expect(find.text('Aysel'), findsOneWidget);
      await drain(t);
    });

    testWidgets('a client chosen and removed → still empty', (t) async {
      await openPicking(t);
      await form.pickLeyla(t);
      await form.tap(t, find.descendant(
          of: find.byType(ClientPicker), matching: find.byType(IconButton)));
      await answer(t);
      expect(find.text('Aysel'), findsNothing);
      expect(find.text('Kontaktlardan seç'), findsOneWidget);
      await drain(t);
    });

    testWidgets('a new client being typed → the name stays', (t) async {
      await openPicking(t);
      await t.enterText(find.byType(TextField).first, 'Nigar');
      await settle(t, 6);
      await form.tap(t, find.text('Yeni müştəri: «Nigar»'));
      await answer(t);
      expect(find.text('Nigar'), findsOneWidget);
      expect(find.text('Aysel'), findsNothing);
      await drain(t);
    });
  });
}
