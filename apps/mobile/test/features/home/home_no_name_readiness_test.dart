// TECH-69: Home for a master without a name (1) and without a working
// booking page (2).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/home/presentation/widgets/home_header.dart';
import 'package:sheasy/features/home/presentation/widgets/share_booking_banner.dart';
import 'package:sheasy/features/online_booking/presentation/online_booking_screen.dart';

import '../../core/api/fake_backend.dart';
import '../../test_me.dart';
import '../auth/auth_harness.dart';
import '../calendar/appointments_harness.dart';

FakeBackend _backend() => FakeBackend((o) async => (404, err('NOT_FOUND')));

final _notReady = onboardedMe.copyWith(
    bookingReadiness:
        const BookingReadiness(ready: false, missing: ['services']));

Future<void> _home(WidgetTester t, MeResponse Function() me,
    {String lang = 'az'}) async {
  await pumpScreen(t,
      api: AppointmentsApi([]),
      locale: Locale(lang),
      home: const HomeScreen(),
      overrides: [meProvider.overrideWith((ref) async => me())]);
  await settle(t, 8);
}

Finder _inHeader(Finder f) =>
    find.descendant(of: find.byType(HomeHeader), matching: f);

Future<void> _header(WidgetTester t, String lang, String? name) => pumpAuth(
      t,
      _backend(),
      locale: Locale(lang),
      me: onboardedMe.copyWith(
          profile: onboardedMe.profile.copyWith(displayName: name)),
      home: Scaffold(body: HomeHeader(now: DateTime(2026, 12, 22, 10))),
    );

void main() {
  for (final (lang, greeting) in [
    ('az', 'Sabahınız xeyir'),
    ('ru', 'Доброе утро'),
    ('en', 'Good morning'),
  ]) {
    testWidgets('no name ($lang): no comma, no empty line, person icon',
        (t) async {
      await _header(t, lang, null);
      expect(find.text(greeting), findsOneWidget);
      expect(_inHeader(find.byType(Text)), findsOneWidget);
      expect(_inHeader(find.byIcon(LucideIcons.user)), findsOneWidget);
      await drain(t);
    });

    testWidgets('with a name ($lang): as before', (t) async {
      await _header(t, lang, 'Əli M.');
      expect(find.text('$greeting,'), findsOneWidget);
      expect(find.text('Əli M.'), findsOneWidget);
      expect(find.text('Ə'), findsOneWidget);
      expect(_inHeader(find.byIcon(LucideIcons.user)), findsNothing);
      await drain(t);
    });
  }

  for (final (lang, title, cta) in [
    ('az', 'Müştərilər online yazıla bilmir', 'Səbəbinə bax'),
    ('ru', 'Клиенты не могут записаться онлайн', 'Узнать причину'),
    ('en', "Clients can't book online", 'See why'),
  ]) {
    // TECH-135 item 5: booking is on, so there is nothing to «activate».
    testWidgets('page not ready ($lang): the card says why', (t) async {
      await _home(t, () => _notReady, lang: lang);
      final card = find.byType(ShareBookingBanner);
      expect(find.descendant(of: card, matching: find.text(title)),
          findsOneWidget);
      await t.tap(find.descendant(of: card, matching: find.text(cta)));
      await settle(t, 8);
      expect(find.byType(OnlineBookingScreen), findsOneWidget);
      await drain(t);
    });
  }

  testWidgets('page ready: share card as before; «Sonra» hides it', (t) async {
    await _home(t, () => onboardedMe);
    expect(find.text('Online qeyd linkinizi paylaşın'), findsOneWidget);
    expect(find.text('Paylaş'), findsOneWidget);
    expect(find.text('Aktiv et'), findsNothing);
    await t.tap(find.text('Sonra'));
    await settle(t, 2);
    expect(find.byType(ShareBookingBanner), findsNothing);
    await drain(t);
  });

  // TECH-102: booking switched off by the master is not a thing to fix.
  MeResponse withMissing(List<String> missing) => onboardedMe.copyWith(
      bookingReadiness:
          BookingReadiness(ready: missing.isEmpty, missing: missing));

  testWidgets('AC12: only booking_disabled: no card', (t) async {
    await _home(t, () => withMissing(['booking_disabled']));
    expect(find.byType(ShareBookingBanner), findsNothing);
    await drain(t);
  });

  testWidgets('AC12: a step and booking_disabled: the card asks to activate',
      (t) async {
    await _home(t, () => withMissing(['services', 'booking_disabled']));
    expect(find.text('Online qeydi aktivləşdirin'), findsOneWidget);
    await drain(t);
  });

  testWidgets('AC13: switched off in «Online qeyd» and back: no card; on again: '
      'the card is back', (t) async {
    var me = onboardedMe;
    await _home(t, () => me);

    Future<void> visit(MeResponse after) async {
      // What the screen does after a saved switch: `meProvider` is re-read.
      final container =
          ProviderScope.containerOf(t.element(find.byType(HomeScreen)));
      Navigator.of(t.element(find.byType(HomeScreen))).push(
          MaterialPageRoute<void>(builder: (_) => const OnlineBookingScreen()));
      await settle(t, 8);
      me = after;
      container.invalidate(meProvider);
      Navigator.of(t.element(find.byType(OnlineBookingScreen))).pop();
      await settle(t, 8);
    }

    expect(find.byType(ShareBookingBanner), findsOneWidget);
    await visit(withMissing(['booking_disabled']));
    expect(find.byType(ShareBookingBanner), findsNothing);
    await visit(onboardedMe);
    expect(find.text('Online qeyd linkinizi paylaşın'), findsOneWidget);
    await drain(t);
  });

  testWidgets('back from «Online qeyd», the card re-reads /v1/me', (t) async {
    var me = _notReady;
    await _home(t, () => me);
    await t.tap(find.text('Səbəbinə bax'));
    await settle(t, 8);
    me = onboardedMe;
    Navigator.of(t.element(find.byType(OnlineBookingScreen))).pop();
    await settle(t, 8);
    expect(find.text('Paylaş'), findsOneWidget);
    await drain(t);
  });
}
