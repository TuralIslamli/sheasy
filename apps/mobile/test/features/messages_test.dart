// TECH-106: the message at the bottom of the screen. Tabs (AC1) are in
// bottom_inset_test.dart, sheets (AC13) in repeat_tap_test.dart, the changed
// row (AC7–AC11) in schedule/row_reveal_test.dart.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/navigation/sheasy_fab.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/core/widgets/message.dart';
import 'package:sheasy/features/auth/presentation/sign_in_screen.dart';
import 'package:sheasy/features/auth/presentation/widgets/social_sign_in_button.dart';
import 'package:sheasy/features/onboarding/presentation/hours_step.dart';
import 'package:sheasy/features/onboarding/presentation/name_step.dart';
import 'package:sheasy/features/onboarding/presentation/sector_step.dart';
import 'package:sheasy/features/onboarding/presentation/welcome_screen.dart';
import 'package:sheasy/features/onboarding/presentation/widgets/retry_snack.dart';
import 'package:sheasy/features/online_booking/presentation/online_booking_screen.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';
import 'package:sheasy/features/schedule/presentation/schedule_screen.dart';
import 'package:sheasy/features/settings/presentation/email_change_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../core/widgets/visual_check.dart';
import 'auth/auth_harness.dart';
import 'clients/clients_test.dart' as clients;
import 'online_booking/online_booking_harness.dart';

final _screensWithBlock = <String, Widget>{
  'sectors': SectorStep(onDone: () {}),
  'name': NameStep(onDone: (_) {}, onBack: () {}, initialName: 'Leyla'),
  'hours': HoursStep(onDone: () {}, onBack: () {}),
  'welcome': const WelcomeScreen(),
  'profile': const ProfileEditScreen(),
  'sign-in': const SignInScreen(),
};

const _otherScreens = <String, Widget>{
  'schedule': ScheduleScreen(),
  'online booking': OnlineBookingScreen(),
  'e-mail': EmailChangeScreen(),
};

ScaffoldMessengerState _messenger(WidgetTester t) =>
    t.state(find.byType(ScaffoldMessenger));

void _inset(WidgetTester t, double bottom, {double keyboard = 0}) {
  t.view.viewPadding = FakeViewPadding(bottom: bottom);
  t.view.padding = FakeViewPadding(bottom: keyboard > 0 ? 0 : bottom);
  t.view.viewInsets = FakeViewPadding(bottom: keyboard);
}

/// The message is 8 above the pinned block, and each of its buttons can be
/// pressed.
void _expectAboveBlock(WidgetTester t, {required double bottom, String? reason}) {
  final block = find.byType(PinnedBlock);
  expect(t.getRect(block).bottom, bottom, reason: reason);
  expect(messageBox(t).bottom, moreOrLessEquals(t.getRect(block).top - 8),
      reason: reason);
  final buttons = find.descendant(
      of: block,
      matching: find.byWidgetPredicate(
          (w) => w is ButtonStyleButton || w is SocialSignInButton));
  expect(buttons, findsAtLeast(1));
  expect(buttons.hitTestable(), findsNWidgets(buttons.evaluate().length),
      reason: reason);
}

/// The whole text is on the screen; the action, if any, is under a finger.
void _expectReadable(WidgetTester t, String reason) {
  final box = messageBox(t);
  expect(box.top, greaterThanOrEqualTo(0), reason: reason);
  expectNotCut(t, find.byType(SnackBar));
  for (final e in find
      .descendant(of: find.byType(SnackBar), matching: find.byType(Text))
      .evaluate()) {
    final r = t.getRect(find.byElementPredicate((x) => x == e));
    expect(box.contains(r.topLeft) && box.contains(r.bottomRight), isTrue,
        reason: '$reason: $r is outside $box');
  }
  final action = find.byType(SnackBarAction);
  if (action.evaluate().isEmpty) return;
  expect(t.getSize(action).height, greaterThanOrEqualTo(44), reason: reason);
  expect(action.hitTestable(), findsOneWidget, reason: reason);
}

