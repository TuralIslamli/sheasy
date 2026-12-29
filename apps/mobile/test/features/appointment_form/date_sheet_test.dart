import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_models.dart' as models;
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/schedule/presentation/date_range_picker.dart';

import '../../core/widgets/unsaved_close.dart';
import '../../core/widgets/visual_check.dart';
import '../auth/auth_harness.dart';
import '../calendar/appointments_harness.dart' show appt;
import 'appointment_form_test.dart' as form;

/// TECH-77 item 4: the date of an appointment. Today is 2 Dec 2026.
void main() {
  setUpAll(initBakuTime);

  final grid = find.byType(DateRangePicker);
  Finder day(int n) => find.descendant(of: grid, matching: find.text('$n'));

  Future<void> openDate(WidgetTester t, {String title = 'Tarix'}) async {
    await form.tap(t, find.text(title));
    expect(grid, findsOneWidget);
  }

  for (final dark in [true, false]) {
    testWidgets('opens on the chosen day, colours, dark: $dark', (t) async {
      await form.pumpForm(t, form.api(), dark: dark);
      await openDate(t);
      expect(find.descendant(of: grid, matching: find.text('Dekabr 2026')), findsOneWidget);
      expect(textColor(t, day(2)), const Color(0xFFFFFFFF));
      expectToday(t, day(2), dark: dark, selected: true);
      expect(boxColor(t, day(2)), const Color(0xFF1A56DB));
      expect(textColor(t, day(3)), Color(dark ? 0xFFF3F4F6 : 0xFF111827));
      expect(textColor(t, find.text('Be')), Color(dark ? 0xFF99A1AF : 0xFF6B7280));
      final sheet = find.ancestor(of: grid, matching: find.byType(BottomSheet)).first;
      expect(t.widget<BottomSheet>(sheet).backgroundColor,
          Color(dark ? 0xFF101828 : 0xFFFFFFFF));
      await drain(t);
    });
  }

  for (final dark in [true, false]) {
    testWidgets('item 10: today is ringed when another day is chosen, dark: $dark',
        (t) async {
      await form.pumpForm(t, form.api(), appointment: form.editable(), dark: dark);
      await openDate(t);
      expectToday(t, day(2), dark: dark);
      expect(textColor(t, day(2)), Color(dark ? 0xFFF3F4F6 : 0xFF111827));
      await drain(t);
    });
  }

  for (final (locale, title, days) in [
    ('az', 'Tarix', ['Be', 'Ça', 'Çə', 'Ca', 'Cü', 'Şə', 'Ba']),
    ('ru', 'Дата', ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс']),
    ('en', 'Date', ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']),
  ]) {
    testWidgets('weekdays are letters, Monday first: $locale', (t) async {
      await form.pumpForm(t, form.api(), locale: Locale(locale));
      await openDate(t, title: title);
      final x = [
        for (final d in days)
          t.getCenter(find.descendant(of: grid, matching: find.text(d))).dx
      ];
      expect(x, [...x]..sort());
      // 7 Dec 2026 is a Monday.
      expect(t.getCenter(day(7)).dx, closeTo(x.first, 1));
      await drain(t);
    });

    testWidgets('320 × 568, text ×2: nothing is cut, the last week is reached: '
        '$locale', (t) async {
      await form.pumpForm(t, form.api(), locale: Locale(locale));
      t.view.physicalSize = const Size(320, 568);
      await openDate(t, title: title);
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await settle(t, 2);
      await loadInter(t);
      expectNotCut(t, find.byType(BottomSheet).last);
      await t.ensureVisible(day(31));
      await settle(t, 4);
      await t.tap(day(31));
      await settle(t, 6);
      expect(grid, findsNothing);
      await drain(t);
    });
  }

  for (final scale in [2.0, 3.1]) {
    testWidgets('TECH-81 AC5: 320 × 568, text ×$scale: every number is whole',
        (t) async {
      await form.pumpForm(t, form.api());
      t.view.physicalSize = const Size(320, 568);
      await openDate(t);
      useTextScale(t, scale);
      await settle(t, 2);
      await loadInter(t);
      for (var n = 1; n <= 31; n++) {
        expectOneLineInside(t, day(n),
            find.ancestor(of: day(n), matching: find.byType(Container)).first);
      }
      await drain(t);
    });
  }

  testWidgets('TECH-81 AC11: today is announced', (t) async {
    final semantics = t.ensureSemantics();
    await form.pumpForm(t, form.api());
    await openDate(t);
    expect(find.bySemanticsLabel('2 dekabr, Bu gün'), findsOneWidget);
    expect(find.bySemanticsLabel('3 dekabr'), findsOneWidget);
    semantics.dispose();
    await drain(t);
  });

  for (final (locale, title) in [
    ('az', 'Yeni qeyd'),
    ('ru', 'Новая запись'),
    ('en', 'New appointment'),
  ]) {
    testWidgets('TECH-81 AC8: 320 × 568, text ×2 and ×3.1: the form title, $locale',
        (t) async {
      await form.pumpForm(t, form.api(), locale: Locale(locale));
      t.view.physicalSize = const Size(320, 568);
      for (final scale in [2.0, 3.1]) {
        useTextScale(t, scale);
        await settle(t, 2);
        await loadInter(t);
        expectNotCut(
            t, find.ancestor(of: find.text(title), matching: find.byType(Row)).first);
      }
      await drain(t);
    });
  }

  testWidgets('a tap on a day picks it and closes; ✕, outside and Back keep it',
      (t) async {
    await form.pumpForm(t, form.api());
    await openDate(t);
    await form.tap(t, day(15));
    expect(grid, findsNothing);
    expect(find.text('15 dekabr'), findsOneWidget);
    for (final (way, close) in sheetCloseWays) {
      await openDate(t);
      await close(t);
      await settle(t, 6);
      expect(grid, findsNothing, reason: way);
      expect(find.byType(AppointmentFormSheet), findsOneWidget, reason: way);
      expect(find.text('15 dekabr'), findsOneWidget, reason: way);
    }
    await drain(t);
  });

  for (final (name, start, icon, last, beyond) in [
    // 2 Dec 2026 − 364 = 3 Dec 2025; + 364 = 1 Dec 2027.
    ('first', '2025-12-10T08:00:00Z', LucideIcons.chevronLeft, 3, 2),
    ('last', '2027-12-01T08:00:00Z', LucideIcons.chevronRight, 1, 2),
  ]) {
    testWidgets('the $name day of ±364 can be chosen, the next one cannot',
        (t) async {
      await form.pumpForm(t, form.api(),
          appointment: Appointment.fromApi(models.Appointment.fromJson(
              appt(id: 'a1', startsAt: start, endsAt: start))));
      await openDate(t);
      expect(
          t.widget<IconButton>(find.descendant(
                  of: grid, matching: find.widgetWithIcon(IconButton, icon))).onPressed,
          isNull);
      await t.tap(day(beyond));
      await settle(t, 6);
      expect(grid, findsOneWidget);
      await t.tap(day(last));
      await settle(t, 6);
      expect(grid, findsNothing);
      expect(find.text('$last dekabr'), findsOneWidget);
      await drain(t);
    });
  }
}
