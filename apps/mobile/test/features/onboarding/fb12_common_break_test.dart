// FB-12: the common break on the onboarding «İş saatları» step.
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/time_wheel.dart';
import 'package:sheasy/core/widgets/work_hours_picker.dart';
import 'package:sheasy/features/onboarding/presentation/hours_step.dart';
import 'package:sheasy/features/onboarding/presentation/welcome_screen.dart';

import '../../core/api/fake_backend.dart';
import '../auth/auth_harness.dart';

const title = 'Ümumi fasilə';
const hint =
    'Bütün iş günlərinə tətbiq olunur. Bu vaxt online qeyd bağlıdır';
const outside = 'Fasilə iş saatlarının içində olmalıdır';
const order = 'Fasilənin başlama vaxtı bitmə vaxtından əvvəl olmalıdır';

Future<FakeBackend> pumpStep(
  WidgetTester tester, {
  (int, Object)? answer,
  Size size = const Size(390, 1000),
  bool dark = true,
  VoidCallback? onDone,
}) async {
  final fake = FakeBackend((o) async => answer ?? (200, o.data as Object));
  await pumpAuth(tester, fake,
      home: HoursStep(onDone: onDone ?? () {}, onBack: () {}),
      size: size,
      dark: dark);
  return fake;
}

bool saveEnabled(WidgetTester t) =>
    t
        .widget<FilledButton>(find.widgetWithText(FilledButton, 'Saxla'))
        .onPressed !=
    null;

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.tap(f);
  await settle(tester, 6);
}

/// Opens the [index]-th field with [caption] (0 = hours, 1 = break), turns the
/// hour and minute wheels and closes it.
Future<void> wheel(WidgetTester tester, String caption, int index,
    {int hours = 0, int minutes = 0}) async {
  await tap(tester, find.text(caption).at(index));
  for (final (i, steps) in [(0, hours), (1, minutes)]) {
    if (steps == 0) continue;
    await tester.drag(
        find.byType(CupertinoPicker).at(i), Offset(0, -36.0 * steps));
    await settle(tester, 8);
  }
  await tap(tester, find.text(caption).at(index));
}

List<Map<Object?, Object?>> days(FakeBackend fake) =>
    ((fake.requests.single.data as Map)['days'] as List).cast();

Color borderOf(WidgetTester tester, String time) {
  final box = tester.widget<Container>(find
      .ancestor(of: find.text(time), matching: find.byType(Container))
      .first);
  return ((box.decoration! as BoxDecoration).border! as Border).top.color;
}

AppTokens tokens(WidgetTester t) => t.element(find.byType(HoursStep)).tokens;