void main() {
  // Real glyphs in place of the square test font, as the text of the message
  // is in the font of the system.
  setUpAll(() => (FontLoader('Roboto')
        ..addFont(rootBundle.load('assets/google_fonts/Inter-Regular.ttf')))
      .load());

  test('AC6: one showSnackBar in the app, no inset of its own', () {
    final calls = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final code = f.readAsLinesSync().where((l) => !l.trimLeft().startsWith('//'));
      for (final l in code) {
        if (RegExp(r'showSnackBar|\bSnackBar\(').hasMatch(l)) calls.add(f.path);
      }
    }
    expect(calls, ['lib/core/widgets/message.dart']);
    expect(File(calls.first).readAsStringSync(), isNot(contains('112')));
  });

  test('rule 2: one inset in both themes', () {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      expect(theme.snackBarTheme.behavior, SnackBarBehavior.floating);
      expect(theme.snackBarTheme.insetPadding,
          const EdgeInsets.fromLTRB(16, 0, 16, 24));
    }
  });

  for (final inset in [0.0, 34.0]) {
    for (final name in [..._otherScreens.keys, 'client']) {
      testWidgets('AC2: $name, inset $inset: 24 above the safe area, 24 above '
          'the keyboard', (t) async {
        final screen = _otherScreens[name];
        screen == null
            ? await clients.pumpDetail(t, clients.ClientsApi([clients.leyla]))
            : await pumpAuth(t, backend(), home: screen);
        t.view.physicalSize = const Size(390, 844);
        _inset(t, inset);
        showMessage(_messenger(t), 'x');
        await settle(t);
        expect(messageBox(t).bottom, 844 - inset - 24);
        expect((messageBox(t).left, messageBox(t).right), (16, 390 - 16));
        _inset(t, inset, keyboard: 336);
        await settle(t);
        expect(messageBox(t).bottom, 844 - 336 - 24);
        await drain(t);
      });
    }

    for (final MapEntry(key: name, value: screen) in _screensWithBlock.entries) {
      testWidgets('AC3: $name, inset $inset: 8 above the buttons', (t) async {
        await pumpAuth(t, backend(), home: screen);
        _inset(t, inset);
        showMessage(_messenger(t), 'x');
        await settle(t);
        _expectAboveBlock(t, bottom: 844 - inset);
        if (name == 'name' || name == 'profile') {
          await t.showKeyboard(find.byType(TextField).first);
          _inset(t, inset, keyboard: 336);
          await settle(t);
          _expectAboveBlock(t, bottom: 844 - 336);
        }
        await drain(t);
      });
    }
  }

  testWidgets('rule 3: the message follows a block that grows', (t) async {
    await pumpAuth(t, backend(), home: const SignInScreen());
    showMessage(_messenger(t), 'x');
    await settle(t);
    final before = t.getSize(find.byType(PinnedBlock)).height;
    useTextScale(t, 2);
    await settle(t);
    expect(t.getSize(find.byType(PinnedBlock)).height, greaterThan(before));
    _expectAboveBlock(t, bottom: 844);
    await drain(t);
  });

  testWidgets('AC4: «Kopyala» five times → one message, gone 2 s after the last',
      (t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform, (_) async => null);
    await pumpBookingScreen(t, bookingBackend(meInitial: readyMe));
    final copy = find.text('Kopyala');
    await t.ensureVisible(copy);
    await settle(t, 2);
    for (var i = 0; i < 5; i++) {
      await t.tap(copy);
      for (var f = 0; f < 4; f++) {
        await t.pump(const Duration(milliseconds: 40));
        expect(find.byType(SnackBar), findsOneWidget, reason: 'tap $i, frame $f');
      }
    }
    // It appears (250 ms), stays for 2 s, leaves (250 ms).
    await t.pump(const Duration(milliseconds: 250));
    await t.pump(const Duration(milliseconds: 1900));
    expect(find.byType(SnackBar), findsOneWidget);
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 300));
    await t.pump();
    expect(find.byType(SnackBar), findsNothing);
    await t.pump(const Duration(seconds: 5));
    expect(find.byType(SnackBar), findsNothing);
    await drain(t);
  });

  testWidgets('AC5: a new message replaces the old one for good', (t) async {
    await pumpAuth(t, backend(), home: const ScheduleScreen());
    showMessage(_messenger(t), 'Yadda saxlanıldı');
    await settle(t, 5);
    showMessage(_messenger(t), 'Xəta');
    await t.pump();
    expect(find.text('Yadda saxlanıldı'), findsNothing);
    expect(find.text('Xəta'), findsOneWidget);
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Yadda saxlanıldı'), findsNothing);
    }
    expect(find.byType(SnackBar), findsNothing);
    await drain(t);
  });

  for (final reader in [false, true]) {
    testWidgets('rule 8: a message with an action, '
        '${reader ? 'screen reader: stays' : 'leaves after 4 s'}', (t) async {
      t.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(accessibleNavigation: reader);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await pumpAuth(t, backend(), home: const WelcomeScreen());
      showRetrySnack(t.element(find.byType(PinnedBlock)),
          const ApiError(ApiError.unknown), () {});
      await settle(t, 35);
      expect(find.byType(SnackBar), findsOneWidget);
      await settle(t, 15);
      expect(find.byType(SnackBar), reader ? findsOneWidget : findsNothing);
      await drain(t);
    });
  }

  testWidgets('rule 9: a live region; the focus stays in the field', (t) async {
    final h = t.ensureSemantics();
    await pumpAuth(t, backend(), home: const EmailChangeScreen());
    await t.showKeyboard(find.byType(TextField));
    final focus = FocusManager.instance.primaryFocus;
    showMessage(_messenger(t), 'Xəta');
    await settle(t);
    expect(FocusManager.instance.primaryFocus, same(focus));
    final said = find.bySemanticsLabel('Xəta');
    expect(said, findsOneWidget);
    expect(t.getSemantics(said), containsSemantics(isLiveRegion: true));
    h.dispose();
    await drain(t);
  });

  for (final lang in ['az', 'ru', 'en']) {
    for (final width in [320.0, 393.0]) {
      for (final scale in [1.0, 2.0]) {
        for (final dark in [false, true]) {
          testWidgets('AC12: $lang, $width, ×$scale, ${dark ? 'dark' : 'light'}',
              (t) async {
            // 320 with a bottom inset: an iPhone with zoomed display.
            final size = Size(width, width == 320 ? 693 : 852);
            final l = lookupAppLocalizations(Locale(lang));
            useTextScale(t, scale);
            Future<void> open(Widget home) async {
              await pumpAuth(t, backend(),
                  home: home, size: size, dark: dark, locale: Locale(lang));
              _inset(t, 34);
              await settle(t, 2);
            }

            await open(const ScheduleScreen());
            for (final text in [
              l.email_changed_toast,
              l.appt_saved_to_client('Aysel Əliyeva-Hüseynzadə (Gəncə)'),
              l.conflicts_none_left,
              l.special_saved,
            ]) {
              showMessage(_messenger(t), text);
              await settle(t, 4);
              _expectReadable(t, text);
              expect(messageBox(t).bottom, size.height - 34 - 24);
            }
            await drain(t);

            for (final MapEntry(key: name, value: screen)
                in _screensWithBlock.entries) {
              await open(screen);
              if (name == 'sign-in') {
                // Its messages have no action.
                showMessage(_messenger(t), l.session_expired);
                await settle(t, 4);
                _expectReadable(t, name);
                _expectAboveBlock(t, bottom: size.height - 34, reason: name);
                await drain(t);
                continue;
              }
              var pressed = 0;
              showRetrySnack(t.element(find.byType(PinnedBlock)),
                  const ApiError(ApiError.unknown), () => pressed++);
              await settle(t, 4);
              _expectReadable(t, name);
              _expectAboveBlock(t, bottom: size.height - 34, reason: name);
              await t.tap(find.byType(SnackBarAction));
              expect(pressed, 1, reason: name);
              await drain(t);
            }

            // FB-13b on a tab.
            await open(const MainShell());
            showMessage(
              _messenger(t),
              l.home_unclosed_completed(
                  'Aysel Əliyeva-Hüseynzadə (Gəncə)', '1 250 ₼'),
              duration: const Duration(seconds: 5),
              action: SnackBarAction(label: l.undo, onPressed: () {}),
            );
            await settle(t, 4);
            _expectReadable(t, 'undo');
            expect(messageBox(t).bottom, size.height - 96 - 24);
            expect(messageBox(t).overlaps(t.getRect(find.byType(SheasyFab))),
                isFalse);
            await drain(t);
          });
        }
      }
    }
  }
}
