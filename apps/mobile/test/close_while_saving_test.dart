// CAND4-1: while a form saves, ✕, a tap outside and Back do nothing and no
// question opens over it. After the answer it closes; after an error it stays
// and can be closed again.
import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/core/api/api_models.dart' as models;
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/features/clients/presentation/client_edit_sheet.dart';
import 'package:sheasy/features/online_booking/data/online_booking_repository.dart';
import 'package:sheasy/features/online_booking/domain/online_booking_providers.dart';
import 'package:sheasy/features/online_booking/presentation/online_booking_screen.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';
import 'package:sheasy/features/schedule/data/days_off_repository.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/presentation/common_break_sheet.dart';
import 'package:sheasy/features/schedule/presentation/date_range_picker.dart';
import 'package:sheasy/features/schedule/presentation/day_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/day_off_editor_sheet.dart';

import 'core/api/fake_backend.dart';
import 'core/widgets/unsaved_close.dart';
import 'features/appointment_form/appointment_form_test.dart' as form;
import 'features/auth/auth_harness.dart';
import 'features/calendar/appointments_harness.dart' show appt;
import 'features/clients/clients_test.dart' as clients;
import 'features/online_booking/online_booking_harness.dart';
import 'features/schedule/schedule_harness.dart';
import 'features/services/services_screen_test.dart' as services;

const _question = 'Dəyişikliklər saxlanılmasın?';

class _BrokenSlugRepo extends OnlineBookingRepository {
  _BrokenSlugRepo(super.dio);
  @override
  Future<void> updateSlug(String slug) async => throw StateError('x');
}

class _BrokenDeleteRepo extends DaysOffRepository {
  _BrokenDeleteRepo(super.dio);
  @override
  Future<void> delete(String id) async => throw StateError('x');
}

typedef _Open = Future<FakeBackend> Function(WidgetTester);

Future<FakeBackend> _schedule(WidgetTester t, String row,
    {bool conflicts = false}) async {
  final api = ScheduleApi(
      daysOff: [dayOff('d2', '2026-12-30', '2026-12-31')],
      specialDays: [specialDay('2026-12-24')],
      conflicts: conflictsBody([if (conflicts) conflict('a1')]));
  await pumpSchedule(t, api);
  await t.ensureVisible(find.text(row));
  await tapText(t, row);
  return api.fake;
}

/// name → (the form, open it and change something).
final _forms = <String, (Finder, _Open)>{
  'day': (
    find.byType(DayEditorSheet),
    (t) async {
      final fake = await _schedule(t, 'Bazar ertəsi', conflicts: true);
      await t.tap(find.byType(Switch));
      await settle(t, 3);
      return fake;
    }
  ),
  'date': (
    find.byType(DayEditorSheet),
    (t) async {
      final fake = await _schedule(t, '24 dekabr, cümə axşamı', conflicts: true);
      await t.tap(find.byType(Switch));
      await settle(t, 3);
      return fake;
    }
  ),
  'day off': (
    find.byType(DayOffEditorSheet),
    (t) async {
      final fake = await _schedule(t, 'İstirahət günü əlavə et');
      await t.tap(gridDay(30));
      await settle(t, 3);
      return fake;
    }
  ),
  'common break': (
    find.byType(CommonBreakSheet),
    (t) async {
      final fake = await _schedule(t, 'Ümumi fasilə');
      await tapText(t, 'Başlama');
      await t.drag(find.byType(CupertinoPicker).first, const Offset(0, 40));
      await settle(t, 8);
      return fake;
    }
  ),
  'slug': (
    find.text('Linki dəyiş'),
    (t) async {
      final fake = bookingBackend(meInitial: readyMe);
      await pumpBookingScreen(t, fake);
      await t.tap(find.byKey(const Key('slug_edit_btn')));
      await settle(t);
      await t.enterText(find.byType(TextField), 'yeni-link');
      await settle(t);
      return fake;
    }
  ),
  'service': (
    find.text('Yeni xidmət'),
    (t) async {
      final api = services.ServicesApi([]);
      await services.pumpServices(t, api);
      await tapText(t, 'İlk xidməti əlavə edin');
      await services.fill(t, name: 'Masaj', price: '30');
      return api.fake;
    }
  ),
  'client': (
    find.byType(ClientEditSheet),
    (t) async {
      final api = clients.ClientsApi([clients.leyla]);
      await clients.pumpDetail(t, api);
      await t.tap(find.byTooltip('Redaktə et'));
      await settle(t, 6);
      await t.enterText(find.byType(TextField).at(0), 'Leyla M.');
      await settle(t, 2);
      return api.fake;
    }
  ),
  'appointment': (
    find.byType(AppointmentFormSheet),
    (t) async {
      final fake = form.api();
      await form.pumpForm(t, fake,
          appointment: Appointment.fromApi(models.Appointment.fromJson(appt(
              id: 'a1',
              startsAt: '2026-12-03T08:00:00Z',
              endsAt: '2026-12-03T08:45:00Z',
              priceAmount: '30.00'))));
      await form.enterPrice(t, '20');
      return fake;
    }
  ),
  'profile': (
    find.byType(ProfileEditScreen),
    (t) async {
      final fake = bookingBackend(meInitial: readyMe);
      await pumpBookingScreen(t, fake);
      unawaited(Navigator.of(t.element(find.byType(OnlineBookingScreen))).push(
          MaterialPageRoute<void>(builder: (_) => const ProfileEditScreen())));
      await settle(t);
      await t.enterText(find.byType(TextField).first, 'Yeni ad');
      await settle(t, 2);
      return fake;
    }
  ),
};

