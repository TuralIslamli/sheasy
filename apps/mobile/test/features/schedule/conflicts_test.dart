import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/widgets/confirm_dialog.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/schedule/presentation/conflict_list_item.dart';
import 'package:sheasy/features/schedule/presentation/conflicts_banner.dart';
import 'package:sheasy/features/schedule/presentation/schedule_conflicts_sheet.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/api/fake_backend.dart';
import '../../core/widgets/visual_check.dart';
import '../auth/auth_harness.dart';
import '../calendar/appointments_harness.dart' show appt;
import 'schedule_harness.dart';

/// Adds a day off 31.12 and lands on the conflicts sheet.
Future<void> saveDayOff31(WidgetTester tester) async {
  await tester.ensureVisible(find.text('İstirahət günü əlavə et'));
  await tapText(tester, 'İstirahət günü əlavə et');
  await tester.tap(gridDay(31));
  await settle(tester, 3);
  await tapText(tester, 'Saxla');
}

void main() {
  group('after a day-off save', () {
    testWidgets('AC5: 3 conflicts → sheet with date, time, client, service, reason, call',
        (tester) async {
      final launched = <Uri>[];
      final api = ScheduleApi(
        conflicts: conflictsBody([
          conflict('a1'),
          conflict('a2',
              name: 'Aysel Hüseynova', phone: null, reason: 'outside_working_hours',
              service: 'Pedikür', date: '2026-12-16'),
          conflict('a3', name: 'Günay Rzayeva', phone: '+994551112233', date: '2026-12-22'),
        ]),
      );
      await pumpSchedule(tester, api, launched: launched);
      await saveDayOff31(tester);

      // The check asks for max(start, today) … end.
      expect(api.rangedConflictChecks.single.queryParameters,
          {'from': '2026-12-31', 'to': '2026-12-31'});
      expect(find.text('Qrafikdən kənar qeydlər'), findsOneWidget);
      expect(find.textContaining('3 qeyd yeni qrafikə düşmür'), findsOneWidget);
      expect(find.byType(ConflictListItem), findsNWidgets(3));
      expect(textContaining('15 dekabr'), findsOneWidget);
      expect(find.text('12:00 – 12:45 · Səbinə Quliyeva'), findsOneWidget);
      expect(find.text('Manikür'), findsNWidgets(2));
      expect(find.text('Pedikür'), findsOneWidget);
      expect(find.text('İstirahət günü'), findsNWidgets(2)); // reason chips
      expect(find.text('İş saatlarından kənar'), findsOneWidget);
      // «Zəng et» only for clients with a phone.
      expect(find.text('Zəng et'), findsNWidgets(2));
      await tester.tap(find.text('Zəng et').first);
      await settle(tester, 3);
      expect(launched.single.toString(), 'tel:+994502221409');
      // Nothing was cancelled: no status call, no write besides the day off.
      expect(api.fake.requests.where((r) => r.uri.path.endsWith('/status')), isEmpty);
      await drain(tester);
    });

    testWidgets('total = 0 → no sheet', (tester) async {
      final api = ScheduleApi();
      await pumpSchedule(tester, api);
      await saveDayOff31(tester);
      expect(api.rangedConflictChecks, hasLength(1));
      expect(find.text('Qrafikdən kənar qeydlər'), findsNothing);
      await drain(tester);
    });

    testWidgets('AC6: total 120, 100 items → 100 rows and «və daha 20 qeyd»',
        (tester) async {
      final api = ScheduleApi(
        conflicts: conflictsBody(
            [for (var i = 0; i < 100; i++) conflict('a$i', name: 'Klient $i')],
            total: 120),
      );
      await pumpSchedule(tester, api);
      await saveDayOff31(tester);
      expect(find.textContaining('120 qeyd yeni qrafikə düşmür'), findsOneWidget);
      expect(find.byType(ConflictListItem, skipOffstage: false), findsNWidgets(100));
      expect(find.text('və daha 20 qeyd', skipOffstage: false), findsOneWidget);
      await drain(tester);
    });

    testWidgets('«Bağla» closes the sheet', (tester) async {
      final api = ScheduleApi(conflicts: conflictsBody([conflict('a1')]));
      await pumpSchedule(tester, api);
      await saveDayOff31(tester);
      await tapText(tester, 'Bağla');
      expect(find.text('Qrafikdən kənar qeydlər'), findsNothing);
      await drain(tester);
    });
  });

  for (final left in [0, 1]) {
    testWidgets('TECH-84 A: a day off deleted → the banner shows $left', (tester) async {
      final api = ScheduleApi(daysOff: [dayOff('d1', '2026-12-15', '2026-12-15')]);
      api.conflictsFn = () => conflictsBody([
            if (api.daysOff.isNotEmpty) conflict('a1'),
            for (var i = 0; i < left; i++) conflict('b$i', date: '2026-12-16'),
          ]);
      await pumpSchedule(tester, api);
      expect(find.text('${1 + left} qeyd qrafikdən kənardadır'), findsOneWidget);
      await tester.ensureVisible(find.text('15 dekabr'));
      await tapText(tester, '15 dekabr');
      await tester.ensureVisible(find.text('Sil'));
      await tapText(tester, 'Sil');
      await tester.tap(find.descendant(
          of: find.byType(ConfirmDialog), matching: find.text('Sil')));
      await settle(tester, 10);
      expect(api.daysOff, isEmpty);
      expect(find.byType(ConflictsBanner),
          left == 0 ? findsNothing : findsOneWidget);
      if (left > 0) {
        expect(find.text('$left qeyd qrafikdən kənardadır'), findsOneWidget);
      }
      await drain(tester);
    });
  }

  testWidgets('163-AC9: the appointment did not open: one error on the screen',
      (tester) async {
    final l = lookupAppLocalizations(const Locale('az'));
    final api = ScheduleApi(conflicts: conflictsBody([conflict('a1')]));
    await pumpSchedule(tester, api);
    await saveDayOff31(tester);
    // It is not in its day any more, and the list cannot be read again.
    api.conflictsFn = () => {'total': 'x'};
    await tapText(tester, '12:00 – 12:45 · Səbinə Quliyeva');
    await settle(tester, 6);
    expect(find.text(l.cal_error_title), findsOneWidget);
    expect(find.text(l.retry), findsOneWidget);
    expect(find.text(l.error_generic), findsNothing);
    // With the list on the screen the line says why nothing opened.
    api.conflictsFn = null;
    await tapText(tester, l.retry);
    await settle(tester, 6);
    expect(find.byType(ConflictListItem), findsOneWidget);
    expect(find.text(l.error_generic), findsNothing); // of the tap before
    await tapText(tester, '12:00 – 12:45 · Səbinə Quliyeva');
    await settle(tester, 6);
    expect(find.byType(ConflictListItem), findsOneWidget);
    expect(find.text(l.error_generic), findsOneWidget);
    expect(find.text(l.retry), findsNothing);
    await drain(tester);
  });

  testWidgets('AC7: tap opens the appointment; after cancelling, 1 item less',
      (tester) async {
    final appts = [
      for (final (i, id) in ['a1', 'a2', 'a3'].indexed)
        appt(
            id: id,
            startsAt: '2026-12-15T0${6 + i}:00:00Z',
            endsAt: '2026-12-15T0${6 + i}:45:00Z',
            clientName: 'Klient $id'),
    ];
    final api = ScheduleApi(appointments: appts)
      ..conflictsFn = () => conflictsBody([
            for (final a in appts)
              if (a['status'] == 'scheduled')
                conflict(a['id']! as String, name: (a['client']! as Map)['name']! as String),
          ]);
    await pumpSchedule(tester, api);
    await saveDayOff31(tester);
    expect(find.byType(ConflictListItem), findsNWidgets(3));

    await tester.tap(find.textContaining('Klient a1'));
    await settle(tester, 10);
    expect(find.byType(AppointmentDetailSheet), findsOneWidget);

    await tester.tap(find.text('Ləğv et'));
    await settle(tester, 6);
    expectConfirmDialog(tester);
    await tester.tap(find.descendant(
        of: find.byType(ConfirmDialog), matching: find.text('Ləğv et')));
    await settle(tester, 8);
    expect(appts.first['status'], 'cancelled');

    // Back from the detail: the sheet fetches the conflicts again.
    await tester.tapAt(const Offset(195, 8));
    await settle(tester, 10);
    expect(find.byType(AppointmentDetailSheet), findsNothing);
    expect(find.byType(ConflictListItem), findsNWidgets(2));
    expect(find.textContaining('2 qeyd yeni qrafikə düşmür'), findsOneWidget);
    await drain(tester);
  });

  testWidgets('ACC-D1: the appointment cannot be opened → error visible in the sheet',
      (tester) async {
    // The conflict is listed, but its appointment is not in the day's range.
    final api = ScheduleApi(conflicts: conflictsBody([conflict('a1')]));
    await pumpSchedule(tester, api);
    await saveDayOff31(tester);
    await tester.tap(find.textContaining('Səbinə Quliyeva'));
    await settle(tester, 10);
    expect(find.byType(AppointmentDetailSheet), findsNothing);
    expect(find.text('Xəta baş verdi. Yenidən cəhd edin').hitTestable(),
        findsOneWidget);
    await drain(tester);
  });

  for (final closed in [false, true]) {
    testWidgets('175-AC36: the card is closed, then 500: the error is '
        '${closed ? 'at the bottom, this sheet is closed too' : 'in this sheet'}',
        (tester) async {
      final l = lookupAppLocalizations(const Locale('az'));
      final api = ScheduleApi(conflicts: conflictsBody([conflict('a1')]), appointments: [
        appt(id: 'a1', startsAt: '2026-12-15T08:00:00Z', endsAt: '2026-12-15T08:45:00Z'),
      ]);
      await pumpSchedule(tester, api);
      await saveDayOff31(tester);
      await tester.tap(find.textContaining('Səbinə Quliyeva'));
      await settle(tester, 10);
      final hold = api.fake.write = Completer();
      await tester.tap(find.text(l.appt_cancel));
      await settle(tester, 6);
      await tester.tap(find.descendant(
          of: find.byType(ConfirmDialog), matching: find.text(l.appt_cancel)));
      await settle(tester, 6);
      Navigator.of(tester.element(find.byType(AppointmentDetailSheet))).pop();
      await settle(tester, 6);
      if (closed) await tapText(tester, l.close);
      hold.complete((500, err('INTERNAL')));
      await settle(tester, 6);
      expect(find.byType(ScheduleConflictsSheet),
          closed ? findsNothing : findsOneWidget);
      expect(find.text(l.error_generic).hitTestable(), findsOneWidget);
      // There may be another message: the day off is saved.
      expect(
          find.descendant(
              of: find.byType(SnackBar), matching: find.text(l.error_generic)),
          closed ? findsOneWidget : findsNothing);
      expect(api.appointments.single['status'], 'scheduled');
      await drain(tester);
    });
  }

  // M-7: the row's appointment is gone and nothing else is left.
  testWidgets('M-7: not found, then total 0 → sheet closes with a snackbar',
      (tester) async {
    var gone = false;
    final api = ScheduleApi()
      ..conflictsFn = () => conflictsBody(gone ? [] : [conflict('a1')]);
    await pumpSchedule(tester, api);
    await saveDayOff31(tester);
    gone = true;
    await tester.tap(find.textContaining('Səbinə Quliyeva'));
    await settle(tester, 10);
    expect(find.text('Qrafikdən kənar qeydlər'), findsNothing);
    expect(find.text('Siyahı yeniləndi: qrafikdən kənar qeyd qalmayıb'), findsOneWidget);
    expect(find.byType(ConflictsBanner), findsNothing);
    await drain(tester);
  });

  testWidgets('M-7: the last one cancelled in its sheet → closes without a snackbar',
      (tester) async {
    final a = appt(
        id: 'a1', startsAt: '2026-12-15T06:00:00Z', endsAt: '2026-12-15T06:45:00Z');
    final api = ScheduleApi(appointments: [a])
      ..conflictsFn = () =>
          conflictsBody([if (a['status'] == 'scheduled') conflict('a1')]);
    await pumpSchedule(tester, api);
    await saveDayOff31(tester);
    await tester.tap(find.textContaining('Səbinə Quliyeva'));
    await settle(tester, 10);
    await tester.tap(find.text('Ləğv et'));
    await settle(tester, 6);
    await tester.tap(find.descendant(
        of: find.byType(ConfirmDialog), matching: find.text('Ləğv et')));
    await settle(tester, 8);
    await tester.tapAt(const Offset(195, 8));
    await settle(tester, 10);
    expect(find.text('Qrafikdən kənar qeydlər'), findsNothing);
    expect(find.text('Siyahı yeniləndi: qrafikdən kənar qeyd qalmayıb'), findsNothing);
    await drain(tester);
  });

  // M-6: a phone that cannot call says so inside the sheet.
  for (final (name, launch) in <(String, Future<bool> Function())>[
    ('false', () async => false),
    ('throws', () async => throw PlatformException(code: 'no_dialer')),
    ('true', () async => true),
  ]) {
    testWidgets('M-6: «Zəng et», launcher $name', (tester) async {
      final launched = <Uri>[];
      var calls = 0;
      final api = ScheduleApi(
          conflicts: conflictsBody([conflict('a1', phone: '+994501234567')]));
      await pumpSchedule(tester, api, launch: (u) {
        launched.add(u);
        // A second try succeeds, so the old error must go.
        return ++calls == 1 ? launch() : Future.value(true);
      });
      await saveDayOff31(tester);
      await tapText(tester, 'Zəng et');
      expect(launched.single.toString(), 'tel:+994501234567');
      expect(find.text('Xəta baş verdi. Yenidən cəhd edin').hitTestable(),
          name == 'true' ? findsNothing : findsOneWidget);
      expect(find.text('Qrafikdən kənar qeydlər'), findsOneWidget);
      await tapText(tester, 'Zəng et');
      expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsNothing);
      await drain(tester);
    });
  }

  group('banner on «İş qrafiki»', () {
    testWidgets('AC9: total > 0 → banner with the count; tap opens the sheet',
        (tester) async {
      final api = ScheduleApi(conflicts: conflictsBody([conflict('a1'), conflict('a2')]));
      await pumpSchedule(tester, api);
      expect(find.text('2 qeyd qrafikdən kənardadır'), findsOneWidget);
      // The default range: no query parameters.
      expect(api.requests('GET', '/v1/me/schedule-conflicts').first.queryParameters, isEmpty);
      await tapText(tester, '2 qeyd qrafikdən kənardadır');
      expect(find.text('Qrafikdən kənar qeydlər'), findsOneWidget);
      expect(find.byType(ConflictListItem), findsNWidgets(2));
      await drain(tester);
    });

    testWidgets('total = 0 → no banner', (tester) async {
      await pumpSchedule(tester, ScheduleApi());
      expect(find.textContaining('qrafikdən kənardadır'), findsNothing);
      await drain(tester);
    });

    testWidgets('a failed conflicts request hides the banner, screen stays usable',
        (tester) async {
      final api = ScheduleApi()..conflictsStatus = 500;
      await pumpSchedule(tester, api);
      expect(find.textContaining('qrafikdən kənardadır'), findsNothing);
      expect(find.text('Həftəlik iş saatları'), findsOneWidget);
      expect(find.text('Hələ xüsusi gün yoxdur'), findsOneWidget);
      await drain(tester);
    });
  });

  testWidgets('saving weekly hours with conflicts (total > 0) opens the sheet',
      (tester) async {
    final api = ScheduleApi();
    await pumpSchedule(tester, api);
    expect(find.byType(ConflictListItem), findsNothing);
    api.conflicts = conflictsBody([conflict('a1', reason: 'outside_working_hours')]);

    await tapText(tester, 'Bazar ertəsi');
    await tapText(tester, 'Saxla');

    expect(api.requests('PUT', '/v1/me/working-hours'), hasLength(1));
    expect(find.text('Qrafikdən kənar qeydlər'), findsOneWidget);
    expect(find.text('İş saatlarından kənar'), findsOneWidget);
    // Default range: the same request as the banner's.
    expect(api.rangedConflictChecks, isEmpty);
    await drain(tester);
  });

  group('RU / EN plural forms (AC11)', () {
    Future<AppLocalizations> load(String code) =>
        AppLocalizations.delegate.load(Locale(code));

    test('RU conflicts_banner: 1, 3 and 5', () async {
      final l = await load('ru');
      expect(l.conflicts_banner(1), '1 запись вне графика');
      expect(l.conflicts_banner(3), '3 записи вне графика');
      expect(l.conflicts_banner(5), '5 записей вне графика');
    });

    test('RU conflicts text: 1, 2, 5 and 21', () async {
      final l = await load('ru');
      const many = ' в новый график. Они не отменены — свяжитесь с клиентами';
      expect(
          [for (final n in [1, 2, 5, 21]) conflictsBodyText(l, n)],
          [
            '1 запись не попадает в новый график. Она не отменена — свяжитесь с клиентом',
            '2 записи не попадают$many',
            '5 записей не попадают$many',
            '21 запись не попадает$many',
          ]);
    });

    test('AZ and EN conflicts text: 1 and 2', () async {
      final az = await load('az'), en = await load('en');
      expect(conflictsBodyText(az, 1),
          '1 qeyd yeni qrafikə düşmür. O ləğv edilməyib — müştəri ilə əlaqə saxlayın');
      expect(conflictsBodyText(az, 2),
          '2 qeyd yeni qrafikə düşmür. Onlar ləğv edilməyib — müştərilərlə əlaqə saxlayın');
      expect(conflictsBodyText(en, 1),
          '1 appointment falls outside your new schedule. It is not cancelled — contact the client');
      expect(conflictsBodyText(en, 2),
          '2 appointments fall outside your new schedule. They are not cancelled — contact the clients');
    });

    test('EN conflicts_banner: 1 and 3', () async {
      final l = await load('en');
      expect(l.conflicts_banner(1), '1 appointment outside your schedule');
      expect(l.conflicts_banner(3), '3 appointments outside your schedule');
    });

    test('AZ has one form', () async {
      final l = await load('az');
      expect(l.conflicts_banner(1), '1 qeyd qrafikdən kənardadır');
      expect(l.conflicts_more(20), 'və daha 20 qeyd');
    });
  });
}
