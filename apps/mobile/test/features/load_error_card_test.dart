// TECH-168: a screen that did not load shows the shared error card at the top;
// TECH-172 rule 2: «Təqvim» shows it under the calendar.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_cell.dart';
import 'package:sheasy/features/clients/presentation/client_detail_screen.dart';
import 'package:sheasy/features/onboarding/presentation/hours_step.dart';
import 'package:sheasy/features/online_booking/presentation/online_booking_screen.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';
import 'package:sheasy/features/settings/presentation/account_email_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../core/api/fake_backend.dart';
import '../core/widgets/visual_check.dart';
import '../test_me.dart';
import 'auth/auth_harness.dart';
import 'calendar/appointments_harness.dart' show appt, closedWeek;
import 'clients/clients_test.dart' show client;
import 'online_booking/online_booking_harness.dart' show meJson;

const _me = '/v1/me', _client = '/v1/clients/c1', _days = '/v1/appointments';

/// The screen, the request it needs, the gap from its header to the card and
/// what it shows when loaded.
final _screens = <String, (Widget, String, double, Finder)>{
  'client card': (
    const ClientDetailScreen(clientId: 'c1'),
    _client,
    AppSpace.s2,
    find.text('Leyla')
  ),
  'online booking': (
    const OnlineBookingScreen(),
    _me,
    AppSpace.screenX,
    find.byType(Switch)
  ),
  'profile': (
    const ProfileEditScreen(),
    _me,
    AppSpace.screenX,
    find.byType(TextField)
  ),
  'account e-mail': (
    const AccountEmailScreen(),
    _me,
    AppSpace.screenX,
    find.text(onboardedMe.email)
  ),
};

/// [how] fails the first GET of the screen; null: everything is there.
class _Api {
  _Api(this.how);
  String? how;

  /// Set → the answers wait for it.
  Completer<void>? hold;

  late final fake = FakeBackend((o) async {
    await hold?.future;
    switch (how) {
      case '500':
        return (500, err('INTERNAL'));
      case '429':
        return (429, err('RATE_LIMITED'));
      case 'range':
        return (
          400,
          {
            ...err('VALIDATION_ERROR'),
            'details': {
              'fields': [
                {'field': 'to', 'code': 'range_too_large'}
              ]
            }
          }
        );
      case 'offline':
        throw DioException.connectionError(requestOptions: o, reason: 'x');
    }
    return switch (o.uri.path) {
      _me => (200, meJson(onboardedMe)),
      _client => (200, client('c1', 'Leyla')),
      '$_client/appointments' => (
          200,
          {'items': <Object>[], 'page': 0, 'size': 100, 'totalItems': 0}
        ),
      '/v1/me/working-hours' => (200, {'days': closedWeek}),
      _days when o.uri.queryParameters['status'] == null => (
          200,
          {
            'items': [
              appt(
                  id: 'a1',
                  startsAt: '2026-12-23T08:00:00Z',
                  endsAt: '2026-12-23T08:45:00Z')
            ]
          }
        ),
      _ => (200, {'items': <Object>[]}),
    };
  });
}

Future<void> _open(WidgetTester t, _Api api, Widget home,
    {String lang = 'az',
    double width = 393,
    double height = 852,
    double scale = 1,
    bool dark = false}) async {
  useTextScale(t, scale);
  await pumpAuth(t, api.fake,
      home: home,
      dark: dark,
      locale: Locale(lang),
      size: Size(width, height),
      overrides: [
        // The real one: the screens of the account load it.
        meProvider.overrideWith((ref) => apiCall(() async {
              final r = await ref
                  .watch(apiClientProvider)
                  .get<Map<String, dynamic>>(_me);
              return MeResponse.fromJson(r.data!);
            })),
      ]);
  await loadInter(t);
  await settle(t);
}

