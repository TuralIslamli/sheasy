import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/navigation/sheasy_fab.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_cell.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../features/calendar/appointments_harness.dart';
import '../widgets/visual_check.dart';

/// TECH-81: the bottom bar.
void main() {
  setUpAll(initBakuTime);

  const tabs = ['home', 'calendar', 'clients', 'settings'];
  Finder tab(String name) => find.byKey(ValueKey('nav_tab_$name'));

  // Not pumpAndSettle after this: some tabs keep a spinner without a backend.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<ProviderContainer> pumpShell(WidgetTester tester,
      {Locale locale = const Locale('az'),
      Size size = const Size(390, 844)}) async {
    await pumpScreen(tester,
        api: AppointmentsApi([]),
        locale: locale,
        size: size,
        home: const MainShell());
    return ProviderScope.containerOf(tester.element(find.byType(MainShell)));
  }

  for (final lang in ['az', 'ru', 'en']) {
    testWidgets('AC7: text ×2, width 320, $lang: no label is cut', (tester) async {
      useTextScale(tester, 2);
      final c = await pumpShell(tester,
          locale: Locale(lang), size: const Size(320, 568));
      for (final (i, name) in tabs.indexed) {
        c.read(mainTabIndexProvider.notifier).state = i;
        await settle(tester);
        await loadInter(tester);
        expectOneLineInside(tester,
            find.descendant(of: tab(name), matching: find.byType(Text)),
            tab(name));
      }
    });
  }

  testWidgets('AC10: the tabs and «+» are labelled buttons', (tester) async {
    final semantics = tester.ensureSemantics();
    final c = await pumpShell(tester);
    c.read(mainTabIndexProvider.notifier).state = 1;
    await settle(tester);
    final l = lookupAppLocalizations(const Locale('az'));
    final labels = [l.nav_home, l.nav_calendar, l.nav_clients, l.nav_settings];
    for (final (i, name) in tabs.indexed) {
      expect(
          tester.getSemantics(tab(name)),
          containsSemantics(
              label: labels[i],
              isButton: true,
              hasSelectedState: true,
            isSelected: i == 1,
              hasTapAction: true));
    }
    expect(tester.getSemantics(find.byType(SheasyFab)),
        containsSemantics(label: l.appt_new, isButton: true, hasTapAction: true));
    semantics.dispose();
  });

  testWidgets('AC12, AC13: «+» opens the day selected in the Calendar, today '
      'on the other tabs', (tester) async {
    final c = await pumpShell(tester);
    final today = bakuToday();
    Future<DateTime?> formDay() async {
      await tester.tap(find.byType(SheasyFab));
      await settle(tester);
      final day = tester
          .widget<AppointmentFormSheet>(find.byType(AppointmentFormSheet))
          .day;
      Navigator.of(tester.element(find.byType(AppointmentFormSheet))).pop();
      await settle(tester);
      return day;
    }

    c.read(mainTabIndexProvider.notifier).state = 1;
    await settle(tester);
    expect(await formDay() ?? today, today);

    final other = find
        .byWidgetPredicate((w) => w is DayCell && !w.isToday)
        .hitTestable()
        .first;
    final day = tester.widget<DayCell>(other).day;
    await tester.tap(other);
    await settle(tester);
    expect(await formDay(), day);

    for (final i in [0, 2, 3]) {
      c.read(mainTabIndexProvider.notifier).state = i;
      await settle(tester);
      expect(await formDay(), isNull, reason: 'null = today');
    }
  });

  testWidgets('the month arrows move the day of «+» too', (tester) async {
    final c = await pumpShell(tester);
    c.read(mainTabIndexProvider.notifier).state = 1;
    await settle(tester);
    await tester.tap(find.text('Ayı göstər'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Növbəti ay'));
    await settle(tester);
    final today = bakuToday();
    expect(c.read(calendarFocusDayProvider),
        DateTime(today.year, today.month + 1));
  });
}
