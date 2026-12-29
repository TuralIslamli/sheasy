import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/navigation/sheasy_fab.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/message.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';

import '../../features/calendar/appointments_harness.dart';
import '../widgets/visual_check.dart';

/// TECH-121: the bottom bar and the system's bottom inset,
/// specs/screens/C-bottom-bar-fab.md, «Bottom inset».
void main() {
  setUpAll(initBakuTime);

  const tabs = ['home', 'calendar', 'clients', 'settings'];
  final heights = {0.0: 72.0, 24.0: 86.0, 34.0: 96.0, 48.0: 110.0};
  Finder tab(String name) => find.byKey(ValueKey('nav_tab_$name'));
  final fab = find.byType(SheasyFab);
  final form = find.byType(AppointmentFormSheet);
  final detail = find.byType(AppointmentDetailSheet);

  Rect bar(WidgetTester t) => t.getRect(
      find.ancestor(of: tab('home'), matching: find.byType(Container)).first);

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  void useInset(WidgetTester t, double inset) {
    t.view.padding = FakeViewPadding(bottom: inset);
    t.view.viewPadding = FakeViewPadding(bottom: inset);
  }

  /// Today's appointments that stay pending at any hour.
  List<Map<String, Object?>> pending() {
    String day(int plus) => bakuToday()
        .add(Duration(days: plus))
        .toIso8601String()
        .substring(0, 10);
    return [
      for (var h = 10; h < 20; h++)
        appt(
            id: '$h',
            startsAt: '${day(0)}T$h:00:00+04:00',
            endsAt: '${day(1)}T$h:45:00+04:00'),
    ];
  }

  /// As in the app: the shell is the root, with no Scaffold around it.
  Future<ProviderContainer> pumpShell(WidgetTester t, double inset,
      {Locale locale = const Locale('az'),
      Size size = const Size(390, 844),
      List<Map<String, Object?>> items = const []}) async {
    useInset(t, inset);
    await pumpScreen(t,
        api: AppointmentsApi(items),
        locale: locale,
        size: size,
        scaffold: false,
        home: const MainShell());
    return ProviderScope.containerOf(t.element(find.byType(MainShell)));
  }

  Future<void> open(WidgetTester t, ProviderContainer c, int i) async {
    c.read(mainTabIndexProvider.notifier).state = i;
    await settle(t);
  }

  for (final MapEntry(key: inset, value: height) in heights.entries) {
    testWidgets('T1–T4: inset $inset, the bar is $height high', (t) async {
      final c = await pumpShell(t, inset);
      final below = inset == 0 ? 10.0 : inset;
      final top = 844 - height;
      for (final (i, name) in tabs.indexed) {
        await open(t, c, i);
        expect(bar(t), Rect.fromLTWH(0, top, 390, height));
        final icon = find.descendant(of: tab(name), matching: find.byType(Icon));
        final label =
            find.descendant(of: tab(name), matching: find.byType(Text));
        expect(t.getRect(icon).top, top + 24, reason: name);
        expect(t.getRect(label).top, top + 48, reason: name);
        expect(t.getRect(label).bottom, 844 - below, reason: name);
        expect(t.getRect(fab), Rect.fromLTWH(165, top + 1 - 18, 60, 60));
      }
    });

    testWidgets('T4: inset $inset, all 60 rows of «+» open the form', (t) async {
      await pumpShell(t, inset);
      final r = t.getRect(fab);
      for (var y = 0.5; y < 60; y++) {
        await t.tapAt(Offset(r.center.dx, r.top + y));
        await settle(t);
        expect(form, findsOneWidget, reason: 'row $y');
        Navigator.of(t.element(form)).pop();
        await settle(t);
      }
    });

    testWidgets('Taps: inset $inset, a tab takes the 71 px under the border',
        (t) async {
      final c = await pumpShell(t, inset);
      final top = 844 - height;
      final x = t.getCenter(tab('calendar')).dx;
      for (final (y, index) in [
        (top + 1.5, 1),
        (top + 71.5, 1),
        if (inset > 10) (top + 72.5, 0),
      ]) {
        await open(t, c, 0);
        await t.tapAt(Offset(x, y));
        await settle(t);
        expect(c.read(mainTabIndexProvider), index, reason: 'y $y');
      }
    });
  }

  for (final inset in [0.0, 34.0]) {
    testWidgets('T5: inset $inset, Home and Calendar end 40 above the bar',
        (t) async {
      final c = await pumpShell(t, inset, items: pending());
      for (final i in [0, 1]) {
        await open(t, c, i);
        final list = t.state<ScrollableState>(
            find.byType(Scrollable).hitTestable().first);
        // The extent of a lazy list is an estimate until its end is built.
        for (var n = 0; n < 3; n++) {
          list.position.jumpTo(list.position.maxScrollExtent);
          await settle(t);
        }
        final last = t.getRect(find.byType(AppointmentCard).last);
        expect(last.bottom, moreOrLessEquals(bar(t).top - 40),
            reason: tabs[i]);
        expect(last.overlaps(t.getRect(fab)), isFalse, reason: tabs[i]);
      }
    });

    testWidgets('T6: inset $inset, a message is 24 above the bar and clear of «+»',
        (t) async {
      final c = await pumpShell(t, inset);
      showMessage(
          t.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)), 'x');
      for (final (i, name) in tabs.indexed) {
        await open(t, c, i);
        final box = messageBox(t);
        expect(box.bottom, bar(t).top - 24, reason: name);
        expect((box.left, box.right), (16, 390 - 16), reason: name);
        expect(t.getRect(fab).top - box.bottom, greaterThanOrEqualTo(7),
            reason: name);
      }
    });
  }

  testWidgets('T7: the keyboard over the Clients search leaves the bar alone',
      (t) async {
    final c = await pumpShell(t, 34);
    await open(t, c, 2);
    final before = bar(t);
    expect(before.height, 96);

    // Open: the system reports no bottom padding, viewPadding stays.
    t.view.padding = FakeViewPadding.zero;
    t.view.viewInsets = const FakeViewPadding(bottom: 336);
    await settle(t);
    expect(bar(t), before);

    useInset(t, 34);
    t.view.viewInsets = FakeViewPadding.zero;
    await settle(t);
    expect(bar(t), before);
  });

  for (final lang in ['az', 'ru', 'en']) {
    testWidgets('T8: width 320, text ×2, inset 34, $lang', (t) async {
      useTextScale(t, 2);
      final c = await pumpShell(t, 34,
          locale: Locale(lang), size: const Size(320, 568));
      for (final (i, name) in tabs.indexed) {
        await open(t, c, i);
        await loadInter(t);
        final label =
            find.descendant(of: tab(name), matching: find.byType(Text));
        expectOneLineInside(t, label, tab(name));
        expect(t.getRect(label).bottom, lessThanOrEqualTo(568 - 34));
        expect(bar(t).height, 96);
      }
    });
  }

  testWidgets('T9: the strip under the labels opens nothing', (t) async {
    final c = await pumpShell(t, 34, items: pending());
    await open(t, c, 1);
    const y = 844 - 17.0;
    bool underBar(Offset at) => find.byType(AppointmentCard).evaluate().any((e) =>
        t.getRect(find.byElementPredicate((x) => x == e)).deflate(8).contains(at));
    for (var i = 0; i < 40 && !underBar(const Offset(195, y)); i++) {
      await t.dragFrom(const Offset(195, 600), const Offset(0, -30));
      await settle(t);
    }
    // The middle and under each tab.
    for (final x in [195.0, for (final n in tabs) t.getCenter(tab(n)).dx]) {
      expect(underBar(Offset(x, y)), isTrue, reason: 'no card under x $x');
      await t.tapAt(Offset(x, y));
      await settle(t);
      expect((detail.evaluate().length, form.evaluate().length), (0, 0));
      expect(c.read(mainTabIndexProvider), 1);
    }
  });
}