/// Every line of [text] has its middle in the middle of [box]; returns how many.
int _centredLines(WidgetTester t, Finder text, Rect box) {
  final p = t.renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)));
  final s = p.text.toPlainText();
  final lines = <int, Rect>{};
  for (var i = 0; i < s.length; i++) {
    if (s[i] == ' ') continue;
    final b = p
        .getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1))
        .single
        .toRect()
        .shift(p.localToGlobal(Offset.zero));
    lines.update(b.top.round(), (r) => r.expandToInclude(b), ifAbsent: () => b);
  }
  for (final r in lines.values) {
    expect(r.center.dx, closeTo(box.center.dx, 1), reason: '«$s» $r');
  }
  return lines.length;
}

void _expectCard(WidgetTester t, String title, String retry, double top,
    double width, {required bool dark, double? under}) {
  final card = t.getRect(find.byType(StateMessage));
  final header = find.byType(AppBar);
  final from = under ??
      (header.evaluate().isEmpty ? 56.0 : t.getRect(header).bottom);
  expect(card.top, from + top);
  expect((card.left, card.right), (20, width - 20));

  final text = t.getRect(find.text(title));
  expect(text.left, greaterThanOrEqualTo(44));
  expect(text.right, lessThanOrEqualTo(width - 44));
  _centredLines(t, find.text(title), card);

  final icon = find.descendant(
      of: find.byType(StateMessage), matching: find.byIcon(LucideIcons.wifiOff));
  expectIconCircle(t, icon, dark ? AppTokens.dark.statusError : AppTokens.light.statusError,
      dark ? AppTokens.dark.statusErrorSubtle : AppTokens.light.statusErrorSubtle,
      dark: dark, size: 64, iconSize: 28);
  final circle = t.getRect(
      find.ancestor(of: icon, matching: find.byType(Container)).first);
  expect(circle.top - card.top, 33); // with the border
  expect(text.top - circle.bottom, closeTo(16, .01));

  final button = t.getRect(find.bySubtype<FilledButton>());
  expect(find.ancestor(of: find.text(retry), matching: find.bySubtype<FilledButton>()),
      findsOneWidget);
  expect((button.left, button.right), (card.left + 25, card.right - 25));
  expect(button.height, greaterThanOrEqualTo(56));
  expect(button.top - text.bottom, closeTo(20, .01));
  expect(card.bottom - button.bottom, closeTo(33, .01));
  expect(find.bySubtype<TextButton>(), findsNothing);
  expectNotCut(t, find.byType(StateMessage));
  expect(t.takeException(), isNull);
}

/// What «Təqvim» says when the day did not load (rule 2.4).
String _calendarTitle(AppLocalizations l, String how) => switch (how) {
      'offline' => l.err_network,
      'range' => l.err_range_too_large,
      _ => l.cal_error_title,
    };