void main() {
  testWidgets('opens with the break on 13:00–14:00; Mon–Sat are sent with it',
      (tester) async {
    final fake = await pumpStep(tester);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(find.text('13:00'), findsOneWidget);
    expect(find.text('14:00'), findsOneWidget);
    expect(find.text(hint), findsOneWidget);

    await tap(tester, find.text('Saxla'));
    expect(days(fake), [
      for (var d = 1; d <= 6; d++)
        {
          'weekday': d,
          'isWorking': true,
          'start': '10:00',
          'end': '19:00',
          'breaks': [
            {'start': '13:00', 'end': '14:00'}
          ],
        }
    ]);
    await drain(tester);
  });

  testWidgets('a changed break goes to every selected day; off hides the card '
      'and keeps the times; off sends breaks: []', (tester) async {
    final fake = await pumpStep(tester);
    await wheel(tester, 'Başlama', 1, hours: -1, minutes: 2); // 12:30
    await wheel(tester, 'Bitmə', 1, hours: -1, minutes: 2); // 13:30
    await tap(tester, find.text('Saxla'));
    expect([for (final d in days(fake)) d['breaks']], [
      for (var i = 0; i < 6; i++)
        [
          {'start': '12:30', 'end': '13:30'}
        ]
    ]);

    fake.requests.clear();
    await tap(tester, find.text(title));
    expect(find.text('12:30'), findsNothing);
    expect(find.text(hint), findsNothing);
    await tap(tester, find.byType(Switch));
    expect(find.text('12:30'), findsOneWidget);
    expect(find.text('13:30'), findsOneWidget);

    await tap(tester, find.text(title));
    await tap(tester, find.text('Saxla'));
    expect([for (final d in days(fake)) d['breaks']], List.filled(6, []));
    await drain(tester);
  });

  testWidgets('only one wheel is open; switching off closes the break wheel',
      (tester) async {
    await pumpStep(tester);
    await tap(tester, find.text('Başlama').at(0));
    await tap(tester, find.text('Bitmə').at(1));
    expect(find.byType(TimeWheel), findsOneWidget);
    await tap(tester, find.text(title));
    expect(find.byType(TimeWheel), findsNothing);
    await drain(tester);
  });

  for (final dark in [false, true]) {
    testWidgets('outside the hours: error at once, red field, off removes it '
        '(dark: $dark)', (tester) async {
      await pumpStep(tester, dark: dark);
      await wheel(tester, 'Başlama', 0, hours: 4); // 14:00–19:00
      expect(find.text(outside), findsOneWidget);
      expect(find.text(hint), findsNothing);
      expect(saveEnabled(tester), isFalse);
      expect(borderOf(tester, '13:00'), tokens(tester).statusError);
      // «14:00» is both the day start and the break end.
      expect(find.text('14:00'), findsNWidgets(2));

      await tap(tester, find.text(title));
      expect(find.text(outside), findsNothing);
      expect(saveEnabled(tester), isTrue);
      await drain(tester);
    });
  }

  testWidgets('break start ≥ end → err_break_order, «Bitmə» red',
      (tester) async {
    await pumpStep(tester);
    await wheel(tester, 'Başlama', 1, hours: 1); // 14:00–14:00
    expect(find.text(order), findsOneWidget);
    expect(saveEnabled(tester), isFalse);
    expect(find.text(outside), findsNothing);
    await drain(tester);
  });

  test('checks: the edge cases of the task', () {
    WorkHours h(int start, int end, [int from = 780, int to = 840]) => WorkHours(
        weekdays: {1},
        start: start,
        end: end,
        breakStart: from,
        breakEnd: to);
    expect(h(600, 780).breakError, BreakError.outside); // 10:00–13:00
    expect(h(780, 855).breakError, BreakError.outside); // 13:00–14:15
    expect(h(600, 1140, 780, 780).breakError, BreakError.order);
    expect(h(600, 1140).breakError, isNull);
    // One cause, one message.
    expect(h(1200, 600).breakError, isNull);
    expect(const WorkHours(weekdays: {}, start: 840, end: 900).breakError,
        isNull);
    // One day only: the break goes to it alone.
    expect(h(600, 1140).toWorkingDays(), hasLength(1));
  });

  for (final (reason, text) in [
    ('break_outside_hours', outside),
    ('break_start_not_before_end', order),
  ]) {
    testWidgets('server $reason → under the card, no snackbar', (tester) async {
      await pumpStep(tester, answer: (
        400,
        {
          ...err('WORKING_HOURS_INVALID'),
          'details': {'weekday': 1, 'breakIndex': 0, 'reason': reason}
        }
      ));
      await tap(tester, find.text('Saxla'));
      expect(find.text(text), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(saveEnabled(tester), isFalse);
      await wheel(tester, 'Bitmə', 1, hours: 1);
      expect(find.text(text), findsNothing);
      expect(saveEnabled(tester), isTrue);
      await drain(tester);
    });
  }

  testWidgets('another server error → snackbar, as before', (tester) async {
    await pumpStep(tester, answer: (500, err('INTERNAL')));
    await tap(tester, find.text('Saxla'));
    expect(find.byType(SnackBar), findsOneWidget);
    await drain(tester);
  });

  testWidgets('retry from the snackbar does not send a break that is now wrong',
      (tester) async {
    final fake = await pumpStep(tester, answer: (500, err('INTERNAL')));
    await tap(tester, find.text('Saxla'));
    await wheel(tester, 'Başlama', 0, hours: 4); // 14:00–19:00
    expect(find.text(outside), findsOneWidget);
    await tap(tester, find.text('Yenidən cəhd et'));
    expect(fake.requests, hasLength(1));
    await drain(tester);
  });

  testWidgets('360 × 640: «Saxla» and both break times are visible at rest; '
      'an open hours wheel stays 12 pt above the bar', (tester) async {
    await pumpStep(tester, size: const Size(360, 640));
    final save = tester.getRect(find.widgetWithText(FilledButton, 'Saxla'));
    expect(save.bottom, lessThan(640));
    final barTop = save.top - AppSpace.s3;
    expect(tester.getRect(find.text('13:00')).bottom, lessThan(barTop));
    expect(tester.getRect(find.text('14:00')).bottom, lessThan(barTop));

    await tap(tester, find.text('Bitmə').at(0));
    expect(tester.getRect(find.byType(TimeWheel)).bottom,
        lessThanOrEqualTo(barTop - AppSpace.s3));
    await drain(tester);
  });

  testWidgets('«Keç» sends nothing', (tester) async {
    var done = 0;
    final fake = await pumpStep(tester, onDone: () => done++);
    await tap(tester, find.text('Keç'));
    expect(done, 1);
    expect(fake.requests, isEmpty);
    expect(find.byType(WelcomeScreen), findsNothing);
    await drain(tester);
  });

  testWidgets('320 pt, text 1.3: chips wrap and stay 44, no overflow',
      (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpStep(tester, size: const Size(320, 700));
    final first = tester.getRect(find.text('Be'));
    final last = tester.getRect(find.text('Ba'));
    expect(last.top, greaterThan(first.bottom));
    expect(
        tester.getSize(find
            .ancestor(of: find.text('Ba'), matching: find.byType(InkWell))
            .first),
        const Size(44, 44));
    expect(tester.takeException(), isNull);
    await drain(tester);
  });

  for (final reduced in [false, true]) {
    testWidgets('360 × 640: a new break error is scrolled above the bar '
        '(reduced motion: $reduced)', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          FakeAccessibilityFeatures(disableAnimations: reduced);
      addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await pumpStep(tester, size: const Size(360, 640));
      await tester.ensureVisible(find.text('Başlama').at(0));
      await settle(tester);
      await wheel(tester, 'Başlama', 0, hours: 4);
      final bar = tester.getRect(find.widgetWithText(FilledButton, 'Saxla'));
      expect(tester.getRect(find.text(outside)).bottom, lessThan(bar.top));
      expect(tester.takeException(), isNull);
      await drain(tester);
    });
  }

  testWidgets('semantics: one switch node; fields carry the block name',
      (tester) async {
    final handle = tester.ensureSemantics();
    await pumpStep(tester);
    expect(
        tester.getSemantics(find.text(title)),
        containsSemantics(
            label: title,
            hasToggledState: true,
            isToggled: true,
            hasTapAction: true));
    expect(find.bySemanticsLabel('$title, başlama 13:00'), findsOneWidget);
    expect(find.bySemanticsLabel('Saatlar, başlama 10:00'), findsOneWidget);
    handle.dispose();
    await drain(tester);
  });
}
