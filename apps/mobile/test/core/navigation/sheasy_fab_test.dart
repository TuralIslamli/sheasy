import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/navigation/sheasy_fab.dart';
import 'package:sheasy/core/providers/plan_provider.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';

import '../../features/calendar/appointments_harness.dart';
import '../widgets/visual_check.dart';

/// FB-16: the «+» button, specs/screens/C-bottom-bar-fab.md.
void main() {
  setUpAll(initBakuTime);

  final fab = find.byType(SheasyFab);
  final form = find.byType(AppointmentFormSheet);
  final icon = find.descendant(of: fab, matching: find.byType(Icon));
  Finder tab(String name) => find.byKey(ValueKey('nav_tab_$name'));

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<ProviderContainer> pumpShell(WidgetTester t,
      {bool dark = false,
      Size size = const Size(390, 844),
      List<Map<String, Object?>> items = const [],
      List<Override> overrides = const []}) async {
    await pumpScreen(t,
        api: AppointmentsApi(items),
        dark: dark,
        size: size,
        overrides: overrides,
        home: const MainShell());
    return ProviderScope.containerOf(t.element(find.byType(MainShell)));
  }

  List<BoxDecoration> circles(WidgetTester t) => t
      .widgetList<DecoratedBox>(
          find.descendant(of: fab, matching: find.byType(DecoratedBox)))
      .map((w) => w.decoration)
      .whereType<BoxDecoration>()
      .toList();

  /// What a press changes.
  ({Color lens, int shadows, double icon, double glossTop, double glossAlpha})
      look(WidgetTester t) {
    final [ring, _, lens, _] = circles(t);
    final gloss = find.descendant(
        of: fab,
        matching: find.byWidgetPredicate(
            (w) => w is DecoratedBox && w.decoration is ShapeDecoration));
    final fill = (t.widget<DecoratedBox>(gloss).decoration as ShapeDecoration)
        .gradient! as LinearGradient;
    return (
      lens: lens.gradient!.colors.first,
      // The shadow that fades out keeps its place in the list, clear.
      shadows: ring.boxShadow!.where((s) => s.color.a > 0 && s.blurRadius > 0).length,
      icon: t.getRect(icon).width,
      glossTop: t.getTopLeft(gloss).dy - t.getTopLeft(fab).dy,
      glossAlpha: fill.colors.first.a,
    );
  }

  Future<void> closeForm(WidgetTester t) async {
    Navigator.of(t.element(form)).pop();
    await settle(t);
  }

  testWidgets('AC7: every row of the vertical centre line opens the form',
      (t) async {
    await pumpShell(t);
    final r = t.getRect(fab);
    for (var y = 0.5; y < 60; y++) {
      await t.tapAt(Offset(r.center.dx, r.top + y));
      await settle(t);
      expect(form, findsOneWidget, reason: 'row $y');
      await closeForm(t);
    }
  });

  testWidgets('AC7: the top, the middle and the bottom on every tab', (t) async {
    final c = await pumpShell(t);
    for (var i = 0; i < 4; i++) {
      c.read(mainTabIndexProvider.notifier).state = i;
      await settle(t);
      final r = t.getRect(fab);
      for (final y in [r.top + 1, r.center.dy, r.bottom - 1]) {
        await t.tapAt(Offset(r.center.dx, y));
        await settle(t);
        expect(form, findsOneWidget, reason: 'tab $i, y $y');
        await closeForm(t);
      }
    }
  });

  testWidgets('AC8: beside the button, above the bar, the card gets the tap',
      (t) async {
    final day = bakuToday().toIso8601String().substring(0, 10);
    final c = await pumpShell(t, items: [
      for (var h = 10; h < 20; h++)
        appt(
            id: '$h',
            startsAt: '${day}T$h:00:00+04:00',
            endsAt: '${day}T$h:45:00+04:00'),
    ]);
    c.read(mainTabIndexProvider.notifier).state = 1;
    await settle(t);
    final r = t.getRect(fab);
    final bar = t.getRect(tab('home')).top;
    for (final x in [r.left - 2, r.right + 2]) {
      final at = Offset(x, bar - 8);
      expect(at.dy, greaterThan(r.top));
      bool onCard() => find.byType(AppointmentCard).evaluate().any((e) {
            final card = t.getRect(find.byElementPredicate((x) => x == e));
            return card.deflate(8).contains(at);
          });
      for (var i = 0; i < 40 && !onCard(); i++) {
        await t.dragFrom(const Offset(195, 600), const Offset(0, -30));
        await settle(t);
      }
      expect(onCard(), isTrue, reason: 'no card under $at');
      await t.tapAt(at);
      await settle(t);
      expect(form, findsNothing);
      expect(find.byType(AppointmentDetailSheet), findsOneWidget);
      Navigator.of(t.element(find.byType(AppointmentDetailSheet))).pop();
      await settle(t);
    }
  });

  for (final dark in [false, true]) {
    testWidgets('AC4: held, it sinks and darkens; released, the form opens at '
        'once, dark: $dark', (t) async {
      await pumpShell(t, dark: dark);
      final rest = look(t);
      expect(rest.lens, const Color(0xFF2B6CEB));
      expect((rest.shadows, rest.icon, rest.glossTop), (2, 26, 7));

      final finger = await t.startGesture(t.getCenter(fab));
      await t.pump();
      await t.pump(const Duration(milliseconds: 45));
      expect(look(t).icon, inExclusiveRange(26 * 0.94, 26));
      await t.pump(const Duration(milliseconds: 45));
      final pressed = look(t);
      expect(pressed.lens, const Color(0xFF1F5CDF));
      expect((pressed.shadows, pressed.glossTop), (1, 8));
      expect(pressed.icon, moreOrLessEquals(26 * 0.94));
      expect(pressed.glossAlpha, moreOrLessEquals(rest.glossAlpha / 4));
      expect(form, findsNothing);

      await finger.up();
      await t.pump();
      expect(form, findsOneWidget);
      await settle(t);
      expect(look(t), rest);
    });
  }

  testWidgets('a quick tap goes all the way down, the form does not wait',
      (t) async {
    await pumpShell(t);
    final rest = look(t);
    await t.tap(fab);
    await t.pump();
    expect(form, findsOneWidget);
    await t.pump(const Duration(milliseconds: 90));
    expect(look(t).lens, const Color(0xFF1F5CDF));
    await settle(t);
    expect(look(t), rest);
  });

  // The second start is 5 px from the edge: less than the slip of a tap.
  for (final (what, from, by) in [
    ('far', const Offset(30, 30), const Offset(0, -120)),
    ('just past the edge', const Offset(30, 3), const Offset(0, -8)),
  ]) {
    testWidgets('AC5: the finger slides off ($what): no form', (t) async {
      await pumpShell(t);
      final rest = look(t);
      final finger = await t.startGesture(t.getTopLeft(fab) + from);
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(look(t), isNot(rest));
      await finger.moveBy(by);
      await settle(t);
      expect(look(t), rest, reason: 'back before the finger lifts');
      await finger.up();
      await settle(t);
      expect(form, findsNothing);
      expect(look(t), rest);
    });
  }

  testWidgets('AC5: a press the system cancels: no form', (t) async {
    await pumpShell(t);
    final rest = look(t);
    final finger = await t.startGesture(t.getCenter(fab));
    await t.pump(const Duration(milliseconds: 100));
    await finger.cancel();
    await settle(t);
    expect(form, findsNothing);
    expect(look(t), rest);
  });

  testWidgets('AC6: Reduce Motion: nothing moves, the colours change at once',
      (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpShell(t);
    final rest = look(t);
    final finger = await t.startGesture(t.getCenter(fab));
    await t.pump();
    final pressed = look(t);
    expect((pressed.icon, pressed.glossTop), (rest.icon, rest.glossTop));
    expect((pressed.lens, pressed.shadows), (const Color(0xFF1F5CDF), 1));
    await finger.moveBy(const Offset(0, -120));
    await t.pump();
    expect(look(t), rest);
    await finger.up();
  });

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('AC9: place and size, $width, text ×$scale', (t) async {
        useTextScale(t, scale);
        final c = await pumpShell(t, size: Size(width, 844));
        for (final (i, name)
            in ['home', 'calendar', 'clients', 'settings'].indexed) {
          c.read(mainTabIndexProvider.notifier).state = i;
          await settle(t);
          // 72 with the 1 px border; the button is 18 above the inner edge.
          expect(t.getRect(tab(name)).top, 844 - 71);
          expect(t.getRect(fab),
              Rect.fromLTWH(width / 2 - 30, 844 - 71 - 18, 60, 60));
          for (final part in [find.byType(Icon), find.byType(Text)]) {
            for (final e in find
                .descendant(of: tab(name), matching: part)
                .evaluate()) {
              final r = t.getRect(find.byElementPredicate((x) => x == e));
              expect(r.overlaps(t.getRect(fab)), isFalse, reason: '$name $r');
            }
          }
        }
      });
    }
  }

  for (final dark in [false, true]) {
    testWidgets('AC14: Pro: amber lens, dark mic, no glow, dark: $dark',
        (t) async {
      await pumpShell(t, dark: dark, overrides: [
        isProProvider.overrideWith((ref) => PlanNotifier()..set(true)),
      ]);
      expect(t.getSize(fab), const Size(60, 60));
      expect(look(t).lens, const Color(0xFFFBBF24));
      final i = t.widget<Icon>(icon);
      expect((i.icon, i.color), (LucideIcons.mic, const Color(0xFF451A03)));
      final shadow = dark ? const Color(0xFF000000) : const Color(0xFF111827);
      for (final s in circles(t).expand((c) => c.boxShadow ?? <BoxShadow>[])) {
        expect(s.color.withValues(alpha: 1), shadow);
      }
    });
  }
}
