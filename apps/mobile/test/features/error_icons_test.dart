// TECH-163 table А: the icon of an error or note line grows with the text and
// stands at its first line, at every place of the app.
import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pinput/pinput.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart' show Client;
import 'package:sheasy/core/api/api_models.dart' as models;
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/work_hours_picker.dart';
import 'package:sheasy/features/auth/presentation/email_entry_screen.dart';
import 'package:sheasy/features/auth/presentation/widgets/email_maybe_changed_hint.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/calendar/presentation/widgets/price_sheet.dart';
import 'package:sheasy/features/clients/presentation/client_edit_sheet.dart';
import 'package:sheasy/features/onboarding/presentation/name_step.dart';
import 'package:sheasy/features/profile/domain/address.dart';
import 'package:sheasy/features/profile/presentation/address_section.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';
import 'package:sheasy/features/schedule/presentation/schedule_screen.dart';
import 'package:sheasy/features/schedule/presentation/break_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/common_break_sheet.dart';
import 'package:sheasy/features/schedule/presentation/day_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/day_off_editor_sheet.dart';
import 'package:sheasy/features/services/presentation/service_edit_sheet.dart';
import 'package:sheasy/features/settings/presentation/delete_account_screen.dart';
import 'package:sheasy/features/settings/presentation/email_change_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../core/api/fake_backend.dart';
import '../core/widgets/visual_check.dart';
import 'appointment_form/appointment_form_test.dart' as form;
import 'auth/auth_harness.dart';
import 'calendar/appointments_harness.dart';
import 'schedule/schedule_harness.dart';
import 'schedule/special_day_harness.dart';
import 'settings/account_test.dart' show AccountApi, enterCode, pumpAccount;

/// Shows the state of a place and gives its icon.
typedef _Show = Future<Finder> Function(
    WidgetTester t, Locale locale, bool dark, Size size);

TimeOfDayMinutes _at(int hour) => TimeOfDayMinutes(hour * 60);

DayState _day({int start = 10, int end = 19, List<(int, int)> breaks = const []}) =>
    DayState(isWorking: true, start: _at(start), end: _at(end), breaks: [
      for (final (a, b) in breaks) WorkBreak(start: _at(a), end: _at(b))
    ]);

Finder _icon(IconData icon, [Type? within]) => within == null
    ? find.byIcon(icon)
    : find.descendant(of: find.byType(within), matching: find.byIcon(icon));

Future<void> _tapText(WidgetTester t, String text) async {
  await t.ensureVisible(find.text(text).last);
  await t.tap(find.text(text).last);
  await settle(t);
}

/// [home] on a fake server that fails every write with 500.
Future<void> _pump(
        WidgetTester t, Widget home, Locale locale, bool dark, Size size,
        {FakeBackend? fake}) =>
    pumpAuth(t, fake ?? FakeBackend((o) async => (500, err('INTERNAL'))),
        home: home,
        locale: locale,
        dark: dark,
        size: size,
        overrides: [
          bakuTodayProvider.overrideWithValue(testToday),
          secureCacheProvider.overrideWithValue(NoCache()),
        ]);

Widget _sheet(Widget child) => Scaffold(body: child);

AppLocalizations _l(Locale locale) => lookupAppLocalizations(locale);

Future<void> _pumpSchedule(
        WidgetTester t, Locale locale, bool dark, Size size) =>
    pumpAuth(t, ScheduleApi().fake,
        home: const ScheduleScreen(),
        locale: locale,
        dark: dark,
        size: size,
        overrides: [
          bakuTodayProvider.overrideWithValue(testToday),
          secureCacheProvider.overrideWithValue(NoCache()),
        ]);

