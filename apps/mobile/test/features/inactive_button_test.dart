// TECH-107 part C: a tap on the disabled main button leads to what is missing.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart' show Client;
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/primary_button.dart';
import 'package:sheasy/features/clients/presentation/client_edit_sheet.dart';
import 'package:sheasy/features/onboarding/presentation/name_step.dart';
import 'package:sheasy/features/onboarding/presentation/sector_step.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';
import 'package:sheasy/features/services/presentation/service_edit_sheet.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../core/api/fake_backend.dart';
import '../core/widgets/visual_check.dart';
import '../test_me.dart';
import 'appointment_form/appointment_form_test.dart' as form;
import 'auth/auth_harness.dart';
import 'phone_fields_test.dart'
    show expectLine, fields, format, incomplete, notAz, phone;
import 'phone_input.dart';

const nameHint = 'Müştərilər sizi bu adla görəcək';
const nameOrPhone = 'Adınızı və ya nömrənizi yazın, ya da «Keç» düyməsinə basın';
const badName = 'Ad 2–60 hərfdən ibarət olmalıdır';
const noClient = 'Müştəri seçin';
const noService = 'Xidmət seçin və ya adını yazın';

final name = find.byType(TextField).first;
final button = find.byType(FilledButton).last;

bool focused(WidgetTester t, Finder field) =>
    t.widget<TextField>(field).focusNode!.hasFocus;

bool enabled(WidgetTester t) =>
    t.widget<FilledButton>(button).onPressed != null;

/// The button is in its place at the bottom: no scrolling to it.
Future<void> press(WidgetTester t) async {
  expect(enabled(t), isFalse);
  await t.tap(button);
  await settle(t, 4);
}

Future<void> leave(WidgetTester t) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await settle(t, 2);
}

/// Requests that change something.
int writes(FakeBackend f) => f.requests.where((r) => r.method != 'GET').length;

/// [f] is inside the scrolling part, not under the bar with the button.
void expectSeen(WidgetTester t, Finder f) {
  final r = t.getRect(f), view = t.getRect(find.byType(Scrollable).first);
  expect(r.top, greaterThanOrEqualTo(view.top - .5));
  expect(r.bottom, lessThanOrEqualTo(view.bottom + .5));
}

Future<void> onboarding(WidgetTester t, FakeBackend fake,
        {Locale locale = const Locale('az'),
        Size size = const Size(390, 1200),
        bool dark = true}) =>
    pumpAuth(t, fake,
        locale: locale,
        size: size,
        dark: dark,
        home: NameStep(onDone: (_) {}, onBack: () {}));

Future<void> sheet(WidgetTester t, FakeBackend fake, {String? number}) =>
    pumpAuth(t, fake,
        home: Scaffold(
            body: ClientEditSheet(
                onGone: () async {},
                client: Client.fromJson((form.clientPage([
                  {'id': 'c1', 'name': 'Leyla', 'phoneNumber': number}
                ])['items'] as List)
                    .single as Map<String, dynamic>))));

