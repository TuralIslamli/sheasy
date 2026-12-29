import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_models.dart' as models;
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_summary.dart';
import 'package:sheasy/features/calendar/presentation/widgets/status_tabs.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/widgets/visual_check.dart';
import 'appointments_harness.dart';

/// AUD-08: one «+» in the Calendar, the card before the start, paired buttons.
void main() {
  setUpAll(initBakuTime);

  const langs = ['az', 'ru', 'en'];
  AppLocalizations l10n(String lang) => lookupAppLocalizations(Locale(lang));

  group('Calendar', () {
    final day = DateTime(2026, 4, 23, 10);

    Finder filterTab(String text) => find.descendant(
        of: find.byType(StatusTabs), matching: find.text(text));

    for (final lang in langs) {
      for (final (width, dark) in [(320.0, false), (393.0, true)]) {
        testWidgets('AC9, AC10, AC28: $lang, $width: no add button, the new hint',
            (t) async {
          await pumpScreen(t,
              api: AppointmentsApi([]),
              locale: Locale(lang),
              dark: dark,
              size: Size(width, 1100),
              home: CalendarScreen(clock: day));
          expect(
              find.descendant(
                  of: find.byType(DaySummary),
                  matching: find.byIcon(LucideIcons.plus)),
              findsNothing);
          expect(t.getSize(find.byType(DaySummary)).width, width - 40);
          final hint = find.text(l10n(lang).cal_empty_hint);
          expect(hint, findsOneWidget);
          final surface = t.element(hint).surface;
          expect(contrast(textColor(t, hint), surface, surface),
              greaterThanOrEqualTo(4.5));
          expect(t.takeException(), isNull);
        });
      }
    }

    testWidgets('AC9: a day off with an appointment keeps the full width',
        (t) async {
      await pumpScreen(t,
          api: AppointmentsApi([
            appt(
                id: 'a1',
                startsAt: '2026-04-23T06:00:00Z',
                endsAt: '2026-04-23T07:00:00Z')
          ], daysOff: [
            {'id': 'd', 'startDate': '2026-04-23', 'endDate': '2026-04-23'}
          ]),
          home: CalendarScreen(clock: day));
      expect(t.getSize(find.byType(DaySummary)).width, 350);
    });

    for (final dayOff in [false, true]) {
      testWidgets(
          'AC29, AC31: empty list, hint only on «Hamısı», day off: $dayOff',
          (t) async {
        final api = AppointmentsApi([], daysOff: [
          if (dayOff)
            {'id': 'd', 'startDate': '2026-04-23', 'endDate': '2026-04-23'}
        ]);
        await pumpScreen(t,
            api: api,
            size: const Size(390, 1100),
            home: CalendarScreen(clock: day));
        final l = l10n('az');
        final requests = api.fake.requests.length;
        for (final (tab, hint) in [
          (l.cal_filter_all, true),
          (l.cal_status_scheduled, false),
          (l.cal_status_completed, false),
          (l.cal_filter_all, true),
        ]) {
          await t.tap(filterTab(tab));
          await t.pumpAndSettle();
          expect(find.text(l.cal_empty_title), findsOneWidget, reason: tab);
          expect(find.text(l.cal_empty_hint),
              hint ? findsOneWidget : findsNothing,
              reason: tab);
        }
        expect(api.fake.requests.length, requests);
      });
    }

    testWidgets('AC30: one completed appointment', (t) async {
      await pumpScreen(t,
          api: AppointmentsApi([
            appt(
                id: 'c',
                startsAt: '2026-04-23T05:00:00Z',
                endsAt: '2026-04-23T06:00:00Z',
                status: 'completed')
          ]),
          size: const Size(390, 1100),
          home: CalendarScreen(clock: day));
      final l = l10n('az');
      await t.tap(filterTab(l.cal_status_scheduled));
      await t.pumpAndSettle();
      expect(find.text(l.cal_empty_title), findsOneWidget);
      expect(find.text(l.cal_empty_hint), findsNothing);
      await t.tap(filterTab(l.cal_status_completed));
      await t.pumpAndSettle();
      expect(find.byType(AppointmentCard), findsOneWidget);
    });
  });

  group('card', () {
    Map<String, Object?> json(DateTime start,
            {String status = 'scheduled', bool deleted = false}) =>
        {
          ...appt(
              id: 'a1',
              startsAt: start.toUtc().toIso8601String(),
              endsAt:
                  start.add(const Duration(hours: 1)).toUtc().toIso8601String(),
              status: status),
          if (deleted) 'client': null,
        };

    final range = DateRange(DateTime(2026, 4, 20), DateTime(2026, 4, 26));

    /// The sheet as production opens it: no injected clock.
    Future<AppointmentsApi> openCard(
      WidgetTester t,
      Map<String, Object?> item, {
      String lang = 'az',
      Size size = const Size(393, 852),
      bool dark = false,
    }) async {
      final api = AppointmentsApi([item]);
      await pumpScreen(t,
          api: api,
          dark: dark,
          locale: Locale(lang),
          size: size,
          home: Consumer(builder: (context, ref, _) {
            ref.watch(appointmentsProvider(range));
            return TextButton(
                onPressed: () => showAppointmentDetail(context,
                    appointment: Appointment.fromApi(
                        models.Appointment.fromJson(item)),
                    range: range),
                child: const Text('open'));
          }));
      // Real glyph widths: the pairs are laid out by them.
      AppTextStyles.buttonLabel();
      await loadInter(t);
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
      return api;
    }

    Finder inSheet(String text) => find.descendant(
        of: find.byType(AppointmentDetailSheet), matching: find.text(text));

    void expectBeforeStart(bool before, {String lang = 'az'}) {
      final l = l10n(lang);
      expect(inSheet(l.appt_not_started_hint),
          before ? findsOneWidget : findsNothing);
      expect(inSheet(l.appt_no_show), before ? findsNothing : findsOneWidget);
      expect(inSheet(l.appt_complete), before ? findsNothing : findsOneWidget);
    }

    DateTime inOneMinute() => clock.now().add(const Duration(minutes: 1));

    testWidgets('AC14, AC17: the open card changes at the start time',
        (t) async {
      await openCard(t, json(inOneMinute()));
      expectBeforeStart(true);
      final hint = inSheet(l10n('az').appt_not_started_hint);
      expect(t.getRect(hint).bottom,
          lessThan(t.getRect(inSheet(l10n('az').appt_edit)).top));
      expect(find.byIcon(LucideIcons.clock), findsOneWidget);
      await t.pump(const Duration(seconds: 61));
      expectBeforeStart(false);
    });

    testWidgets('rule 15: a moved start moves the timer', (t) async {
      var now = DateTime.utc(2026, 4, 23, 6);
      await withClock(Clock(() => now), () async {
        // Earlier: the old timer would fire too late.
        final item = json(now.add(const Duration(minutes: 3)));
        final api = await openCard(t, item);
        final moved = now.add(const Duration(minutes: 1));
        api.items.single['startsAt'] = moved.toIso8601String();
        ProviderScope.containerOf(t.element(find.byType(AppointmentDetailSheet)))
            .invalidate(appointmentsProvider(range));
        // The reload schedules no frame until it answers.
        for (var i = 0; i < 5; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        final time = Appointment.fromApi(
                models.Appointment.fromJson(api.items.single))
            .timeLabel;
        expect(inSheet(time), findsOneWidget);
        expectBeforeStart(true);
        now = moved;
        await t.pump(const Duration(minutes: 1));
        expectBeforeStart(false);
      });
    });

    testWidgets('AC15: started → no hint, both buttons', (t) async {
      await openCard(
          t, json(clock.now().subtract(const Duration(seconds: 1))));
      expectBeforeStart(false);
    });

    test('AC15: the start instant counts as started', () {
      final at = DateTime.utc(2026, 4, 23);
      expect(
          Appointment.fromApi(models.Appointment.fromJson(json(at)))
              .hasStarted(at),
          isTrue);
    });

    testWidgets('AC18: resumed after the start', (t) async {
      var now = DateTime.utc(2026, 4, 23, 6);
      await withClock(Clock(() => now), () async {
        await openCard(t, json(now.add(const Duration(minutes: 1))));
        expectBeforeStart(true);
        // Time passed in the background, the timer did not run.
        now = now.add(const Duration(minutes: 5));
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await t.pump();
        expectBeforeStart(false);
      });
    });

    testWidgets('AC19: closed before the start, the timer is gone', (t) async {
      await openCard(t, json(inOneMinute()));
      Navigator.of(t.element(find.byType(AppointmentDetailSheet))).pop();
      await t.pumpAndSettle();
      // A timer still pending at the end of the test fails it.
    });

    for (final status in ['completed', 'no_show', 'cancelled']) {
      for (final shift in [-1, 1]) {
        testWidgets('AC16: $status, start ${shift}d: no hint', (t) async {
          await openCard(
              t, json(clock.now().add(Duration(days: shift)), status: status));
          expect(
              inSheet(l10n('az').appt_not_started_hint), findsNothing);
        });
      }
    }

    testWidgets('AC20: the hint stays while the cancel is saving', (t) async {
      final api = await openCard(t, json(inOneMinute()));
      final reply = Completer<(int, Object)>();
      api.fake.write = reply;
      final cancel = l10n('az').appt_cancel;
      await t.tap(inSheet(cancel));
      await t.pumpAndSettle();
      await t.tap(find.text(cancel).last);
      await t.pumpAndSettle();
      expect(api.statusBodies(), hasLength(1));
      expectBeforeStart(true);
      reply.complete((500, <String, Object>{'code': 'INTERNAL'}));
      await t.pumpAndSettle();
    });

    testWidgets('AC23: a deleted client has the same hint', (t) async {
      await openCard(t, json(inOneMinute(), deleted: true));
      expectBeforeStart(true);
    });

    for (final dark in [false, true]) {
      testWidgets('AC28: hint colour and contrast, dark: $dark', (t) async {
        await openCard(t, json(inOneMinute()), dark: dark);
        final hint = inSheet(l10n('az').appt_not_started_hint);
        final context = t.element(hint);
        expect(textColor(t, hint), context.textSecondary);
        expect(t.widget<Icon>(find.byIcon(LucideIcons.clock)).color,
            context.textSecondary);
        expect(
            contrast(context.textSecondary, context.surface, context.surface),
            greaterThanOrEqualTo(4.5));
      });
    }

    testWidgets('AC21: RU, 320, ×2: the hint is whole, the last button '
        'reachable', (t) async {
      useTextScale(t, 2);
      await openCard(t, json(inOneMinute()),
          lang: 'ru', size: const Size(320, 568));
      final l = l10n('ru');
      expectNotCut(t,
          find.ancestor(of: inSheet(l.appt_not_started_hint), matching: find.byType(Row)).first);
      await t.ensureVisible(inSheet(l.appt_cancel));
      await t.pumpAndSettle();
      expect(inSheet(l.appt_cancel).hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    /// Stacked: same left and width, [second] 8 below [first].
    void expectPair(WidgetTester t, String first, String second,
        {required bool stacked}) {
      Rect box(String text) => t.getRect(find
          .ancestor(of: inSheet(text).last, matching: find.byType(Container))
          .first);
      final a = box(first), b = box(second);
      expect(a.height, greaterThanOrEqualTo(44));
      expect(b.height, greaterThanOrEqualTo(44));
      if (stacked) {
        expect((b.left, b.width), (a.left, a.width));
        expect(b.top - a.bottom, 8);
      } else {
        expect(b.top, a.top);
        expect(b.width, a.width);
        expect(b.left - a.right, 8);
      }
    }

    testWidgets('AC24: RU, 320: edit and cancel stacked', (t) async {
      await openCard(t, json(inOneMinute()),
          lang: 'ru', size: const Size(320, 568));
      final l = l10n('ru');
      expectPair(t, l.appt_edit, l.appt_cancel, stacked: true);
      for (final text in [l.appt_edit, l.appt_cancel]) {
        expect(t.getSize(inSheet(text)).width, lessThan(280));
      }
    });

    for (final lang in ['ru', 'en']) {
      for (final status in ['completed', 'no_show']) {
        testWidgets('AC25: 320, $lang, $status', (t) async {
          await openCard(t, json(clock.now(), status: status),
              lang: lang, size: const Size(320, 568));
          final l = l10n(lang);
          expectPair(t, l.appt_back_to_scheduled,
              status == 'completed' ? l.appt_no_show : l.appt_complete,
              stacked: true);
        });
      }
    }

    for (final status in ['scheduled', 'completed', 'no_show']) {
      testWidgets('AC26: AZ, 393: pairs as before, $status', (t) async {
        await openCard(t,
            json(clock.now().subtract(const Duration(hours: 1)), status: status));
        final l = l10n('az');
        final pairs = switch (status) {
          'scheduled' => [
              (l.appt_complete, l.appt_no_show),
              (l.appt_edit, l.appt_cancel),
            ],
          'completed' => [(l.appt_back_to_scheduled, l.appt_no_show)],
          _ => [(l.appt_back_to_scheduled, l.appt_complete)],
        };
        for (final (a, b) in pairs) {
          expectPair(t, a, b, stacked: false);
        }
      });
    }

    // The computed width of a button must follow its real layout.
    for (final dark in [false, true]) {
      testWidgets('rule 22: halves exactly while both labels fit, dark: $dark',
          (t) async {
        await openCard(t, json(clock.now(), status: 'completed'),
            lang: 'ru', dark: dark, size: const Size(320, 852));
        final l = l10n('ru');
        final labels = [l.appt_back_to_scheduled, l.appt_no_show];
        RenderBox box(String text) => t.renderObject<RenderBox>(find
            .ancestor(of: inSheet(text), matching: find.byType(Container))
            .first);
        final seen = <bool>{};
        for (var width = 380.0; width <= 420; width++) {
          t.view.physicalSize = Size(width, 852);
          await t.pumpAndSettle();
          final half = (width - 40 - 8) / 2;
          final need = labels
              .map((s) => box(s).getMaxIntrinsicWidth(double.infinity))
              .reduce((a, b) => a > b ? a : b);
          final halves = box(labels.first).size.width == half;
          seen.add(halves);
          // Dark has no border: up to 2 px of slack is counted anyway.
          if (halves) {
            expect(need, lessThanOrEqualTo(half), reason: '$width');
          } else {
            expect(need + 2, greaterThan(half), reason: '$width');
          }
        }
        expect(seen, {true, false});
      });
    }

    for (final lang in langs) {
      for (final (status, shift) in [
        ('scheduled', -1),
        ('scheduled', 1),
        ('completed', -1),
        ('no_show', -1),
        ('cancelled', -1),
      ]) {
        testWidgets('AC27: 320, ×2, $lang, $status, ${shift}d', (t) async {
          useTextScale(t, 2);
          await openCard(
              t, json(clock.now().add(Duration(days: shift)), status: status),
              lang: lang, size: const Size(320, 568));
          final l = l10n(lang);
          // Only the buttons: the client's name in the head has its own «…».
          for (final text in [
            l.appt_complete,
            l.appt_no_show,
            l.appt_edit,
            l.appt_cancel,
            l.appt_back_to_scheduled,
          ]) {
            for (final e in inSheet(text).evaluate()) {
              final p = t.renderObject<RenderParagraph>(find.descendant(
                  of: find.byWidget(e.widget),
                  matching: find.byType(RichText)));
              expect(p.didExceedMaxLines, isFalse, reason: text);
              expect(p.overflow, isNot(TextOverflow.ellipsis), reason: text);
              expect(
                  p.size.height,
                  greaterThanOrEqualTo(p.getMaxIntrinsicHeight(p.size.width)),
                  reason: text);
            }
          }
          expect(t.takeException(), isNull);
        });
      }
    }
  });
}