/// ✕, a tap outside and Back; the profile is a screen: its arrow and Back.
Future<void> _tryToClose(WidgetTester t, String name) async {
  if (name == 'profile') {
    await t.tap(find.byType(BackButton).last);
    await settle(t, 6);
    expect(find.text(_question), findsNothing, reason: 'arrow');
    await t.binding.handlePopRoute();
    await settle(t, 6);
    expect(find.text(_question), findsNothing, reason: 'Back');
    return;
  }
  for (final (way, close) in sheetCloseWays) {
    // The appointment's client card has a «Bağla» of its own.
    name == 'appointment' && way == '✕'
        ? await t.tap(find.byTooltip('Bağla').first)
        : await close(t);
    await settle(t, 6);
    expect(find.text(_question), findsNothing, reason: way);
  }
}

void main() {
  for (final MapEntry(key: name, value: (form, open)) in _forms.entries) {
    Future<Completer<(int, Object)?>> save(WidgetTester t) async {
      final fake = await open(t);
      final answer = fake.write = Completer();
      final button = find.widgetWithText(FilledButton, 'Saxla').last;
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pump(const Duration(milliseconds: 100));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await _tryToClose(t, name);
      expect(form, findsOneWidget);
      return answer;
    }

    testWidgets('$name: closing is ignored while saving; saved → closes', (t) async {
      final answer = await save(t);
      answer.complete(null);
      await settle(t, 12);
      expect(form, findsNothing);
      expect(find.text(_question), findsNothing);
      expect(find.textContaining('Xəta baş verdi'), findsNothing);
      if (name == 'day' || name == 'date') {
        expect(find.text('Qrafikdən kənar qeydlər'), findsOneWidget);
      }
      await drain(t);
    });

    for (final (what, reply) in [
      ('500', (500, err('INTERNAL'))),
      // Not an ApiError. The slug and date answers have no body to read.
      if (!{'slug', 'day', 'date', 'common break'}.contains(name))
        ('a malformed answer', (200, <String, Object>{})),
    ]) {
      testWidgets('$name: $what → the error, Back asks again', (t) async {
        final answer = await save(t);
        answer.complete(reply);
        await settle(t, 12);
        expect(form, findsOneWidget);
        expect(find.textContaining('Xəta baş verdi'), findsOneWidget);
        await t.binding.handlePopRoute();
        await settle(t, 6);
        expect(find.text(_question), findsOneWidget);
        await drain(t);
      });
    }
  }

  testWidgets('slug: the field is read-only while saving (CAND4-3)', (t) async {
    final fake = await _forms['slug']!.$2(t);
    final answer = fake.write = Completer();
    TextField field() => t.widget(find.byType(TextField));
    await t.tap(find.widgetWithText(FilledButton, 'Saxla').last);
    await t.pump(const Duration(milliseconds: 100));
    expect(field().readOnly, isTrue);
    answer.complete((500, err('INTERNAL')));
    await settle(t);
    expect(field().readOnly, isFalse);
    expect(field().controller!.text, 'yeni-link');
    await drain(t);
  });

  testWidgets('slug: a failure that is not an ApiError unlocks the sheet', (t) async {
    await pumpAuth(t, bookingBackend(meInitial: readyMe),
        home: const OnlineBookingScreen(),
        overrides: [
          onlineBookingRepositoryProvider
              .overrideWith((ref) => _BrokenSlugRepo(ref.watch(apiClientProvider))),
        ]);
    await t.tap(find.byKey(const Key('slug_edit_btn')));
    await settle(t);
    await t.enterText(find.byType(TextField), 'yeni-link');
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Saxla').last);
    await settle(t);
    expect(find.textContaining('Xəta baş verdi'), findsOneWidget);
    expect(saveEnabled(t), isTrue);
    await t.binding.handlePopRoute();
    await settle(t, 6);
    expect(find.text(_question), findsOneWidget);
    await drain(t);
  });

  testWidgets('slug: ✕ is where the other sheets have it (TECH-69)', (t) async {
    Offset cross() =>
        t.getCenter(find.byTooltip('Bağla').last) -
        t.getTopRight(find.byType(BottomSheet));
    await _forms['service']!.$2(t);
    final expected = cross();
    await drain(t);
    await _forms['slug']!.$2(t);
    expect(cross(), expected);
    await drain(t);
  });

  testWidgets('day off: the month arrows are off while saving (TECH-69)', (t) async {
    final fake = await _forms['day off']!.$2(t);
    VoidCallback? next() => t
        .widget<IconButton>(find.ancestor(
            of: find.byIcon(LucideIcons.chevronRight),
            matching: find.descendant(
                of: find.byType(DateRangePicker), matching: find.byType(IconButton))))
        .onPressed;
    expect(next(), isNotNull);
    final answer = fake.write = Completer();
    await t.tap(find.widgetWithText(FilledButton, 'Saxla').last);
    await t.pump(const Duration(milliseconds: 100));
    expect(next(), isNull);
    answer.complete((500, err('INTERNAL')));
    await settle(t);
    expect(next(), isNotNull);
    await drain(t);
  });

  for (final (what, reply, gets) in [
    ('a malformed answer', (201, <String, Object>{}), 1),
    ('500', (500, err('INTERNAL')), 0),
  ]) {
    testWidgets('day off: $what → the list is asked for $gets more times (TECH-69)',
        (t) async {
      final fake = await _forms['day off']!.$2(t);
      int lists() => fake.requests
          .where((r) => r.method == 'GET' && r.uri.path == '/v1/me/days-off')
          .length;
      final before = lists();
      fake.write = Completer()..complete(reply);
      await t.tap(find.widgetWithText(FilledButton, 'Saxla').last);
      await settle(t);
      expect(find.textContaining('Xəta baş verdi'), findsOneWidget);
      expect(lists(), before + gets);
      await drain(t);
    });
  }

  for (final (what, reply, gets) in [
    ('not an ApiError', null, 1),
    ('500', (500, err('INTERNAL')), 0),
  ]) {
    testWidgets('day off, delete: $what → the list is asked for $gets more times',
        (t) async {
      final api = ScheduleApi(daysOff: [dayOff('d2', '2026-12-30', '2026-12-31')])
        ..deleteError = reply;
      await pumpSchedule(t, api, overrides: [
        if (reply == null)
          daysOffRepositoryProvider
              .overrideWith((ref) => _BrokenDeleteRepo(ref.watch(apiClientProvider))),
      ]);
      final before = api.requests('GET', '/v1/me/days-off').length;
      await tapText(t, '30 – 31 dekabr');
      await tapText(t, 'Sil');
      await t.tap(find.descendant(of: find.byType(Dialog), matching: find.text('Sil')));
      await settle(t);
      expect(find.textContaining('Xəta baş verdi'), findsOneWidget);
      expect(api.requests('GET', '/v1/me/days-off'), hasLength(before + gets));
      await drain(t);
    });
  }

  testWidgets('day off, delete with nothing changed: Back does not close it',
      (t) async {
    final fake = await _schedule(t, '30 – 31 dekabr');
    final answer = fake.write = Completer();
    await tapText(t, 'Sil');
    await t.tap(find.descendant(of: find.byType(Dialog), matching: find.text('Sil')));
    await settle(t, 6);
    await t.binding.handlePopRoute();
    await settle(t, 6);
    expect(find.byType(DayOffEditorSheet), findsOneWidget);
    answer.complete(null);
    await settle(t, 12);
    expect(find.byType(DayOffEditorSheet), findsNothing);
    expect(find.text('30 – 31 dekabr'), findsNothing);
    await drain(t);
  });
}