void main() {
  for (final field in ['name', 'phone']) {
    testWidgets('AC13: onboarding, both empty, then a sign in $field', (t) async {
      final fake = form.api();
      await onboarding(t, fake);
      expect(find.text(nameHint), findsOneWidget);
      await press(t);
      expect(focused(t, name), isTrue);
      expect(find.text(nameOrPhone), findsOneWidget);
      expect(find.text(nameHint), findsNothing);
      final tokens = t.element(name).tokens;
      expect(textColor(t, find.text(nameOrPhone)), tokens.textSecondary);
      expect(
          t.widget<TextField>(name).decoration!.enabledBorder!.borderSide.color,
          tokens.borderStrong);
      expect(writes(fake), 0);
      field == 'name'
          ? await t.enterText(name, 'A')
          : await insertAt(t, phone, '5');
      await settle(t, 2);
      expect(find.text(nameOrPhone), findsNothing);
      expect(find.text(nameHint), findsOneWidget);
      await drain(t);
    });
  }

  for (final (screen, open) in fields.skip(1)) {
    for (final inField in [true, false]) {
      testWidgets(
          'AC14: $screen: an unfinished number, the cursor '
          '${inField ? 'already in it' : 'elsewhere'}', (t) async {
        final fake = form.api();
        await open(t, fake);
        await insertAt(t, phone, '501234');
        if (!inField) await leave(t);
        await press(t);
        expect(focused(t, phone), isTrue);
        expectLine(t, incomplete, error: true);
        expect(find.text(incomplete).hitTestable(), findsOneWidget);
        expect(writes(fake), 0);
        await insertAt(t, phone, '5');
        expectLine(t, format);
        await drain(t);
      });
    }

    testWidgets('AC14: $screen: the master comes back after the button',
        (t) async {
      await open(t, form.api());
      await insertAt(t, phone, '501234');
      await press(t);
      await leave(t);
      expectLine(t, incomplete, error: true);
      await t.showKeyboard(phone);
      await settle(t, 2);
      expectLine(t, format);
      await drain(t);
    });

    testWidgets('AC15: $screen: a bad name goes first', (t) async {
      final fake = form.api();
      await open(t, fake);
      await insertAt(t, phone, '501234');
      await t.enterText(name, '1');
      await leave(t);
      await press(t);
      expect(focused(t, name), isTrue);
      expect(focused(t, phone), isFalse);
      expectLine(t, incomplete, error: true);
      // The button did not lead to the phone: coming to it clears the error.
      await t.showKeyboard(phone);
      await settle(t, 2);
      expectLine(t, format);
      expect(writes(fake), 0);
      await drain(t);
    });
  }

  testWidgets('AC15: the profile: only the address is wrong, scrolled up',
      (t) async {
    final fake = form.api();
    await pumpAuth(t, fake,
        home: const ProfileEditScreen(), size: const Size(320, 420));
    final address = find.byType(TextField).at(2);
    await t.ensureVisible(address);
    await t.enterText(address, 'abc');
    await leave(t);
    await t.drag(find.byType(SingleChildScrollView), const Offset(0, 2000));
    await settle(t, 4);
    const short = 'Ünvan ən azı 5 simvol olmalıdır';
    expect(find.text(short).hitTestable(), findsNothing);
    await press(t);
    expect(focused(t, address), isTrue);
    expectSeen(t, address);
    expectSeen(t, find.text(short));
    expect(writes(fake), 0);
    await drain(t);
  });

  for (final refused in [false, true]) {
    testWidgets(
        'AC16: the client sheet: a taken number'
        '${refused ? ' after a refused paste' : ''}', (t) async {
      final fake = form.api(clients: [
        {'id': 'c9', 'name': 'Aysel', 'phoneNumber': '+994501234567'}
      ]);
      await sheet(t, fake);
      await insertAt(t, phone, '501234567');
      await settle(t, 6);
      if (refused) {
        await insertAt(t, phone, '+7 912 345 67 89');
        expectLine(t, notAz, error: true);
      }
      await leave(t);
      await press(t);
      expect(focused(t, phone), isTrue);
      expectLine(t, 'Bu nömrə ilə başqa müştəri var: Aysel', error: true);
      expect(writes(fake), 0);
      await drain(t);
    });
  }

  testWidgets('AC10: an odd saved number that was not touched is no error',
      (t) async {
    await sheet(t, form.api(), number: '+99450123456');
    expectLine(t, 'İstəyə görə');
    await t.showKeyboard(phone);
    await leave(t);
    expectLine(t, 'İstəyə görə');
    await t.enterText(name, 'Leyla M.');
    await t.pump();
    expect(enabled(t), isTrue);
    await drain(t);

    await pumpAuth(t, form.api(),
        home: const ProfileEditScreen(),
        me: onboardedMe.copyWith(
            profile: onboardedMe.profile.copyWith(contactPhone: '+99450123456')));
    const help = 'Müştərilər qeydiyyatdan sonra bu nömrəyə zəng edəcək';
    expectLine(t, help);
    await t.showKeyboard(phone);
    await leave(t);
    expectLine(t, help);
    expect(enabled(t), isTrue);
    await drain(t);
  });

  testWidgets('onboarding: an odd saved number says why and can be corrected',
      (t) async {
    final fake = form.api(saveReply: (200, onboardedMe.toJson()));
    var done = 0;
    await pumpAuth(t, fake,
        size: const Size(390, 1200),
        home: NameStep(
            onDone: (_) => done++,
            onBack: () {},
            initialName: 'Leyla',
            initialPhone: '+994501234'));
    expect(t.widget<TextField>(phone).controller!.text, '50 123-4');
    await press(t);
    expect(focused(t, phone), isTrue);
    expectLine(t, incomplete, error: true);
    expect(writes(fake), 0);
    await insertAt(t, phone, '567');
    expect(enabled(t), isTrue);
    await t.tap(button);
    await settle(t, 4);
    expect(fake.requests.last.data,
        {'displayName': 'Leyla', 'contactPhone': '+994501234567'});
    expect(done, 1);
    await drain(t);
  });

  testWidgets('AC11: a number from the search: the hint, no error', (t) async {
    await form.pumpForm(t, form.api(clients: const []));
    await t.enterText(name, '50 123');
    await settle(t, 6);
    await form.tap(t, find.text('Yeni müştəri: «50 123»'));
    expect(t.widget<TextField>(phone).controller!.text, '50 123');
    expectLine(t, format);
    await drain(t);
  });

  testWidgets('AC17: an empty new appointment', (t) async {
    final fake = form.api();
    await form.pumpForm(t, fake, size: const Size(390, 560));
    final view = find.byType(SingleChildScrollView).last;
    await t.drag(view, const Offset(0, -2000));
    await settle(t, 4);
    expect(name.hitTestable(), findsNothing);
    await press(t);
    expect(name.hitTestable(), findsOneWidget);
    expect(find.text(noClient), findsOneWidget);
    expect(find.text(noService), findsOneWidget);
    expect(find.text('Qiymət daxil edin'), findsOneWidget);
    expect(t.testTextInput.isVisible, isFalse);
    expect(t.testTextInput.hasAnyClients, isFalse);
    expect(writes(fake), 0);
    await form.pickLeyla(t);
    await form.tap(t, find.text('Manikür'));
    expect(find.text(noClient), findsNothing);
    expect(find.text(noService), findsNothing);
    expect(find.text('Qiymət daxil edin'), findsNothing);
    expect(enabled(t), isTrue);
    await drain(t);
  });

  testWidgets('rule 19: disabled by a wrong price only: scrolls to it, keeps '
      'the keyboard closed', (t) async {
    final fake = form.api();
    await form.pumpForm(t, fake, size: const Size(390, 420));
    await form.pickLeyla(t);
    await form.tap(t, find.text('Manikür'));
    await form.enterPrice(t, '9999999');
    await leave(t);
    final view = find.byType(SingleChildScrollView).last;
    await t.drag(view, const Offset(0, 2000));
    await settle(t, 4);
    final field = find.widgetWithText(TextField, '₼');
    expect(field.hitTestable(), findsNothing);
    await press(t);
    expect(field.hitTestable(), findsOneWidget);
    expect(t.testTextInput.isVisible, isFalse);
    expect(writes(fake), 0);
    await drain(t);
  });

  testWidgets('AC18: nothing while saving; two taps are one', (t) async {
    final gate = Completer<void>();
    final fake = FakeBackend((o) async {
      await gate.future;
      return (500, err('INTERNAL'));
    });
    await onboarding(t, fake);
    var moves = 0;
    t.widget<TextField>(name).focusNode!.addListener(() => moves++);
    await t.tap(button);
    await t.tap(button);
    await settle(t, 4);
    expect(moves, 1);
    expect(find.text(nameOrPhone), findsOneWidget);
    expect(fake.requests, isEmpty);

    await t.enterText(name, 'Leyla');
    await leave(t);
    await t.tap(button);
    await t.pump();
    await t.tap(button);
    await settle(t, 2);
    expect(fake.requests, hasLength(1));
    expect(focused(t, name), isFalse);
    gate.complete();
    await settle(t);
    await drain(t);
  });

  group('AC19: a screen without the action', () {
    for (final (screen, home) in <(String, Widget)>[
      ('sectors', SectorStep(onDone: () {})),
      ('a new service', const Scaffold(body: ServiceEditSheet())),
    ]) {
      testWidgets('$screen: a tap does nothing', (t) async {
        final fake = form.api();
        await pumpAuth(t, fake, home: home, size: const Size(390, 1200));
        await leave(t);
        final before = t.allWidgets.whereType<Text>().map((x) => x.data).toList();
        await press(t);
        expect(t.allWidgets.whereType<Text>().map((x) => x.data).toList(), before);
        expect(t.testTextInput.isVisible, isFalse);
        expect(fake.requests, isEmpty);
        await drain(t);
      });
    }

    test('hours, day off and price pass none', () {
      for (final f in [
        'onboarding/presentation/hours_step',
        'schedule/presentation/day_off_editor_sheet',
        'calendar/presentation/widgets/price_sheet',
      ]) {
        expect(File('lib/features/$f.dart').readAsStringSync(),
            isNot(contains('onBlocked')));
      }
    });
  });

  testWidgets('AC21: the disabled button: state, reason and action', (t) async {
    final semantics = t.ensureSemantics();
    var haptics = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') haptics++;
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    await onboarding(t, form.api());
    expect(
        t.getSemantics(button),
        containsSemantics(
            label: 'Davam et',
            hint: nameOrPhone,
            isButton: true,
            hasEnabledState: true,
            isEnabled: false,
            hasTapAction: true));
    t.semantics.tap(find.semantics.byHint(nameOrPhone));
    await settle(t, 2);
    expect(focused(t, name), isTrue);
    expect(haptics, 1);
    await t.enterText(name, 'Leyla');
    await insertAt(t, phone, '50');
    expect(t.getSemantics(button), containsSemantics(hint: incomplete));
    await t.enterText(phone, '');
    await t.pump();
    expect(t.getSemantics(button), containsSemantics(hint: '', isEnabled: true));

    await t.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: const PrimaryButton(label: 'x', busy: false, onPressed: null)));
    expect(t.getSemantics(button),
        containsSemantics(label: 'x', isEnabled: false, hasTapAction: false));
    semantics.dispose();
    await drain(t);
  });

  testWidgets('AC21: `onb_name_or_phone` is in the name field, not live',
      (t) async {
    final semantics = t.ensureSemantics();
    await onboarding(t, form.api());
    await press(t);
    final node = t.getSemantics(name).getSemanticsData();
    expect(node.hint, contains(nameOrPhone));
    expect(node.flagsCollection.isLiveRegion, isFalse);
    semantics.dispose();
    await drain(t);
  });

  for (final lang in ['az', 'ru', 'en']) {
    for (final (width, scale) in [
      (320.0, 1.0), (320.0, 2.0), (393.0, 1.0), (393.0, 2.0), //
    ]) {
      for (final dark in [false, true]) {
        testWidgets(
            'AC20: `onb_name_or_phone` fits ${width.toInt()} ×$scale, $lang, '
            'dark: $dark', (t) async {
          useTextScale(t, scale);
          await onboarding(t, form.api(),
              locale: Locale(lang), size: Size(width, 700), dark: dark);
          await press(t);
          final l = lookupAppLocalizations(Locale(lang));
          expect(l.onb_name_or_phone, contains(l.skip));
          expect(find.text(l.onb_name_or_phone), findsOneWidget);
          expectNotCut(t, find.text(l.onb_name_or_phone));
          expect(t.takeException(), isNull);
          expect(button.hitTestable(), findsOneWidget);
          await drain(t);
        });
      }
    }
  }
}