final Map<String, _Show> _places = {
  '1 work hours': (t, locale, dark, size) async {
    await _pump(
        t,
        Scaffold(
            body: ListView(children: [
          WorkHoursPicker(
              value: const WorkHours(weekdays: {1}, start: 1140, end: 600),
              onChanged: (_) {})
        ])),
        locale,
        dark,
        size);
    return _icon(LucideIcons.circleAlert);
  },
  '2 e-mail entry': (t, locale, dark, size) async {
    await _pump(t, const EmailEntryScreen(initialEmail: 'a@salon.az'), locale,
        dark, size);
    return _icon(LucideIcons.info);
  },
  '3 e-mail code': (t, locale, dark, size) async {
    await _pump(t, const EmailEntryScreen(initialEmail: 'a@salon.az'), locale,
        dark, size,
        fake: backend(verify: (_) async => (400, err('OTP_INVALID'))));
    await _tapText(t, _l(locale).email_send_code);
    await t.enterText(find.byType(Pinput), '111111');
    await settle(t);
    return _icon(LucideIcons.circleAlert).last;
  },
  '4 name step': (t, locale, dark, size) async {
    await _pump(
        t,
        NameStep(onDone: (_) {}, onBack: () {}, initialName: 'Leyla'),
        locale,
        dark,
        size);
    await t.enterText(find.byType(TextField).first, '1');
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(t, 4);
    return _icon(LucideIcons.circleAlert).first;
  },
  '5 profile name': (t, locale, dark, size) async {
    await _pump(t, const ProfileEditScreen(), locale, dark, size);
    await t.enterText(find.byType(TextField).first, '1');
    FocusManager.instance.primaryFocus?.unfocus();
    await settle(t, 4);
    return _icon(LucideIcons.circleAlert).first;
  },
  '6 address': (t, locale, dark, size) async {
    final controller = TextEditingController();
    final focus = FocusNode();
    await _pump(
        t,
        Scaffold(
            body: ListView(children: [
          AddressSection(
              controller: controller,
              focusNode: focus,
              enabled: true,
              error: AddressError.values.first,
              isPublic: false,
              onChanged: (_) {},
              onPublicChanged: (_) {})
        ])),
        locale,
        dark,
        size);
    return _icon(LucideIcons.circleAlert);
  },
  '7 account deletion': (t, locale, dark, size) async {
    await pumpAccount(t, AccountApi(),
        home: const DeleteAccountScreen(), locale: locale, dark: dark);
    t.view.physicalSize = size;
    await settle(t);
    await _tapText(t, _l(locale).delete_send_code);
    await enterCode(t, '111111');
    await _tapText(t, _l(locale).delete_confirm_btn);
    return _icon(LucideIcons.circleAlert).last;
  },
  '8 e-mail change': (t, locale, dark, size) async {
    await pumpAccount(t, AccountApi(),
        home: const EmailChangeScreen(), locale: locale, dark: dark);
    t.view.physicalSize = size;
    await settle(t);
    await t.enterText(find.byType(TextField), 'new@salon.az');
    await settle(t, 2);
    await _tapText(t, _l(locale).email_send_code);
    await enterCode(t, '111111');
    return _icon(LucideIcons.circleAlert).last;
  },
  '9 service sheet': (t, locale, dark, size) async {
    await _pump(t, _sheet(const ServiceEditSheet()), locale, dark, size);
    await t.enterText(find.byType(TextField).at(0), 'Masaj');
    await t.enterText(find.byType(TextField).at(1), '20');
    await settle(t, 2);
    await _tapText(t, _l(locale).save);
    return _icon(LucideIcons.circleAlert);
  },
  '10 client sheet': (t, locale, dark, size) async {
    await _pump(
        t,
        _sheet(ClientEditSheet(
            onGone: () async {},
            client: Client.fromJson((form.clientPage([
              {'id': 'c1', 'name': 'Leyla'}
            ])['items'] as List)
                .single as Map<String, dynamic>))),
        locale,
        dark,
        size);
    await t.enterText(find.byType(TextField).first, 'Leyla M.');
    await settle(t, 2);
    await _tapText(t, _l(locale).save);
    return _icon(LucideIcons.circleAlert);
  },
  '11 price sheet': (t, locale, dark, size) async {
    await _pump(
        t,
        Scaffold(
            body: Builder(
                builder: (context) => TextButton(
                    onPressed: () => showPriceSheet(context,
                        appointment: Appointment.fromApi(
                            models.Appointment.fromJson(appt(
                                id: 'a1',
                                startsAt: '2026-06-05T06:00:00Z',
                                endsAt: '2026-06-05T07:00:00Z',
                                priceAmount: '20.00',
                                status: 'completed'))),
                        range: DateRange(
                            DateTime(2026, 6, 1), DateTime(2026, 6, 7)),
                        complete: false),
                    child: const Text('open')))),
        locale,
        dark,
        size);
    await _tapText(t, 'open');
    await t.enterText(find.byType(TextField), '35');
    await settle(t, 2);
    await t.tap(find.byType(FilledButton).last);
    await settle(t);
    return _icon(LucideIcons.circleAlert);
  },
  '12 day editor, request': (t, locale, dark, size) async {
    await _pump(
        t,
        _sheet(DayEditorSheet(
            weekdayIndex: 0,
            initial: _day(),
            onSave: (_, __) async => throw const ApiError('INTERNAL'))),
        locale,
        dark,
        size);
    await t.tap(find.byType(Switch));
    await settle(t, 2);
    await _tapText(t, _l(locale).save);
    await t.ensureVisible(_icon(LucideIcons.circleAlert));
    return _icon(LucideIcons.circleAlert);
  },
  '13 day editor, hours': (t, locale, dark, size) async {
    await _pump(
        t,
        _sheet(DayEditorSheet(
            weekdayIndex: 0,
            initial: _day(start: 19, end: 10),
            onSave: (_, __) async {})),
        locale,
        dark,
        size);
    return _icon(LucideIcons.circleAlert).first;
  },
  '14 day editor, break': (t, locale, dark, size) async {
    await _pump(
        t,
        _sheet(DayEditorSheet(
            weekdayIndex: 0,
            initial: _day(breaks: [(20, 21)]),
            onSave: (_, __) async {})),
        locale,
        dark,
        size);
    await t.ensureVisible(_icon(LucideIcons.circleAlert).first);
    return _icon(LucideIcons.circleAlert).first;
  },
  '15 day off summary': (t, locale, dark, size) async {
    final api = ScheduleApi()..postError = (500, err('INTERNAL'));
    await _pump(t, _sheet(const DayOffEditorSheet()), locale, dark, size,
        fake: api.fake);
    await _tapText(t, _l(locale).save);
    await t.ensureVisible(_icon(LucideIcons.circleAlert));
    return _icon(LucideIcons.circleAlert);
  },
  '16 common break': (t, locale, dark, size) async {
    await _pump(
        t,
        _sheet(CommonBreakSheet(
            week: [for (var i = 0; i < 7; i++) _day(breaks: [(14, 13)])],
            onSave: (_) async {})),
        locale,
        dark,
        size);
    await t.ensureVisible(_icon(LucideIcons.circleAlert).first);
    return _icon(LucideIcons.circleAlert).first;
  },
  '17 break editor': (t, locale, dark, size) async {
    await _pump(
        t,
        _sheet(BreakEditorSheet(
            initial: WorkBreak(start: _at(14), end: _at(13)),
            dayStart: _at(10),
            dayEnd: _at(19))),
        locale,
        dark,
        size);
    return _icon(LucideIcons.circleAlert);
  },
  '19 e-mail maybe changed': (t, locale, dark, size) async {
    await _pump(t, const Scaffold(body: EmailMaybeChangedHint()), locale, dark,
        size);
    return _icon(LucideIcons.info);
  },
  '20 schedule note': (t, locale, dark, size) async {
    await _pumpSchedule(t, locale, dark, size);
    await t.ensureVisible(find.text(_l(locale).wh_no_effect));
    return find.descendant(
        of: find
            .ancestor(
                of: find.text(_l(locale).wh_no_effect),
                matching: find.byType(Row))
            .first,
        matching: find.byType(Icon));
  },
  '21 only this date': (t, locale, dark, size) async {
    await openDate(t, ScheduleApi(), thursday,
        locale: locale,
        dark: dark,
        size: size,
        textScale: t.platformDispatcher.textScaleFactor);
    return _icon(LucideIcons.info, DayEditorSheet);
  },
  '22 day off note': (t, locale, dark, size) async {
    await _pump(
        t, _sheet(const DayOffEditorSheet()), locale, dark, size,
        fake: ScheduleApi(specialDays: [specialDay('2026-12-06')]).fake);
    await t.ensureVisible(_icon(LucideIcons.info));
    return _icon(LucideIcons.info);
  },
  '23 not started': (t, locale, dark, size) async {
    final start = clock.now().toUtc().add(const Duration(days: 1));
    final item = appt(
        id: 'a1',
        startsAt: start.toIso8601String(),
        endsAt: start.add(const Duration(hours: 1)).toIso8601String());
    await _pump(
        t,
        Scaffold(
            body: Builder(
                builder: (context) => TextButton(
                    onPressed: () => showAppointmentDetail(context,
                        appointment: Appointment.fromApi(
                            models.Appointment.fromJson(item)),
                        range: DateRange(
                            DateTime(2026, 6, 1), DateTime(2026, 6, 7))),
                    child: const Text('open')))),
        locale,
        dark,
        size);
    await _tapText(t, 'open');
    return _icon(LucideIcons.clock, AppointmentDetailSheet);
  },
};

