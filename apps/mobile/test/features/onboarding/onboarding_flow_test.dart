import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/widgets/work_hours_picker.dart';
import 'package:sheasy/features/onboarding/presentation/hours_step.dart';
import 'package:sheasy/features/onboarding/presentation/name_step.dart';
import 'package:sheasy/features/onboarding/presentation/onboarding_flow.dart';
import 'package:sheasy/features/onboarding/presentation/sector_step.dart';
import 'package:sheasy/features/onboarding/presentation/welcome_screen.dart';
import 'package:sheasy/features/onboarding/presentation/widgets/onboarding_shell.dart';

import '../../core/api/fake_backend.dart';
import '../../test_me.dart';
import '../auth/auth_harness.dart';

/// A master right after sign-up: no name, no phone, onboarding not done.
final blankMe = testMe.copyWith(
    profile: testMe.profile
        .copyWith(displayName: null, contactPhone: null, sectors: const []),
    bookingReadiness: const BookingReadiness(
        ready: false, missing: ['working_hours']));

FakeBackend api() => FakeBackend((o) async => switch ('${o.method} ${o.path}') {
      'PATCH /v1/me/profile' => (200, blankMe.toJson()),
      'PUT /v1/me/working-hours' => (200, o.data as Object),
      _ => (404, err('NOT_FOUND')),
    });

Future<FakeBackend> pumpFlow(WidgetTester tester,
    {String? initialName, MeResponse? me}) async {
  final fake = api();
  await pumpAuth(tester, fake,
      home: OnboardingFlow(initialName: initialName),
      me: me ?? blankMe,
      size: const Size(390, 1000));
  return fake;
}

List<Object?> bodies(FakeBackend f, String method, String path) => [
      for (final r in f.requests)
        if (r.method == method && r.path == path) r.data
    ];

bool enabled(WidgetTester t, String label) =>
    t.widget<FilledButton>(find.widgetWithText(FilledButton, label)).onPressed != null;

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await settle(tester, 6);
}

Finder field(Type step, int index) =>
    find.descendant(of: find.byType(step), matching: find.byType(TextField)).at(index);

