// TECH-138, items 1 and 2: the onboarding opened again starts with what the
// server has, and an erased name or number is removed. The server keeps what it
// was sent; «a restart» is a new flow with the profile the server gives.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/widgets/work_hours_picker.dart';
import 'package:sheasy/features/onboarding/presentation/hours_step.dart';
import 'package:sheasy/features/onboarding/presentation/name_step.dart';
import 'package:sheasy/features/onboarding/presentation/onboarding_flow.dart';
import 'package:sheasy/features/onboarding/presentation/sector_step.dart';
import 'package:sheasy/features/onboarding/presentation/welcome_screen.dart';
import 'package:sheasy/features/schedule/domain/working_hours_providers.dart';

import '../../core/api/fake_backend.dart';
import '../../test_me.dart';
import '../auth/auth_harness.dart';
import '../online_booking/online_booking_harness.dart' show meJson;
import '../schedule/schedule_harness.dart' show whDay;

const _hoursPath = '/v1/me/working-hours';
const _profilePath = '/v1/me/profile';

class Server {
  MasterProfile profile = testMe.profile
      .copyWith(displayName: null, contactPhone: null, sectors: const []);
  List<Object>? week;

  /// `GET /v1/me/working-hours`: the status, «no connection», «not yet».
  int getStatus = 200;
  bool getOffline = false;
  Completer<void>? getGate;

  /// The next `PATCH` is saved and its answer is lost.
  bool losePatch = false;

  MeResponse get me => testMe.copyWith(
      profile: profile,
      bookingReadiness: BookingReadiness(
          ready: false,
          missing: [if (week == null) 'working_hours', 'services']));

  late final fake = FakeBackend((o) async {
    switch ('${o.method} ${o.path}') {
      case 'PATCH $_profilePath':
        final b = o.data as Map;
        String? text(String key, String? old) =>
            !b.containsKey(key) ? old : (b[key] == '' ? null : b[key] as String);
        profile = profile.copyWith(
          sectors: (b['sectors'] as List?)?.cast<String>() ?? profile.sectors,
          displayName: text('displayName', profile.displayName),
          contactPhone: text('contactPhone', profile.contactPhone),
        );
        if (losePatch) {
          losePatch = false;
          throw DioException.connectionError(requestOptions: o, reason: 'lost');
        }
        return (200, meJson(me));
      case 'GET $_hoursPath':
        await getGate?.future;
        if (getOffline) {
          throw DioException.connectionError(requestOptions: o, reason: 'off');
        }
        if (getStatus != 200) return (getStatus, err('INTERNAL'));
        return (
          200,
          {'days': week ?? [for (var d = 1; d <= 7; d++) whDay(d, on: false)]}
        );
      case 'PUT $_hoursPath':
        final days = ((o.data as Map)['days'] as List).cast<Map>();
        week = [
          for (var d = 1; d <= 7; d++)
            days.where((x) => x['weekday'] == d).firstOrNull ??
                whDay(d, on: false)
        ];
        return (200, o.data as Object);
    }
    return (404, err('NOT_FOUND'));
  });

  List<Object?> sent(String method, String path) => [
        for (final r in fake.requests)
          if (r.method == method && r.path == path) r.data
      ];
  int get gets =>
      fake.requests.where((r) => r.method == 'GET' && r.path == _hoursPath).length;
}

/// All 7 days, as `GET` answers; [days] work with the same hours.
List<Object> _week(
        {List<int> days = const [1, 2, 3, 4, 5, 6],
        String start = '10:00',
        String end = '17:00',
        List<(String, String)> breaks = const [],
        Map<int, Map<String, Object?>> other = const {}}) =>
    [
      for (var d = 1; d <= 7; d++)
        other[d] ??
            whDay(d,
                on: days.contains(d), start: start, end: end, breaks: breaks)
    ];

/// The app is opened: the flow comes once the profile is read.
Future<void> _start(WidgetTester t, Server s,
    {String? initialName,
    Size size = const Size(390, 1100),
    Locale locale = const Locale('az')}) async {
  await t.pumpWidget(const SizedBox());
  await pumpAuth(t, s.fake,
      home: Consumer(
          builder: (_, ref, __) => ref.watch(meProvider).hasValue
              ? OnboardingFlow(initialName: initialName)
              : const SizedBox()),
      me: s.me,
      size: size,
      locale: locale);
}

Future<void> _tap(WidgetTester t, String text) async {
  await t.tap(find.text(text).hitTestable());
  await settle(t, 8);
}

