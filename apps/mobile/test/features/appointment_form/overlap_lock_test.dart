// CAND4-2 (D-189): the form stays locked from «Saxla» until the overlap
// question is answered, and from «Yenə də saxla» until the server answers.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart' as models;
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';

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
    Future<(FakeBackend, Completer<(int, Object)?>)> gap(WidgetTester t) async {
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

    for (final (what, reply, text) in <(String, (int, Object)?, String)>[
      ('500', (500, err('INTERNAL')), 'Xəta baş verdi. Yenidən cəhd edin'),
      ('no answer', null, 'İnternet bağlantısı yoxdur'),
      ('a malformed answer', (200, <String, Object>{}),
          'Xəta baş verdi. Yenidən cəhd edin'),
    ]) {
      testWidgets('$name: the other appointment does not load ($what) → the '
          'error, unlocked', (t) async {
        final (fake, other) = await gap(t);
        reply == null
            ? other.completeError(DioException.connectionError(
                requestOptions: RequestOptions(), reason: 'offline'))
            : other.complete(reply);
        await settle(t);
        expect(find.text(_overlap), findsNothing);
        expect(find.text(text), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(
            t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Saxla'))
                .onPressed,
            isNotNull);
        expect(allowed(fake), 0);
        await t.binding.handlePopRoute();
        await settle(t, 6);
        expect(find.text(_question), findsOneWidget);
        await drain(t);
      });
    }
  }
}
