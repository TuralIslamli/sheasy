// TECH-124, TECH-132: the look fixes of batch 9.
import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/confirm_dialog.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/auth/presentation/email_entry_screen.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/home/presentation/unclosed_screen.dart';
import 'package:sheasy/features/home/presentation/widgets/unclosed_block.dart';
import 'package:sheasy/features/online_booking/presentation/online_booking_screen.dart';
import 'package:sheasy/features/online_booking/presentation/widgets/buffer_picker.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';
import 'package:sheasy/features/services/presentation/service_edit_sheet.dart';
import 'package:sheasy/features/settings/presentation/email_change_screen.dart';
import 'package:sheasy/features/settings/presentation/settings_screen.dart';
import 'package:sheasy/features/splash/splash_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../core/api/fake_backend.dart';
import '../core/widgets/visual_check.dart';
import '../test_me.dart';
import 'auth/auth_harness.dart';
import 'calendar/appointments_harness.dart';
import 'home/unclosed_block_test.dart' show UnclosedServer, many;
import 'online_booking/online_booking_harness.dart' show meJson;
import 'schedule/schedule_harness.dart' show ScheduleApi;
import 'schedule/special_day_harness.dart' show openDate, sunday, toggleWorking;
import 'settings/account_test.dart' show AccountApi, pumpAccount;

AppTokens _tokens(bool dark) => dark ? AppTokens.dark : AppTokens.light;

FakeBackend _me({bool enabled = true}) => FakeBackend((o) async => (
      200,
      meJson(testMe.copyWith(
          profile: testMe.profile.copyWith(bookingEnabled: enabled)))
    ));

Finder get _switch => find.byType(Switch);

void _expectSwitch(WidgetTester t, {required bool dark, required bool on}) {
  final c = _tokens(dark);
  final enabled = t.widget<Switch>(_switch).onChanged != null;
  final outline = on
      ? Colors.transparent
      : enabled
          ? c.textSecondary
          : c.borderStrong;
  expect(
      _switch,
      paints
        ..rrect(color: on ? c.accentFill : c.borderStrong, style: PaintingStyle.fill)
        ..rrect(color: outline, style: PaintingStyle.stroke, strokeWidth: 1)
        ..rrect(color: c.textOnAccent, style: PaintingStyle.fill));
}

/// The font family of every piece of text on the screen, with the text.
/// Icons are glyphs of their own fonts in the private use area.
Set<(String, String?)> _fonts(WidgetTester t) {
  final found = <(String, String?)>{};
  void visit(InlineSpan span, TextStyle? parent) {
    if (span is! TextSpan) return;
    final style = parent?.merge(span.style) ?? span.style;
    final text = span.text ?? '';
    if (text.trim().isNotEmpty &&
        !text.runes.every((r) => r >= 0xE000 && r <= 0xF8FF)) {
      found.add((text, style?.fontFamily));
    }
    for (final child in span.children ?? const <InlineSpan>[]) {
      visit(child, style);
    }
  }

  void walk(RenderObject o) {
    if (o is RenderParagraph) visit(o.text, null);
    if (o is RenderEditable && o.text != null) visit(o.text!, null);
    o.visitChildren(walk);
  }

  walk(t.binding.renderViews.first);
  return found;
}

void _expectInter(WidgetTester t, List<String> mustSee) {
  final fonts = _fonts(t);
  for (final text in mustSee) {
    expect(fonts.any((f) => f.$1.contains(text)), isTrue, reason: 'no «$text»');
  }
  expect([
    for (final f in fonts)
      if (!(f.$2 ?? '').startsWith('Inter_')) f
  ], isEmpty);
}