Future<void> _toHours(WidgetTester t) async {
  await _tap(t, 'Keç');
  await _tap(t, 'Keç');
}

Future<void> _chip(WidgetTester t, String label) async {
  await t.tap(find.widgetWithText(SectorChip, label));
  await settle(t, 4);
}

Finder _field(int i) => find
    .descendant(of: find.byType(NameStep), matching: find.byType(TextField))
    .at(i);

Future<void> _type(WidgetTester t, int field, String text) async {
  await t.enterText(_field(field), text);
  await settle(t, 3);
}

bool _saveOn(WidgetTester t) =>
    t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Saxla')).onPressed !=
    null;

WorkHours _picker(WidgetTester t) =>
    t.widget<WorkHoursPicker>(find.byType(WorkHoursPicker)).value;

List<Map<String, Object>> _days(List<int> days, String start, String end,
        [List<(String, String)> breaks = const []]) =>
    [
      for (final d in days)
        {
          'weekday': d,
          'isWorking': true,
          'start': start,
          'end': end,
          'breaks': [for (final b in breaks) {'start': b.$1, 'end': b.$2}],
        }
    ];

void main() {
  testWidgets('1.1: the saved sector is marked and is not lost', (t) async {
    final s = Server();
    s.profile = s.profile.copyWith(sectors: const ['barber']);
    await _start(t, s);
    expect(t.widget<SectorChip>(find.widgetWithText(SectorChip, 'Bərbər')).selected,
        isTrue);
    expect(find.text('1 seçilib'), findsOneWidget);
    expect(find.text('Davam et · 1 seçilib'), findsOneWidget);
    await _chip(t, 'Manikür / Pedikür');
    await _tap(t, 'Davam et · 2 seçilib');
    expect(s.sent('PATCH', _profilePath), [
      {'sectors': ['manicure', 'barber']}
    ]);
    await drain(t);
  });

  testWidgets('1.2: «Saxla» at once keeps the saved week', (t) async {
    final s = Server()..week = _week();
    await _start(t, s);
    await _toHours(t);
    await _tap(t, 'Saxla');
    expect(s.sent('PUT', _hoursPath), [
      {'days': _days([1, 2, 3, 4, 5, 6], '10:00', '17:00')}
    ]);
    expect(s.gets, 1);
    await drain(t);
  });

  testWidgets('1.3: saved days, hours and break are on the step', (t) async {
    final s = Server()
      ..week = _week(
          days: [2, 3, 4, 5, 6],
          start: '09:00',
          end: '18:00',
          breaks: [('12:30', '13:00')]);
    await _start(t, s);
    await _toHours(t);
    final h = _picker(t);
    expect(h.weekdays, {2, 3, 4, 5, 6});
    expect([h.start, h.end, h.breakStart, h.breakEnd], [540, 1080, 750, 780]);
    expect(h.breakOn, isTrue);
    await _tap(t, 'Saxla');
    expect(s.sent('PUT', _hoursPath), [
      {'days': _days([2, 3, 4, 5, 6], '09:00', '18:00', [('12:30', '13:00')])}
    ]);
    await drain(t);
  });

  for (final (name, week, gets) in <(String, List<Object>?, int)>[
    ('`working_hours` is missing', null, 0),
    ('no working day', [for (var d = 1; d <= 7; d++) whDay(d, on: false)], 1),
  ]) {
    testWidgets('1.4: $name → the defaults', (t) async {
      final s = Server()..week = week;
      await _start(t, s);
      await _toHours(t);
      final h = _picker(t);
      expect(h.weekdays, {1, 2, 3, 4, 5, 6});
      expect([h.start, h.end, h.breakStart, h.breakEnd], [600, 1140, 780, 840]);
      expect(h.breakOn, isTrue);
      expect(s.gets, gets);
      await drain(t);
    });
  }

  testWidgets('1.4: a new account, `/v1/me` has not come → no `GET`', (t) async {
    final s = Server();
    await pumpAuth(t, s.fake,
        home: const OnboardingFlow(),
        size: const Size(390, 1100),
        me: s.me,
        overrides: [currentMeProvider.overrideWith((ref) => null)]);
    await _toHours(t);
    expect(_picker(t).start, 600);
    expect(s.gets, 0);
    await drain(t);
  });

  for (final (name, offline, text) in [
    ('500', false, null),
    ('no connection', true, 'İnternet bağlantısı yoxdur'),
  ]) {
    testWidgets('1.5: $name → error and retry, no defaults', (t) async {
      final s = Server()
        ..week = _week()
        ..getStatus = offline ? 200 : 500
        ..getOffline = offline;
      await _start(t, s);
      await _toHours(t);
      expect(find.byType(WorkHoursPicker), findsNothing);
      if (text != null) expect(find.text(text), findsOneWidget);
      expect(find.text('10:00'), findsNothing);
      expect(find.text('19:00'), findsNothing);
      expect(_saveOn(t), isFalse);
      s
        ..getStatus = 200
        ..getOffline = false
        ..getGate = Completer();
      final before = s.gets;
      await t.tap(find.text('Yenidən cəhd et'));
      await t.tap(find.text('Yenidən cəhd et')); // a double tap: one request
      await t.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      s.getGate!.complete();
      await settle(t, 8);
      expect(s.gets, before + 1);
      expect([_picker(t).start, _picker(t).end], [600, 1020]);
      await drain(t);
    });
  }

  testWidgets('1.5: «Keç» on the error sends nothing', (t) async {
    final s = Server()
      ..week = _week()
      ..getStatus = 500;
    await _start(t, s);
    await _toHours(t);
    await _tap(t, 'Keç');
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(s.sent('PUT', _hoursPath), isEmpty);
    await drain(t);
  });

  testWidgets('1.6: a slow answer: spinner and no «Saxla», then the hours',
      (t) async {
    final s = Server()
      ..week = _week()
      ..getGate = Completer();
    await _start(t, s);
    await _toHours(t);
    expect(
        t
            .widget<CircularProgressIndicator>(
                find.byType(CircularProgressIndicator))
            .semanticsLabel,
        isNotEmpty);
    expect(_saveOn(t), isFalse);
    s.getGate!.complete();
    await settle(t, 8);
    expect([_picker(t).start, _picker(t).end], [600, 1020]);
    expect(_saveOn(t), isTrue);
    await drain(t);
  });

  for (final (name, week) in [
    ('Saturday differs', _week(other: {6: whDay(6, end: '15:00')})),
    ('two breaks', _week(breaks: [('11:00', '11:30'), ('13:00', '14:00')])),
  ]) {
    for (final button in ['Davam et', 'Keç']) {
      testWidgets('1.7: $name, «$button» on the name → Welcome', (t) async {
        final s = Server()..week = week;
        await _start(t, s);
        await _tap(t, 'Keç');
        if (button == 'Davam et') await _type(t, 0, 'Aynur');
        await _tap(t, button);
        expect(find.byType(WelcomeScreen), findsOneWidget);
        expect(find.byType(HoursStep), findsNothing);
        expect(s.sent('PUT', _hoursPath), isEmpty);
        await drain(t);
      });
    }
  }

  testWidgets('1.7: the different week comes while the step is open', (t) async {
    final s = Server()
      ..week = _week(other: {6: whDay(6, end: '15:00')})
      ..getGate = Completer();
    await _start(t, s);
    await _toHours(t);
    s.getGate!.complete();
    for (var i = 0; i < 50 && find.byType(WelcomeScreen).evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 10));
    }
    expect(find.byType(WelcomeScreen), findsOneWidget);
    // The step does not go blank under the welcome that slides in.
    expect(find.byType(HoursStep), findsOneWidget);
    await settle(t, 8);
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(s.sent('PUT', _hoursPath), isEmpty);
    await drain(t);
  });

  testWidgets('1.7: «Keç» and the different week together open one Welcome',
      (t) async {
    final s = Server()
      ..week = _week(other: {6: whDay(6, end: '15:00')})
      ..getGate = Completer();
    await _start(t, s);
    await _toHours(t);
    await t.tap(find.text('Keç').hitTestable());
    await t.pump(const Duration(milliseconds: 50));
    s.getGate!.complete();
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 10));
      expect(find.byType(WelcomeScreen, skipOffstage: false), findsOneWidget);
    }
    await drain(t);
  });

  testWidgets('1.8: «Keç» three times sends nothing', (t) async {
    final s = Server()..week = _week();
    s.profile = s.profile.copyWith(
        sectors: const ['barber'],
        displayName: 'Aynur Test',
        contactPhone: '+994501112233');
    await _start(t, s);
    for (var i = 0; i < 3; i++) {
      await _tap(t, 'Keç');
    }
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(s.sent('PATCH', _profilePath), isEmpty);
    expect(s.sent('PUT', _hoursPath), isEmpty);
    await drain(t);
  });

  testWidgets('rule 7: «Geri» and back keeps the edit, no second `GET`',
      (t) async {
    final s = Server()..week = _week();
    await _start(t, s);
    await _toHours(t);
    await _tap(t, 'Şə');
    await t.tap(find.byTooltip('Geri').hitTestable());
    await settle(t, 8);
    await _tap(t, 'Keç');
    expect(_picker(t).weekdays, {1, 2, 3, 4, 5});
    expect(s.gets, 1);
    await drain(t);
  });

  testWidgets('TECH-133: the week the app already holds follows «Saxla»',
      (t) async {
    final s = Server()..week = _week();
    await _start(t, s);
    final box = ProviderScope.containerOf(t.element(find.byType(OnboardingFlow)));
    // «Təqvim» has read it before the onboarding opened (TECH-60).
    box.listen(workingHoursProvider, (_, __) {});
    await _toHours(t);
    expect(box.read(workingHoursProvider).requireValue[5].isWorking, isTrue);
    await _tap(t, 'Şə');
    await _tap(t, 'Saxla');
    expect(box.read(workingHoursProvider).requireValue[5].isWorking, isFalse);
    await drain(t);
  });

  for (final lang in ['az', 'ru', 'en']) {
    testWidgets('1.9: 320 pt, text ×2, $lang: the error fits', (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final s = Server()
        ..week = _week()
        ..getOffline = true;
      await _start(t, s,
          size: const Size(320, 640), locale: Locale(lang));
      for (var i = 0; i < 2; i++) {
        await t.tap(find.byType(TextButton).hitTestable());
        await settle(t, 8);
      }
      final button = find.ancestor(
          of: find.byIcon(LucideIcons.refreshCw),
          matching: find.bySubtype<FilledButton>());
      await t.ensureVisible(button);
      await settle(t, 4);
      expect(t.getSize(button).height, greaterThanOrEqualTo(44));
      expect(t.takeException(), isNull);
      await drain(t);
    });
  }

  testWidgets('2.1: the number saved on this step and erased is removed',
      (t) async {
    final s = Server();
    await _start(t, s);
    await _tap(t, 'Keç');
    await _type(t, 0, 'Aynur Test');
    await _type(t, 1, '501112233');
    await _tap(t, 'Davam et');
    await t.binding.handlePopRoute();
    await settle(t, 8);
    await _type(t, 1, '');
    await _tap(t, 'Davam et');
    expect(s.sent('PATCH', _profilePath).last,
        {'displayName': 'Aynur Test', 'contactPhone': ''});
    expect(s.profile.contactPhone, isNull);
    expect(find.byType(HoursStep).hitTestable(), findsOneWidget);
    await drain(t);
  });

  testWidgets('2.2: an erased name from the profile → welcome without it',
      (t) async {
    final s = Server();
    s.profile = s.profile
        .copyWith(displayName: 'Aynur Test', contactPhone: '+994501112233');
    await _start(t, s);
    await _tap(t, 'Keç');
    await _type(t, 0, '');
    await _tap(t, 'Davam et');
    expect(s.sent('PATCH', _profilePath).single,
        {'displayName': '', 'contactPhone': '+994501112233'});
    await _tap(t, 'Keç');
    expect(find.text('Xoş gəlmisiniz!'), findsOneWidget);
    await drain(t);
  });

  testWidgets('2.3: a new account, only a name → no contactPhone', (t) async {
    final s = Server();
    await _start(t, s);
    await _tap(t, 'Keç');
    await _type(t, 0, 'Aynur');
    await _tap(t, 'Davam et');
    expect(s.sent('PATCH', _profilePath).single, {'displayName': 'Aynur'});
    await drain(t);
  });

  testWidgets('2.4: the answer with the number was lost, then erased', (t) async {
    final s = Server()..losePatch = true;
    await _start(t, s);
    await _tap(t, 'Keç');
    await _type(t, 0, 'Aynur');
    await _type(t, 1, '501112233');
    await _tap(t, 'Davam et');
    await _type(t, 1, '');
    await _tap(t, 'Davam et');
    expect(s.sent('PATCH', _profilePath).last,
        {'displayName': 'Aynur', 'contactPhone': ''});
    expect(s.profile.contactPhone, isNull);
    await drain(t);
  });

  testWidgets('2.5: a name only from the sign-in account, erased → not sent',
      (t) async {
    final s = Server();
    await _start(t, s, initialName: 'Aynur');
    await _tap(t, 'Keç');
    await _type(t, 0, '');
    await _type(t, 1, '501112233');
    await _tap(t, 'Davam et');
    expect(s.sent('PATCH', _profilePath).single,
        {'contactPhone': '+994501112233'});
    await drain(t);
  });
}