void main() {
  testWidgets('order Sector → Name → Hours → Welcome; «Keç» on every step '
      'sends nothing', (tester) async {
    final fake = await pumpFlow(tester);
    expect(find.byType(SectorStep), findsOneWidget);
    expect(tester.widget<StepProgress>(find.byType(StepProgress)).step, 1);

    await tapText(tester, 'Keç');
    expect(find.byType(NameStep), findsOneWidget);
    await tapText(tester, 'Keç');
    expect(find.byType(HoursStep), findsOneWidget);
    await tapText(tester, 'Keç');
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(fake.requests, isEmpty);
    await drain(tester);
  });

  group('Sector step', () {
    Finder chip(String label) => find.widgetWithText(SectorChip, label);
    Future<void> pick(WidgetTester tester, String label) async {
      await tester.tap(chip(label));
      await settle(tester, 6);
    }

    List<String?> previewTexts(WidgetTester tester) => [
          for (final w in tester.widgetList<Text>(find.descendant(
              of: find.byType(BookingPagePreview), matching: find.byType(Text))))
            w.data
        ];

    testWidgets('none selected → placeholder, disabled «Ən azı birini seçin»',
        (tester) async {
      await pumpFlow(tester);
      expect(enabled(tester, 'Ən azı birini seçin'), isFalse);
      expect(find.text('Çoxlu seçim'), findsOneWidget);
      expect(previewTexts(tester), contains('İxtisas seçin — burada görünəcək'));
      expect(find.text('Keç'), findsOneWidget);
    });

    testWidgets('2 selected → tags in fixed order, button «Davam et · 2 seçilib», '
        'save sends codes in display order', (tester) async {
      final fake = await pumpFlow(tester);
      await pick(tester, 'Bərbər');
      await pick(tester, 'Manikür / Pedikür');
      expect(previewTexts(tester).skip(2), ['Manikür / Pedikür', 'Bərbər']);
      expect(find.text('2 seçilib'), findsOneWidget);
      expect(enabled(tester, 'Davam et · 2 seçilib'), isTrue);
      await tapText(tester, 'Davam et · 2 seçilib');
      expect(bodies(fake, 'PATCH', '/v1/me/profile'), [
        {'sectors': ['manicure', 'barber']}
      ]);
      expect(find.byType(NameStep), findsOneWidget);
      await drain(tester);
    });

    testWidgets('deselect removes the tag', (tester) async {
      await pumpFlow(tester);
      await pick(tester, 'Bərbər');
      await pick(tester, 'Bərbər');
      expect(previewTexts(tester), contains('İxtisas seçin — burada görünəcək'));
      expect(enabled(tester, 'Ən azı birini seçin'), isFalse);
    });

    testWidgets('chip semantics: button + selected', (tester) async {
      final h = tester.ensureSemantics();
      await pumpFlow(tester);
      Object node() => tester.getSemantics(chip('Bərbər'));
      expect(node(), containsSemantics(isButton: true, isSelected: false));
      await pick(tester, 'Bərbər');
      expect(node(), containsSemantics(isButton: true, isSelected: true));
      h.dispose();
    });

    testWidgets('disableAnimations → chip and tag are final on the first frame',
        (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await pumpFlow(tester);
      await tester.tap(chip('Bərbər'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      final box = tester.widget<DecoratedBox>(
          find.descendant(of: chip('Bərbər'), matching: find.byType(DecoratedBox)).first);
      expect((box.decoration as BoxDecoration).color, const Color(0xFF1A56DB));
      final scale = tester.widget<Transform>(find
          .descendant(
              of: find.byType(BookingPagePreview), matching: find.byType(Transform))
          .last);
      expect(scale.transform.getMaxScaleOnAxis(), 1.0);
    });

    for (final scale in [1.3, 2.0]) {
      testWidgets('320 pt, text scale $scale: all 13 selected, no overflow',
          (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpAuth(tester, api(),
            home: const OnboardingFlow(), me: blankMe, size: const Size(320, 640));
        for (final label in [
          'Manikür / Pedikür', 'Saç kəsmə / Düzəltmə', 'Saç boyama', //
          'Kirpik / Qaş', 'Kosmetologiya', 'Masaj / SPA', 'Makiyaj / Vizaj',
          'Bərbər', 'Döymə / Piersinq', 'Fitnes', 'Yoqa', 'Pilates', 'Digər',
        ]) {
          await tester.ensureVisible(chip(label));
          await pick(tester, label);
        }
        expect(find.text('13 seçilib'), findsOneWidget);
        expect(enabled(tester, 'Davam et · 13 seçilib'), isTrue);
        for (final c in tester.widgetList<SectorChip>(find.byType(SectorChip))) {
          expect(c.selected, isTrue);
        }
      });
    }

    testWidgets('network/5xx error keeps the selection and re-enables the button',
        (tester) async {
      final fake = FakeBackend((o) async => (503, err('UNAVAILABLE')));
      await pumpAuth(tester, fake,
          home: const OnboardingFlow(), me: blankMe, size: const Size(390, 1000));
      await pick(tester, 'Bərbər');
      await pick(tester, 'Kosmetologiya');
      await tapText(tester, 'Davam et · 2 seçilib');
      expect(find.byType(SectorStep), findsOneWidget);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(enabled(tester, 'Davam et · 2 seçilib'), isTrue);
      expect(find.text('2 seçilib'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });
  });

  group('Name step', () {
    Future<FakeBackend> toName(WidgetTester tester, {String? initialName}) async {
      final fake = await pumpFlow(tester, initialName: initialName);
      await tapText(tester, 'Keç');
      return fake;
    }

    testWidgets('«Aynur» + 50 123 45 67 → displayName and contactPhone; '
        'name only → no contactPhone', (tester) async {
      final fake = await toName(tester);
      await tester.enterText(field(NameStep, 0), 'Aynur');
      await tester.enterText(field(NameStep, 1), '50 123 45 67');
      await settle(tester, 2);
      expect(tester.widget<TextField>(field(NameStep, 1)).controller!.text,
          '50 123-45-67', reason: 'mask');
      await tapText(tester, 'Davam et');
      expect(bodies(fake, 'PATCH', '/v1/me/profile').single,
          {'displayName': 'Aynur', 'contactPhone': '+994501234567'});
      expect(find.byType(HoursStep), findsOneWidget);
      await drain(tester);
    });

    testWidgets('name only → body has no contactPhone', (tester) async {
      final fake = await toName(tester);
      await tester.enterText(field(NameStep, 0), 'Aynur');
      await settle(tester, 2);
      await tapText(tester, 'Davam et');
      expect(bodies(fake, 'PATCH', '/v1/me/profile').single, {'displayName': 'Aynur'});
      await drain(tester);
    });

    testWidgets('8 digits → «Davam et» disabled; after blur err_phone_incomplete',
        (tester) async {
      await toName(tester);
      await tester.enterText(field(NameStep, 1), '50 123 45');
      await settle(tester, 2);
      expect(enabled(tester, 'Davam et'), isFalse);
      expect(find.text('Nömrə tam deyil. Nümunə: 50\u00a0123-45-67'), findsNothing,
          reason: 'no error while typing');
      await tester.tap(field(NameStep, 0));
      await settle(tester, 2);
      expect(find.text('Nömrə tam deyil. Nümunə: 50\u00a0123-45-67'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('pasted +994 number is cut to 9 digits; landline accepted',
        (tester) async {
      final fake = await toName(tester);
      await tester.enterText(field(NameStep, 1), '+994 12 345 67 89');
      await settle(tester, 2);
      expect(tester.widget<TextField>(field(NameStep, 1)).controller!.text,
          '12 345-67-89');
      await tapText(tester, 'Davam et');
      expect(bodies(fake, 'PATCH', '/v1/me/profile').single,
          {'contactPhone': '+994123456789'});
      await drain(tester);
    });

    testWidgets('pre-filled name (provider) is shown, nothing sent until '
        '«Davam et»', (tester) async {
      final fake = await toName(tester, initialName: 'Aynur Məmmədova');
      expect(tester.widget<TextField>(field(NameStep, 0)).controller!.text,
          'Aynur Məmmədova');
      expect(fake.requests, isEmpty);
      expect(enabled(tester, 'Davam et'), isTrue);
      await drain(tester);
    });

    testWidgets('invalid name → err_name_invalid after blur, disabled',
        (tester) async {
      await toName(tester);
      await tester.enterText(field(NameStep, 0), 'A');
      await tester.tap(field(NameStep, 1));
      await settle(tester, 2);
      expect(find.text('Ad 2–60 hərfdən ibarət olmalıdır'), findsOneWidget);
      expect(enabled(tester, 'Davam et'), isFalse);
      await drain(tester);
    });

    testWidgets('server VALIDATION_ERROR on contactPhone → err_phone_invalid',
        (tester) async {
      final fake = FakeBackend((o) async => (
            400,
            {
              ...err('VALIDATION_ERROR'),
              'details': {
                'fields': [
                  {'field': 'contactPhone', 'code': 'pattern'}
                ]
              },
            }
          ));
      await pumpAuth(tester, fake,
          home: const OnboardingFlow(), me: blankMe, size: const Size(390, 1000));
      await tapText(tester, 'Keç');
      await tester.enterText(field(NameStep, 1), '501234567');
      await settle(tester, 2);
      await tapText(tester, 'Davam et');
      expect(find.text('Bu nömrəni yadda saxlamaq olmur. Yoxlayıb yenidən cəhd edin'),
          findsOneWidget);
      expect(enabled(tester, 'Davam et'), isFalse);
      await drain(tester);
    });

    testWidgets('Back keeps the values', (tester) async {
      await toName(tester);
      await tester.enterText(field(NameStep, 0), 'Aynur');
      await tester.tap(find.byTooltip('Geri'));
      await settle(tester, 6);
      expect(find.byType(SectorStep), findsOneWidget);
      await tapText(tester, 'Keç');
      expect(tester.widget<TextField>(field(NameStep, 0)).controller!.text, 'Aynur');
      await drain(tester);
    });
  });

  group('Hours step', () {
    Future<FakeBackend> toHours(WidgetTester tester) async {
      final fake = await pumpFlow(tester);
      await tapText(tester, 'Keç');
      await tapText(tester, 'Keç');
      expect(find.byType(HoursStep), findsOneWidget);
      return fake;
    }

    Future<void> wheelHours(WidgetTester tester, String field, int steps) async {
      // The first pair is the hours, the second the break.
      Future<void> tapField() async {
        await tester.tap(find.text(field).first);
        await settle(tester, 6);
      }

      await tapField();
      await tester.drag(find.byType(CupertinoPicker).first, Offset(0, -36.0 * steps));
      await settle(tester, 8);
      await tapField(); // close
    }

    testWidgets('Mon–Fri 09:00–18:00 → PUT has 5 days', (tester) async {
      final fake = await toHours(tester);
      await tapText(tester, 'Şə'); // Saturday off
      await wheelHours(tester, 'Başlama', -1); // 10 → 09
      await wheelHours(tester, 'Bitmə', -1); // 19 → 18
      expect(find.text('09:00'), findsOneWidget);
      expect(find.text('18:00'), findsOneWidget);
      await tapText(tester, 'Ümumi fasilə'); // break off
      await tapText(tester, 'Saxla');

      final body = bodies(fake, 'PUT', '/v1/me/working-hours').single as Map;
      expect(body['days'], [
        for (var d = 1; d <= 5; d++)
          {'weekday': d, 'isWorking': true, 'start': '09:00', 'end': '18:00', 'breaks': []}
      ]);
      expect(find.byType(WelcomeScreen), findsOneWidget);
      await drain(tester);
    });

    testWidgets('start ≥ end → «Saxla» disabled with err_hours_order',
        (tester) async {
      await toHours(tester);
      await wheelHours(tester, 'Başlama', 10); // 10 → 20
      expect(find.text('Başlama vaxtı bitmə vaxtından əvvəl olmalıdır'), findsOneWidget);
      expect(enabled(tester, 'Saxla'), isFalse);
      await drain(tester);
    });

    testWidgets('no day → err_no_days, «Saxla» disabled', (tester) async {
      await toHours(tester);
      for (final d in ['Be', 'Ça', 'Çə', 'Ca', 'Cü', 'Şə']) {
        await tapText(tester, d);
      }
      expect(find.text('Ən azı 1 iş günü seçin'), findsOneWidget);
      expect(enabled(tester, 'Saxla'), isFalse);
      await drain(tester);
    });
  });

  group('Welcome', () {
    testWidgets('greets by the first name; «Başlayaq» sends '
        'onboardingCompleted exactly once → Home', (tester) async {
      final fake = api();
      await pumpAuth(tester, fake,
          home: const WelcomeScreen(firstName: 'Aynur'), size: const Size(390, 1000));
      expect(find.text('Xoş gəlmisiniz, Aynur!'), findsOneWidget);
      await tester.tap(find.text('Başlayaq'));
      await tester.tap(find.byType(FilledButton), warnIfMissed: false);
      await settle(tester, 8);
      expect(bodies(fake, 'PATCH', '/v1/me/profile'), [
        {'onboardingCompleted': true}
      ]);
      expect(find.byType(MainShell), findsOneWidget);
      await drain(tester);
    });

    testWidgets('name skipped → «Xoş gəlmisiniz!» and Home greets without a '
        'name', (tester) async {
      await pumpFlow(tester);
      for (var i = 0; i < 3; i++) {
        await tapText(tester, 'Keç');
      }
      expect(find.text('Xoş gəlmisiniz!'), findsOneWidget);
      await tapText(tester, 'Başlayaq');
      expect(find.byType(MainShell), findsOneWidget);
      expect(find.text('Əli M.'), findsNothing);
      await drain(tester);
    });
  });

  test('WorkHours.toWorkingDays: Mon–Fri 09:00–18:00', () {
    const h = WorkHours(
        weekdays: {5, 1, 3, 2, 4}, start: 540, end: 1080, breakOn: false);
    expect(h.toWorkingDays(), [
      for (var d = 1; d <= 5; d++)
        {'weekday': d, 'isWorking': true, 'start': '09:00', 'end': '18:00', 'breaks': []}
    ]);
    expect(const WorkHours(weekdays: {1}, start: 600, end: 600).isValid, isFalse);
  });
}