void main() {
  setUpAll(initBakuTime);

  for (final dark in [false, true]) {
    final theme = dark ? 'dark' : 'light';

    group('the switch looks the same everywhere, $theme', () {
      testWidgets('«Online qeyd»', (t) async {
        for (final on in [true, false]) {
          await t.pumpWidget(const SizedBox());
          await pumpAuth(t, _me(enabled: on),
              home: const OnlineBookingScreen(), dark: dark);
          _expectSwitch(t, dark: dark, on: on);
        }
        await drain(t);
      });

      testWidgets('the service sheet', (t) async {
        await pumpAuth(t, FakeBackend((o) async => (200, {'items': <Object>[]})),
            dark: dark,
            size: const Size(390, 1000),
            home: Scaffold(
                body: Builder(
                    builder: (context) => TextButton(
                        onPressed: () => showServiceEditSheet(context),
                        child: const Text('open')))));
        await t.tap(find.text('open'));
        await settle(t);
        _expectSwitch(t, dark: dark, on: true);
        await t.tap(_switch);
        await settle(t);
        _expectSwitch(t, dark: dark, on: false);
        await drain(t);
      });

      testWidgets('the date editor and its common break', (t) async {
        await openDate(t, ScheduleApi(), sunday, dark: dark);
        _expectSwitch(t, dark: dark, on: false);
        await toggleWorking(t);
        _expectSwitch(t, dark: dark, on: true);
        await drain(t);
      });

      testWidgets('the profile', (t) async {
        for (final on in [true, false]) {
          final me = testMe.copyWith(
              profile: testMe.profile.copyWith(
                  address: 'Təbriz küç. 12',
                  addressVisibility: on ? 'public' : 'after_booking'));
          await t.pumpWidget(const SizedBox());
          await pumpAuth(t, FakeBackend((o) async => (200, me.toJson())),
              home: const ProfileEditScreen(),
              me: me,
              dark: dark,
              size: const Size(390, 1400));
          _expectSwitch(t, dark: dark, on: on);
        }
        await drain(t);
      });

      testWidgets('not available', (t) async {
        await pumpAuth(t, _me(), dark: dark,
            home: const Scaffold(body: Switch(value: false, onChanged: null)));
        _expectSwitch(t, dark: dark, on: false);
        await drain(t);
      });
    });

    testWidgets('the support link is underlined in its own colour, $theme',
        (t) async {
      await pumpAccount(t, AccountApi(),
          home: const EmailChangeScreen(), dark: dark);
      await t.enterText(find.byType(TextField), 'new@sheasy.az');
      await settle(t, 2);
      final l = lookupAppLocalizations(const Locale('az'));
      await t.tap(find.text(l.email_send_code));
      await settle(t);
      final style = t
          .widget<Text>(find.textContaining('support@sheasy.az'))
          .style!;
      expect(style.decoration, TextDecoration.underline);
      expect(style.color, _tokens(dark).textAccent);
      expect(style.decorationColor, _tokens(dark).textAccent);
      await drain(t);
    });

    testWidgets('the e-mail and the name hints are textSecondary, $theme',
        (t) async {
      for (final home in const [
        EmailEntryScreen(initialEmail: ''),
        ProfileEditScreen(),
      ]) {
        await t.pumpWidget(const SizedBox());
        await pumpAuth(t, _me(), home: home, dark: dark);
        final field = t.widget<TextField>(find.byType(TextField).first);
        expect(field.decoration!.hintStyle!.color, _tokens(dark).textSecondary);
      }
      await drain(t);
    });
  }

  for (final (lang, none) in [('az', 'Yoxdur'), ('ru', 'Нет'), ('en', 'None')]) {
    for (final width in [320.0, 393.0]) {
      testWidgets('the break: two rows of three, 88 × 44 ($lang, $width)',
          (t) async {
        await pumpAuth(t, _me(),
            home: const OnlineBookingScreen(),
            size: Size(width, 1200),
            locale: Locale(lang));
        await loadInter(t);
        final chips = find.descendant(
            of: find.byType(BufferPicker),
            matching: find.byType(AnimatedContainer));
        expect(chips, findsNWidgets(6));
        expect(find.descendant(of: chips.first, matching: find.text(none)),
            findsOneWidget);
        final r = [for (var i = 0; i < 6; i++) t.getRect(chips.at(i))];
        for (final chip in r) {
          expect(chip.width, inInclusiveRange(88, 100));
          expect(chip.height, 44);
        }
        for (final row in [r.sublist(0, 3), r.sublist(3)]) {
          expect({for (final chip in row) chip.top}, hasLength(1));
          expect(row[1].left - row[0].right, 8);
          expect(row[2].left - row[1].right, 8);
        }
        expect(r[3].top - r[0].bottom, 8);
        await drain(t);
      });
    }
  }

  // TECH-132 П1.
  for (final (width, rows) in [(393.0, 2), (320.0, 3)]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('«Müddət» is a row of chips that wraps ($width, ×$scale)',
          (t) async {
        useTextScale(t, scale);
        await pumpAuth(t, _me(),
            home: const Scaffold(body: ServiceEditSheet()),
            size: Size(width, 1600));
        await loadInter(t);
        final wrap = find.byType(Wrap);
        final chips = find.descendant(of: wrap, matching: find.byType(InkWell));
        expect(chips, findsNWidgets(6));
        final r = [for (var i = 0; i < 6; i++) t.getRect(chips.at(i))];
        for (var i = 0; i < 6; i++) {
          final label = t.getRect(
              find.descendant(of: chips.at(i), matching: find.byType(Text)));
          expect(r[i].width, lessThan(width - 2 * AppSpace.s5));
          expect(r[i].height, scale == 1 ? 44 : greaterThanOrEqualTo(44));
          // The border is 1.
          expect(label.left - r[i].left, moreOrLessEquals(17));
          expect(r[i].right - label.right, moreOrLessEquals(17));
        }
        expectNotCut(t, wrap);
        if (scale == 1) expect({for (final chip in r) chip.top}, hasLength(rows));
        expect(r[1].left - r[0].right, 8);
        await drain(t);
      });
    }
  }

  // TECH-132 П2.
  testWidgets('the splash: the wordmark as on sign-in, the rest in Inter',
      (t) async {
    final semantics = t.ensureSemantics();
    await pumpAuth(t, _me(), home: SplashScreen(onComplete: () {}));
    await settle(t, 10);
    final word = t.widget<Text>(find.text('sheasy')).style!;
    expect(word.fontFamily, 'BricolageGrotesque_800');
    expect((word.fontWeight, word.fontSize, word.letterSpacing),
        (FontWeight.w800, 44, -1));
    expect(word.color, Colors.white);
    expect(word.shadows, hasLength(1));
    final rest = _fonts(t).where((f) => f.$1 != 'sheasy');
    final slogan = upperFor(t.element(find.text('sheasy')),
        lookupAppLocalizations(const Locale('az')).auth_slogan);
    expect(rest.map((f) => f.$1), unorderedEquals([slogan, 'v 1.0.0']));
    expect(rest.map((f) => f.$2), everyElement(startsWith('Inter_')));
    // The name is read once, by the icon.
    expect(find.bySemanticsLabel('Sheasy\n$slogan\nv 1.0.0'), findsOneWidget);
    semantics.dispose();
    await drain(t);
  });

  for (final width in [390.0, 393.0]) {
    for (final (what, home) in [
      ('Home', HomeScreen(clock: DateTime.utc(2026, 12, 22, 5))),
      ('Calendar', CalendarScreen(clock: DateTime.utc(2026, 12, 22, 5))),
    ]) {
      testWidgets('$what, $width: the labels keep 6 from the call button',
          (t) async {
        await pumpScreen(t,
            api: AppointmentsApi([
              // «10:00 – 10:45» is wider than «11:11 – 11:56».
              for (final (id, h, m) in [('a', 6, 0), ('b', 7, 11), ('c', 9, 0)])
                appt(
                    id: id,
                    startsAt: DateTime.utc(2026, 12, 22, h, m).toIso8601String(),
                    endsAt:
                        DateTime.utc(2026, 12, 22, h, m + 45).toIso8601String()),
            ]),
            home: home,
            size: Size(width, 1600),
            overrides: [bookedMe]);
        await loadInter(t);
        final cards = find.byType(AppointmentCard);
        expect(cards, findsNWidgets(3));
        for (var i = 0; i < 3; i++) {
          Finder of(Finder f) => find.descendant(of: cards.at(i), matching: f);
          final call = t.getRect(of(find.byKey(const ValueKey('contact_call'))));
          final labels = t.getRect(of(find.byType(Wrap)));
          expect(call.left - labels.right, 6);
          expect(t.getSize(cards.at(i)).height, _cardHeight);
        }
        await drain(t);
      });
    }
  }

  group('every text is in Inter', () {
    Future<void> pumpHome(WidgetTester t) async {
      final s = UnclosedServer([
        ...many(5),
        appt(
            id: 'next',
            startsAt: '2026-12-22T09:00:00Z',
            endsAt: '2026-12-22T09:45:00Z'),
      ]);
      await pumpScreen(t,
          api: AppointmentsApi([]),
          size: const Size(390, 1600),
          scaffold: false,
          home: const MainShell(),
          overrides: [
            bookedMe,
            secureCacheProvider.overrideWithValue(s.cache),
            apiClientProvider.overrideWith((ref) => buildApiDio(
                  store: ref.watch(sessionStoreProvider),
                  onSessionExpired: () async {},
                  adapter: s.fake,
                  debug: false,
                )),
          ]);
      await settle(t);
    }

    void test(String name, Future<void> Function(WidgetTester t) body) =>
        testWidgets(name, (t) async {
          await withClock(
              Clock.fixed(DateTime.utc(2026, 12, 22, 7)), () => body(t));
          await drain(t);
        });

    test('Home, the unclosed block, the message, «Hamısı»', (t) async {
      await pumpHome(t);
      expect(find.byType(UnclosedBlock), findsOneWidget);
      expect(find.byType(AppointmentCard), findsOneWidget);
      _expectInter(t, ['Tamamlandı', 'Könül Rəhimova', 'Hamısı (5)']);
      await t.tap(find.byType(FilledButton).first);
      await settle(t);
      expect(find.byType(SnackBar), findsOneWidget);
      _expectInter(t, ['+20', 'Geri al']);
      await t.tap(find.textContaining('Hamısı'));
      await settle(t);
      expect(find.byType(UnclosedScreen), findsOneWidget);
      _expectInter(t, ['Bağlanmamış qeydlər', 'Tamamlandı']);
    });

    test('the appointment sheet and a dialog', (t) async {
      await pumpHome(t);
      await t.tap(find.byType(AppointmentCard));
      await settle(t);
      expect(find.byType(AppointmentDetailSheet), findsOneWidget);
      _expectInter(t, ['Manikür']);
      final l = lookupAppLocalizations(const Locale('az'));
      await t.tap(find.text(l.appt_cancel));
      await settle(t);
      expect(find.byType(ConfirmDialog), findsOneWidget);
      _expectInter(t, [l.appt_cancel_confirm, l.appt_cancel_body]);
    });

    test('the appointment form', (t) async {
      await pumpHome(t);
      showAppointmentForm(t.element(find.byType(HomeScreen)));
      await settle(t);
      final fields = find.descendant(
          of: find.byType(AppointmentFormSheet), matching: find.byType(TextField));
      await t.enterText(fields.first, 'Leyla');
      await settle(t);
      _expectInter(t, ['Leyla', 'Saxla', 'Müddət']);
    });

    test('Settings', (t) async {
      await pumpAuth(t, _me(),
          home: const Scaffold(body: SettingsScreen()),
          size: const Size(390, 1600));
      _expectInter(t, ['Xidmətlər', 'Dil']);
      await t.tap(find.text('Dil'));
      await settle(t);
      _expectInter(t, ['Русский']);
    });

    // The plain Material widgets take the style from the theme alone.
    for (final dark in [false, true]) {
      test('text styled by the theme, dark: $dark', (t) async {
        await pumpAuth(t, _me(), dark: dark,
            home: Scaffold(
              appBar: AppBar(title: const Text('title')),
              body: Column(children: [
                const Text('body'),
                TextButton(onPressed: () {}, child: const Text('button')),
                const ListTile(title: Text('tile'), subtitle: Text('under')),
                const TextField(
                    maxLength: 5,
                    decoration:
                        InputDecoration(labelText: 'label', helperText: 'help')),
              ]),
            ));
        _expectInter(
            t, ['title', 'body', 'button', 'tile', 'under', 'label', 'help', '0/5']);
        final texts = Theme.of(t.element(find.text('body'))).textTheme;
        // The font file is chosen by the weight: 500 is not drawn as 400.
        expect(texts.labelLarge!.fontFamily, 'Inter_500');
        expect(texts.bodyMedium!.fontFamily, 'Inter_regular');
        expect(texts.bodyMedium!.color, isNotNull);
      });
    }
  });
}

/// As before the gap was added.
const _cardHeight = 133.0;
