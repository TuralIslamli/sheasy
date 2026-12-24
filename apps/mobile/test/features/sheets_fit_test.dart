// TECH-134 rule 3: every bottom sheet stays 56 from the top and 44 under
// the status bar, and nothing in it overflows, also with the keyboard.
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_models.dart' as api;
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/sheet_constraints.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/widgets/price_sheet.dart';
import 'package:sheasy/features/clients/presentation/client_edit_sheet.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/online_booking/presentation/widgets/slug_edit_sheet.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/presentation/conflicts_banner.dart';
import 'package:sheasy/features/schedule/presentation/schedule_screen.dart';
import 'package:sheasy/features/services/presentation/service_edit_sheet.dart';
import 'package:sheasy/features/settings/presentation/settings_screen.dart';

import '../core/api/fake_backend.dart';
import '../core/widgets/visual_check.dart';
import '../test_me.dart';
import 'appointment_form/appointment_form_test.dart' as form;
import 'auth/auth_harness.dart';
import 'calendar/appointments_harness.dart';
import 'schedule/schedule_harness.dart';

final _now = DateTime.utc(2026, 12, 6, 9);
final _text = 'Səbinə Quliyeva-Məmmədzadə ' * 2;

final _appt = appt(
    id: 'a1',
    startsAt: '2026-12-05T06:00:00Z',
    endsAt: '2026-12-05T07:00:00Z',
    clientName: _text.trim(),
    serviceName: 'Manikür və pedikür, gel-lak ilə',
    notes: 'Uzun qeyd. ' * 45);

/// A button that calls [open].
Widget _button(void Function(BuildContext) open) => Builder(
    builder: (c) => Scaffold(
        body: TextButton(onPressed: () => open(c), child: const Text('open'))));

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f.first);
  await settle(t, 3);
  await t.tap(f.first);
  await settle(t);
}

/// Name, the screen, what to tap to open the sheet.
final _sheets = <String, (Widget, List<Finder>)>{
  'new service': (_button((c) => showServiceEditSheet(c)), [find.text('open')]),
  'link': (
    _button((c) => showSlugEditSheet(c, currentSlug: 'leyla')),
    [find.text('open')]
  ),
  'client': (
    _button((c) => showClientEditSheet(
        c,
        api.Client.fromJson((form.clientPage([
          {'id': 'c1', 'name': _text.trim(), 'notes': 'Uzun qeyd. ' * 45}
        ])['items']! as List)
            .first as Map<String, dynamic>),
        onGone: () async {})),
    [find.text('open')]
  ),
  'price': (
    _button((c) => showPriceSheet(c,
        appointment: Appointment.fromApi(
            api.Appointment.fromJson(Map<String, dynamic>.from(_appt))),
        range: DateRange(DateTime(2026, 12, 5), DateTime(2026, 12, 5)),
        complete: true)),
    [find.text('open')]
  ),
  'new appointment': (
    _button((c) => showAppointmentForm(c, now: _now)),
    [find.text('open')]
  ),
  'date of an appointment': (
    _button((c) => showAppointmentForm(c, now: _now)),
    [find.text('open'), find.text('Tarix')]
  ),
  'unclosed, «⋯»': (
    Scaffold(body: HomeScreen(clock: _now)),
    [find.byIcon(LucideIcons.ellipsisVertical)]
  ),
  'weekday': (const ScheduleScreen(), [find.text('Bazar ertəsi')]),
  'break': (
    const ScheduleScreen(),
    [find.text('Bazar ertəsi'), find.text('Fasilə əlavə et')]
  ),
  'common break': (const ScheduleScreen(), [find.text('Ümumi fasilə')]),
  'special day': (const ScheduleScreen(), [find.textContaining('20 dekabr')]),
  'day off': (const ScheduleScreen(), [find.text('İstirahət günü əlavə et')]),
  'conflicts': (const ScheduleScreen(), [find.byType(ConflictsBanner)]),
  // Not scroll-controlled: Material keeps it within 9/16 of the screen.
  'language': (const Scaffold(body: SettingsScreen()), [find.text('Dil')]),
};

const _withField = ['new service', 'link', 'client', 'price', 'new appointment', 'day off'];

void main() {
  setUpAll(initBakuTime);

  test('every scroll-controlled sheet of the app has the limit', () {
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final code = f.readAsStringSync();
      int count(String s) => s.allMatches(code).length;
      final sheets = count('isScrollControlled: true');
      expect(count('constraints: sheetConstraints('), sheets, reason: f.path);
      expect(count('useSafeArea: true'), sheets, reason: f.path);
    }
  });

  testWidgets('rule 2: a tall sheet opened inside a SafeArea, and one opened '
      'over a sheet, leave 103 with the inset 59', (t) async {
    t.view
      ..physicalSize = const Size(393, 852)
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(top: 59)
      ..viewPadding = const FakeViewPadding(top: 59);
    addTearDown(t.view.reset);
    Widget opener(String text) => Builder(
        builder: (c) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
                context: c,
                isScrollControlled: true,
                useSafeArea: true,
                constraints: sheetConstraints(c),
                builder: (_) => ListView(children: [opener('second')])),
            child: Text(text)));
    await t.pumpWidget(MaterialApp(
        home: Scaffold(body: SafeArea(child: opener('first')))));
    for (final text in ['first', 'second']) {
      await t.tap(find.text(text));
      await t.pumpAndSettle();
      expect(t.getRect(find.byType(BottomSheet).last).top, 103, reason: text);
    }
    await t.tapAt(const Offset(200, 80));
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
  });

  for (final MapEntry(key: name, value: (screen, taps)) in _sheets.entries) {
    for (final (size, top) in [
      (const Size(320, 568), 20.0),
      (const Size(375, 667), 20.0),
      (const Size(393, 852), 59.0),
    ]) {
      for (final scale in [1.0, 1.35, 2.0]) {
        for (final keyboard in [0.0, if (_withField.contains(name)) 253.0]) {
          testWidgets(
              '$name, ${size.width.round()} × ${size.height.round()}, ×$scale, '
              'keyboard $keyboard', (t) async {
            final schedule = ScheduleApi(
                specialDays: [specialDay('2026-12-20')],
                conflicts: conflictsBody([
                  for (var i = 0; i < 12; i++) conflict('k$i', name: _text.trim())
                ]),
                appointments: [_appt]);
            useTextScale(t, scale);
            await loadInter(t);
            await pumpAuth(
                t,
                FakeBackend((o) async => switch (o.uri.path) {
                      '/v1/services' => (200, {'items': form.services}),
                      '/v1/clients' => (200, form.clientPage([form.leyla])),
                      _ => await schedule.fake.handler(o),
                    }),
                size: size,
                home: screen,
                overrides: [
                  bakuTodayProvider.overrideWithValue(testToday),
                  secureCacheProvider.overrideWithValue(NoCache()),
                  bookedMe,
                ]);
            t.view
              ..padding = FakeViewPadding(top: top)
              ..viewPadding = FakeViewPadding(top: top);
            await settle(t, 4);
            for (final f in taps) {
              await _tap(t, f);
            }
            if (keyboard > 0) {
              await _tap(t, find.descendant(
                  of: find.byType(BottomSheet), matching: find.byType(TextField)));
              t.view.viewInsets = FakeViewPadding(bottom: keyboard);
              await settle(t, 4);
            }
            expect(t.takeException(), isNull);
            final sheet = t.getRect(find.byType(BottomSheet).last);
            expect(sheet.top, greaterThanOrEqualTo(max(56, top + 44)));
            expect(sheet.bottom, size.height);
            await drain(t);
          });
        }
      }
    }
  }
}