void main() {
  setUpAll(initBakuTime);

  for (final MapEntry(key: name, value: (home, path, top, loaded))
      in _screens.entries) {
    for (final how in ['500', '429', 'offline']) {
      // «Onlayn qeyd» names only the missing network.
      String title(AppLocalizations l) => switch (how) {
            'offline' => l.err_network,
            '429' when name != 'online booking' => l.err_rate_limited_wait,
            _ => l.cal_error_title,
          };

      for (final lang in ['az', 'ru', 'en']) {
        for (final width in [320.0, 375.0, 393.0]) {
          testWidgets('168-AC1–AC3: $name, $how, $lang, $width', (t) async {
            final l = lookupAppLocalizations(Locale(lang));
            for (final scale in [1.0, 1.5, 2.0]) {
              for (final dark in [false, true]) {
                await _open(t, _Api(how), home,
                    lang: lang, width: width, scale: scale, dark: dark);
                _expectCard(t, title(l), l.retry, top, width, dark: dark);
                if (scale == 1 && width == 393 && how == '500') {
                  expect(t.getSize(find.byType(StateMessage)).height,
                      closeTo(245, 2));
                }
                await drain(t);
              }
            }
          });
        }
      }

      testWidgets('168-AC4: $name, $how: one request, then the data', (t) async {
        final l = lookupAppLocalizations(const Locale('az'));
        final api = _Api(how);
        await _open(t, api, home);
        expect(loaded, findsNothing);
        final before = api.fake.count(path);
        api.how = null;
        await t.tap(find.text(l.retry));
        await t.tap(find.text(l.retry), warnIfMissed: false);
        await settle(t);
        expect(api.fake.count(path), before + 1);
        expect(loaded, findsWidgets);
        expect(find.byType(StateMessage), findsNothing);
        await drain(t);
      });
    }

    testWidgets('168-AC1: $name: a card higher than the screen scrolls',
        (t) async {
      await _open(t, _Api('429'), home,
          lang: 'ru', width: 320, height: 400, scale: 2);
      expect(t.takeException(), isNull);
      double end() => t.getRect(find.byType(StateMessage)).bottom + 20;
      expect(end(), greaterThan(400));
      await t.dragFrom(const Offset(160, 200), const Offset(0, -900));
      await settle(t);
      expect(end(), lessThanOrEqualTo(400));
      await drain(t);
    });
  }

  testWidgets('168-AC5: first sign-in, the week did not load: 20 to the note',
      (t) async {
    await _open(
        t,
        _Api(null),
        HoursStep(
            onDone: () {},
            onBack: () {},
            saved: null,
            loadError: const ApiError('INTERNAL')));
    final note = find
        .ancestor(of: find.byIcon(LucideIcons.info), matching: find.byType(Container))
        .first;
    expect(t.getRect(note).top - t.getRect(find.byType(StateMessage)).bottom, 20);
    await drain(t);
  });

  for (final dark in [false, true]) {
    testWidgets('168-AC6: «Profil» scrolled: the header keeps its colour, '
        'dark: $dark', (t) async {
      await _open(t, _Api(null), const ProfileEditScreen(),
          height: 500, dark: dark);
      Color painted() => t
          .renderObjectList<RenderPhysicalModel>(find.descendant(
              of: find.byType(AppBar), matching: find.byType(PhysicalModel)))
          .first
          .color;
      final screen = (dark ? AppTokens.dark : AppTokens.light).bgScreen;
      expect(painted(), screen);
      final top = t.getTopLeft(find.byType(TextField).first).dy;
      await t.drag(find.byType(TextField).first, const Offset(0, -300));
      await settle(t);
      expect(t.getTopLeft(find.byType(TextField, skipOffstage: false).first).dy,
          lessThan(top));
      expect(painted(), screen);
      await drain(t);
    });
  }

  testWidgets('168-AC7: both lines of the button are centred', (t) async {
    for (final lang in ['az', 'ru', 'en']) {
      final l = lookupAppLocalizations(Locale(lang));
      await _open(t, _Api('500'), const ProfileEditScreen(),
          lang: lang, width: 320, scale: 2);
      final label = find.text(l.retry);
      final lines = _centredLines(t, label, t.getRect(label));
      if (lang == 'az') expect(lines, 2);
      await drain(t);
    }
  });

  group('TECH-172 rule 2: «Təqvim»', () {
    final az = lookupAppLocalizations(const Locale('az'));
    final calendar = find.byType(CalendarScreen);
    Finder inCalendar(Finder f) => find.descendant(of: calendar, matching: f);
    final card = inCalendar(find.byType(StateMessage));
    final button = inCalendar(find.bySubtype<FilledButton>());

    for (final how in ['500', 'offline']) {
      for (final lang in ['az', 'ru', 'en']) {
        for (final width in [320.0, 375.0, 393.0]) {
          testWidgets('172-AC10: $how, $lang, $width', (t) async {
            final l = lookupAppLocalizations(Locale(lang));
            for (final scale in [1.0, 2.0]) {
              for (final dark in [false, true]) {
                await _open(t, _Api(how), const Scaffold(body: CalendarScreen()),
                    lang: lang, width: width, height: 1000, scale: scale, dark: dark);
                final title = _calendarTitle(l, how);
                _expectCard(t, title, l.cal_retry, 16, width,
                    dark: dark,
                    under: t.getRect(find.byType(CalendarCard)).bottom);
                if (scale == 1 && width == 393 && lang == 'az') {
                  expect(t.getSize(card).height, closeTo(245, 2));
                }
                await drain(t);
              }
            }
          });
        }

        testWidgets('172-AC12: $how, $lang: the text and the button apart for the '
            'screen reader', (t) async {
          final semantics = t.ensureSemantics();
          final l = lookupAppLocalizations(Locale(lang));
          final title = _calendarTitle(l, how);
          for (final width in [320.0, 375.0, 393.0]) {
            for (final scale in [1.0, 2.0]) {
              for (final dark in [false, true]) {
                await _open(t, _Api(how), const Scaffold(body: CalendarScreen()),
                    lang: lang, width: width, height: 1000, scale: scale, dark: dark);
                final text = t.getSemantics(find.text(title));
                expect(text.label, title);
                expect(text, isNot(containsSemantics(hasTapAction: true)));
                final retry = t.getSemantics(find.text(l.cal_retry));
                expect(retry.id, isNot(text.id));
                expect(retry, containsSemantics(
                    label: l.cal_retry, isButton: true, hasTapAction: true));
                expect(retry.rect.height, greaterThanOrEqualTo(44));
                await drain(t);
              }
            }
          }
          semantics.dispose();
        });
      }

      for (final right in [false, true]) {
        testWidgets('172-AC11: $how, the ${right ? 'right' : 'left'} edge of the '
            'button', (t) async {
          final api = _Api(how);
          await _open(t, api, const Scaffold(body: CalendarScreen()));
          final box = t.getRect(card), before = api.fake.count(_days);
          final y = t.getCenter(find.text(az.cal_retry)).dy;
          expect(t.getSize(button).height, greaterThanOrEqualTo(56));
          await t.tapAt(Offset(right ? box.right - 27 : box.left + 27, y));
          await settle(t);
          expect(api.fake.count(_days), before + 1);
          await drain(t);
        });
      }
    }

    testWidgets('172-AC10: too many appointments: two lines, 268', (t) async {
      await _open(t, _Api('range'), const Scaffold(body: CalendarScreen()));
      _expectCard(t, az.err_range_too_large, az.cal_retry, 16, 393,
          dark: false, under: t.getRect(find.byType(CalendarCard)).bottom);
      expect(t.getSize(card).height, closeTo(268, 2));
      await drain(t);
    });

    for (final how in ['500', '429', 'offline', 'range']) {
      testWidgets('172-AC13: $how: the text; twice is one request; again an '
          'error, then the appointments', (t) async {
        final api = _Api(how);
        await _open(t, api, const Scaffold(body: CalendarScreen()));
        final title = find.text(_calendarTitle(az, how));
        final skeleton = inCalendar(find.byWidgetPredicate(
            (w) => '${w.runtimeType}' == '_DaySkeleton'));
        final retry = find.text(az.cal_retry);
        expect(title, findsOneWidget);
        for (final ok in [false, true]) {
          final before = api.fake.count(_days);
          final hold = api.hold = Completer();
          if (ok) api.how = null;
          final at = t.getCenter(retry);
          await t.tapAt(at);
          await t.tapAt(at);
          await settle(t);
          expect(api.fake.count(_days), before + 1);
          expect(skeleton, findsOneWidget);
          expect(title, findsNothing);
          api.hold = null;
          hold.complete();
          await settle(t);
          expect(skeleton, findsNothing);
          expect(card, findsNWidgets(ok ? 0 : 1));
          expect(title, findsNWidgets(ok ? 0 : 1));
          expect(inCalendar(find.byType(AppointmentCard)),
              findsNWidgets(ok ? 1 : 0));
        }
        await drain(t);
      });
    }

    /// The month in the app, on a phone with a status bar of 20.
    Future<_Api> openMonth(WidgetTester t, Size size,
        {double scale = 1, bool dark = false}) async {
      t.view.padding = const FakeViewPadding(top: 20);
      addTearDown(t.view.resetPadding);
      final api = _Api('500');
      await _open(t, api, const MainShell(),
          width: size.width, height: size.height, scale: scale, dark: dark);
      await t.tap(find.byKey(const ValueKey('nav_tab_calendar')));
      await settle(t);
      await t.ensureVisible(find.text(az.cal_show_month));
      await settle(t);
      await t.tap(find.text(az.cal_show_month));
      await settle(t);
      return api;
    }

    /// Scrolled to the end: the button is whole above the bottom bar.
    Future<void> toTheEnd(WidgetTester t) async {
      await t.dragFrom(t.getCenter(calendar), const Offset(0, -1500));
      await settle(t);
      final bar = t.getRect(find.byKey(const ValueKey('nav_tab_home')));
      expect(t.getRect(button).bottom, lessThanOrEqualTo(bar.top));
      expect(button.hitTestable(), findsOneWidget);
    }

    testWidgets('172-AC14: 320 × 568, text 200 %, month', (t) async {
      final api = await openMonth(t, const Size(320, 568), scale: 2);
      await toTheEnd(t);
      expect(t.getRect(button).top, greaterThanOrEqualTo(0));
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await settle(t);
        await t.tap(f);
        await settle(t);
      }

      await tap(find.bySemanticsLabel(az.a11y_next_month));
      expect(find.text('Yanvar 2027'), findsOneWidget);
      await tap(find.bySemanticsLabel(az.a11y_prev_month));
      expect(find.text('Dekabr 2026'), findsOneWidget);
      final day = find
          .byWidgetPredicate(
              (w) => w is DayCell && w.day == DateTime(2026, 12, 16))
          .last;
      await tap(day);
      expect(t.widget<DayCell>(day).isSelected, isTrue);
      await tap(find.text(az.cal_collapse));
      expect(find.text(az.cal_show_month), findsOneWidget);
      expect(api.fake.count(_days), greaterThan(0));
      expect(t.takeException(), isNull);
      await drain(t);
    });

    // The widths and text sizes the criteria leave out.
    for (final how in ['500', '429', 'offline', 'range']) {
      for (final (width, scale) in [
        (360.0, 1.0), (360.0, 1.5), (375.0, .8), (375.0, 1.5), (430.0, 1.0),
        (430.0, 2.0),
      ]) {
        testWidgets('172, QA: $how, ${width.toInt()} × 667, text $scale: the '
            'card is whole, one press is one request', (t) async {
          for (final lang in ['az', 'ru', 'en']) {
            final l = lookupAppLocalizations(Locale(lang));
            final api = _Api(how);
            await _open(t, api, const Scaffold(body: CalendarScreen()),
                lang: lang, width: width, height: 667, scale: scale,
                dark: lang == 'ru');
            final title = inCalendar(find.text(_calendarTitle(l, how)));
            await t.dragFrom(t.getCenter(calendar), const Offset(0, -1500));
            await settle(t);
            expect(card, findsOneWidget);
            expect(t.getRect(card).left, 20);
            expect(t.getRect(card).right, width - 20);
            expectNotCut(t, card);
            _centredLines(t, title, t.getRect(card));
            expect(t.getSize(button).height, greaterThanOrEqualTo(56));
            expect(t.getRect(button).bottom, lessThanOrEqualTo(667));
            final before = api.fake.count(_days);
            await t.tap(button);
            await settle(t);
            expect(api.fake.count(_days), before + 1);
            expect(card, findsOneWidget);
            expect(t.takeException(), isNull);
            await drain(t);
          }
        });
      }
    }

    for (final dark in [false, true]) {
      testWidgets('172-AC21: 375 × 667, month, dark: $dark', (t) async {
        final api = await openMonth(t, const Size(375, 667), dark: dark);
        await toTheEnd(t);
        final before = api.fake.count(_days);
        await t.tap(button);
        await settle(t);
        expect(api.fake.count(_days), before + 1);
        expect(t.takeException(), isNull);
        await drain(t);
      });
    }
  });
}