/// Places whose text is `bodySm`: its line is 18, not 16.
const _bodySm = {'21 only this date', '23 not started'};

/// Checked in every combination (163-AC1).
const _everywhere = {
  '9 service sheet',
  '13 day editor, hours',
  '20 schedule note',
  '23 not started',
};

void main() {
  setUpAll(initBakuTime);

  for (final MapEntry(key: name, value: show) in _places.entries) {
    final combos = _everywhere.contains(name)
        ? [
            for (final lang in ['az', 'ru', 'en'])
              for (final width in [320.0, 375.0, 393.0])
                for (final scale in [1.0, 1.5, 2.0])
                  for (final dark in [false, true]) (lang, width, scale, dark)
          ]
        : [('az', 320.0, 2.0, false), ('az', 393.0, 1.0, false)];
    for (final (lang, width, scale, dark) in combos) {
      testWidgets('163-AC1 AC2: $name, $lang, $width, ${scale}x, dark: $dark',
          (t) async {
        useTextScale(t, scale);
        final icon = await show(t, Locale(lang), dark, Size(width, 2400));
        await loadInter(t);
        await settle(t, 3);
        final row = find.ancestor(of: icon, matching: find.byType(Row)).first;
        final text =
            find.descendant(of: row, matching: find.byType(Text)).first;
        expectIconOnFirstLine(t, icon, text,
            size: AppSize.iconSm * scale,
            tolerance: _bodySm.contains(name) ? scale : .5);
        expectNotCut(t, row);
        expect(t.takeException(), isNull);
        await drain(t);
      });
    }
  }
}
