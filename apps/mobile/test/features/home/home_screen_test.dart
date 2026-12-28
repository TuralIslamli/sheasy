import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/home/presentation/widgets/share_booking_banner.dart';
import 'package:sheasy/features/home/presentation/widgets/today_summary_card.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/widgets/visual_check.dart';
import '../../test_me.dart';
import '../calendar/appointments_harness.dart';

void main() {
  setUpAll(initBakuTime);

  // Thursday 5 Jun 2026, 13:00 Baku (= 09:00Z).
  // 13:00 Baku as an instant: the CI runner is in UTC, not Asia/Baku.
  final clock = DateTime.utc(2026, 6, 5, 9);

  Map<String, Object?> todayAppt(String id, int hourZ,
          {String status = 'scheduled', String price = '30.00'}) =>
      appt(
        id: id,
        startsAt: '2026-06-05T${hourZ.toString().padLeft(2, '0')}:00:00Z',
        endsAt: '2026-06-05T${(hourZ + 1).toString().padLeft(2, '0')}:00:00Z',
        status: status,
        priceAmount: price,
      );

  group('HomeScreen', () {
    testWidgets('renders greeting + master name (AZ, afternoon)',
        (tester) async {
      final api = AppointmentsApi([]);
      await pumpScreen(tester, api: api, home: HomeScreen(clock: clock));

      expect(find.text('Günortanız xeyir,'), findsOneWidget);
      expect(find.text('Əli M.'), findsOneWidget);
    });

    testWidgets('weekly card and notifications bell are gone', (tester) async {
      final api = AppointmentsApi([]);
      await pumpScreen(tester, api: api, home: HomeScreen(clock: clock));

      expect(find.text('Keçən həftə'), findsNothing);
      expect(find.bySemanticsLabel('Bildirişlər'), findsNothing);
    });

    testWidgets('Qeydlər counts non-cancelled, Məbləğ sums completed only',
        (tester) async {
      final api = AppointmentsApi([
        todayAppt('a1', 11, status: 'completed', price: '30.50'),
        todayAppt('a2', 13, price: '45.50'),
        todayAppt('a3', 15, status: 'cancelled', price: '99.00'),
        todayAppt('a4', 16, status: 'no_show', price: '20.00'),
      ]);
      await pumpScreen(tester, api: api, home: HomeScreen(clock: clock));

      expect(find.text('Qeydlər'), findsOneWidget);
      expect(find.text('Məbləğ'), findsOneWidget);
      // Three non-cancelled (scheduled, completed, no-show)...
      expect(find.text('3'), findsOneWidget);
      // ...but only the completed 30 is money (no-show and pending are not).
      final sum = find.descendant(
          of: find.byType(TodaySummaryCard), matching: find.textContaining('₼'));
      expect(tester.widget<Text>(sum).data, '30,50\u00a0₼');
    });

    testWidgets('pending list shows future scheduled appointments only',
        (tester) async {
      final api = AppointmentsApi([
        // 10:00Z = 14:00 Baku → future.
        appt(
          id: 'future',
          startsAt: '2026-06-05T10:00:00Z',
          endsAt: '2026-06-05T11:00:00Z',
          clientName: 'Gələcək Müştəri',
        ),
      ]);
      await pumpScreen(tester, api: api, home: HomeScreen(clock: clock));

      expect(find.text('Gözləyən qeydlər'), findsOneWidget);
      expect(find.byType(AppointmentCard), findsOneWidget);
      expect(find.text('Gələcək Müştəri'), findsOneWidget);
      expect(find.text('Bağlanmamış qeydlər'), findsNothing);
    });

    testWidgets('empty day shows the empty hint', (tester) async {
      final api = AppointmentsApi([]);
      await pumpScreen(tester, api: api, home: HomeScreen(clock: clock));

      expect(find.text('Bu gün qeyd yoxdur'), findsOneWidget);
      expect(find.text('«+» düyməsi ilə qeyd əlavə edin.'), findsOneWidget);
    });

    for (final (name, items, title) in [
      ('all over or closed', [
        todayAppt('a1', 5, status: 'completed'),
        todayAppt('a2', 6),
        todayAppt('a3', 7, status: 'no_show'),
        todayAppt('a4', 11, status: 'completed'),
        todayAppt('a5', 12, status: 'cancelled'),
      ], 'Gözləyən qeyd yoxdur'),
      ('only cancelled', [todayAppt('a1', 11, status: 'cancelled')],
          'Bu gün qeyd yoxdur'),
    ]) {
      testWidgets('TECH-80: nothing pending, $name', (tester) async {
        await pumpScreen(tester,
            api: AppointmentsApi(items), home: HomeScreen(clock: clock));
        // The past scheduled one sits above and pushes the empty state down.
        await tester.scrollUntilVisible(
            find.text('«+» düyməsi ilə qeyd əlavə edin.'), 300);
        expect(find.text(title), findsOneWidget);
        for (final other in ['Gözləyən qeyd yoxdur', 'Bu gün qeyd yoxdur']) {
          if (other != title) expect(find.text(other), findsNothing);
        }
      });
    }

    test('TECH-84 C-1: the «+» hint and the share text in three languages', () {
      for (final (lang, hint, share) in [
        ('az', '«+» düyməsi ilə qeyd əlavə edin.',
            'Müştərilər linklə özləri qeyd olunsun — qeydlər təqviminizdə görünəcək.'),
        ('ru', 'Добавьте запись кнопкой «+».',
            'Пусть клиенты записываются сами по ссылке — записи появятся в вашем календаре.'),
        ('en', 'Add one with the “+” button.',
            'Let clients book themselves via the link — bookings will appear in your calendar.'),
      ]) {
        final l = lookupAppLocalizations(Locale(lang));
        expect(l.home_empty_hint, hint);
        expect(l.home_share_body, share);
      }
    });

    testWidgets('share banner shows while profile.onlineBookingCount == 0',
        (tester) async {
      final api = AppointmentsApi([]);
      await pumpScreen(tester, api: api, home: HomeScreen(clock: clock));

      expect(find.byType(ShareBookingBanner), findsOneWidget);

      await tester.tap(find.text('Sonra'));
      await tester.pumpAndSettle();
      expect(find.byType(ShareBookingBanner), findsNothing);
    });

    for (final dark in [true, false]) {
      testWidgets('TECH-77: share banner colours and contrast, dark: $dark',
          (tester) async {
        await pumpScreen(tester,
            api: AppointmentsApi([]), home: HomeScreen(clock: clock), dark: dark);
        final l = lookupAppLocalizations(const Locale('az'));
        final banner = find.byType(ShareBookingBanner);
        final bg = (tester
                .widget<Container>(
                    find.descendant(of: banner, matching: find.byType(Container)).first)
                .decoration! as BoxDecoration)
            .color!;
        expect(bg, Color(dark ? 0x4D1C398E : 0xFFDBEAFE));
        final screen = Color(dark ? 0xFF030712 : 0xFFFFFFFF);
        for (final s in [l.home_share_title, l.home_share_body, l.later]) {
          final color = textColor(tester, find.text(s));
          expect(color, Color(dark ? 0xFFF3F4F6 : 0xFF111827), reason: s);
          expect(contrast(color, bg, screen), greaterThanOrEqualTo(4.5), reason: s);
        }
        // The button is as it was.
        final cta = find.text(l.home_share_cta);
        expect(boxColor(tester, cta), const Color(0xFF155DFC));
        expect(textColor(tester, cta), const Color(0xFFFFFFFF));
      });
    }

    for (final dark in [true, false]) {
      testWidgets('TECH-77 item 9: tile and empty day icons, dark: $dark',
          (tester) async {
        await pumpScreen(tester,
            api: AppointmentsApi([]), home: HomeScreen(clock: clock), dark: dark);
        final accent = Color(dark ? 0xFF51A2FF : 0xFF1A56DB);
        final accentBg = Color(dark ? 0x4D1C398E : 0xFFDBEAFE);
        expectIconCircle(tester, find.byIcon(LucideIcons.calendarCheck), accent, accentBg,
            dark: dark, size: 40, iconSize: 20);
        expectIconCircle(
            tester,
            find.byIcon(LucideIcons.wallet),
            Color(dark ? 0xFF10B981 : 0xFF047857),
            Color(dark ? 0x33004F3B : 0xFFD1FAE5),
            dark: dark,
            size: 40,
            iconSize: 20);
        expectIconCircle(tester, find.byIcon(LucideIcons.calendar), accent, accentBg,
            dark: dark, size: 64, iconSize: 28);
      });
    }

    for (final locale in AppLocalizations.supportedLocales) {
      for (final width in [320.0, 393.0]) {
        // The last one is TECH-135 5.7: booking is on, clients cannot book.
        for (final (ready, blocked) in [(true, false), (false, false), (false, true)]) {
          testWidgets(
              'TECH-77 item 11: banner buttons, $locale, $width, ready: $ready, blocked: $blocked',
              (tester) async {
            await pumpScreen(tester,
                api: AppointmentsApi([]),
                locale: locale,
                size: Size(width, 1200),
                // The side padding of Home.
                home: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: ShareBookingBanner(
                        ready: ready, blocked: blocked, onLater: () {}, onShare: () {}),
                  ),
                ));
            await loadInter(tester);
            final l = lookupAppLocalizations(locale);
            Finder button(String text) =>
                find.ancestor(of: find.text(text), matching: find.byType(GestureDetector)).first;
            final cta = button(blocked
                ? l.home_blocked_cta
                : ready
                    ? l.home_share_cta
                    : l.home_activate_cta);
            final later = button(l.later);
            expect(tester.getSize(cta).height, 44);
            expect(tester.getSize(later).height, 44);
            expect(tester.getTopLeft(later).dy, tester.getTopLeft(cta).dy);
            expect(tester.getTopLeft(later).dx, tester.getTopRight(cta).dx + 8);

            tester.platformDispatcher.textScaleFactorTestValue = 2;
            addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            final banner = find.byType(ShareBookingBanner);
            expectNotCut(tester, banner);
            for (final b in [cta, later]) {
              expect(tester.getSize(b).height, greaterThan(44));
              expect(tester.getTopRight(b).dx,
                  lessThanOrEqualTo(tester.getTopRight(banner).dx - 16));
            }
          });
        }
      }
    }

    testWidgets('share banner hidden when profile.onlineBookingCount > 0',
        (tester) async {
      final api = AppointmentsApi([]);
      await pumpScreen(
        tester,
        api: api,
        home: HomeScreen(clock: clock),
        overrides: [
          meProvider.overrideWith((ref) async => onboardedMe.copyWith(
              profile: onboardedMe.profile.copyWith(onlineBookingCount: 1))),
        ],
      );

      expect(find.byType(ShareBookingBanner), findsNothing);
    });

    testWidgets('share banner hides once a refreshed /v1/me reports a booking',
        (tester) async {
      var count = 0;
      await pumpScreen(
        tester,
        api: AppointmentsApi([]),
        home: HomeScreen(clock: clock),
        overrides: [
          meProvider.overrideWith((ref) async => onboardedMe.copyWith(
              profile:
                  onboardedMe.profile.copyWith(onlineBookingCount: count))),
        ],
      );
      expect(find.byType(ShareBookingBanner), findsOneWidget);

      count = 1;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byType(ShareBookingBanner), findsNothing);
    });

    testWidgets('resume on a new day re-reads /v1/me too', (tester) async {
      var count = 0;
      final clockN = ValueNotifier(clock);
      addTearDown(clockN.dispose);
      await pumpScreen(
        tester,
        api: AppointmentsApi([]),
        home: ValueListenableBuilder<DateTime>(
          valueListenable: clockN,
          builder: (_, c, __) => HomeScreen(clock: c),
        ),
        overrides: [
          meProvider.overrideWith((ref) async => onboardedMe.copyWith(
              profile:
                  onboardedMe.profile.copyWith(onlineBookingCount: count))),
        ],
      );
      expect(find.byType(ShareBookingBanner), findsOneWidget);

      count = 1;
      clockN.value = clock.add(const Duration(days: 1));
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byType(ShareBookingBanner), findsNothing);
    });

    testWidgets('pull-to-refresh re-reads /v1/me and hides the banner',
        (tester) async {
      var count = 0;
      await pumpScreen(
        tester,
        api: AppointmentsApi([]),
        home: HomeScreen(clock: clock),
        overrides: [
          meProvider.overrideWith((ref) async => onboardedMe.copyWith(
              profile:
                  onboardedMe.profile.copyWith(onlineBookingCount: count))),
        ],
      );
      expect(find.byType(ShareBookingBanner), findsOneWidget);

      count = 1;
      await tester.fling(
          find.byType(CustomScrollView).first, const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(find.byType(ShareBookingBanner), findsNothing);
    });

    // TECH-135 item 4: without the profile nobody is asked to share a link.
    testWidgets('no share banner when /v1/me fails (offline)',
        (tester) async {
      await pumpScreen(
        tester,
        api: AppointmentsApi([]),
        home: HomeScreen(clock: clock),
        overrides: [
          meProvider.overrideWith((ref) async => throw Exception('offline')),
        ],
      );
      expect(find.byType(ShareBookingBanner), findsNothing);
    });
  });

  group('MainShell', () {
    testWidgets('renders nav tabs + switches to Calendar', (tester) async {
      final api = AppointmentsApi([]);
      await pumpScreen(tester, api: api, home: const MainShell());

      expect(find.text('Əsas'), findsOneWidget);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(MainShell)),
      );
      expect(container.read(mainTabIndexProvider), 0);

      await tester.tap(find.byKey(const ValueKey('nav_tab_calendar')));
      await tester.pumpAndSettle();
      expect(container.read(mainTabIndexProvider), 1);
    });
  });
}
