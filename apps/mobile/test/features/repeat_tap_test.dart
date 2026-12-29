// TECH-114: a second press on a button that sends a request. The full list of
// the buttons is in the inventory of the task; the ones not here had a test.
// `idle` between two presses: each runs to the end, but no frame is drawn.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pinput/pinput.dart';
import 'package:sheasy/core/api/api_models.dart' show AuthTokensResponse;
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/providers/locale_provider.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/auth/presentation/email_entry_screen.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/calendar/presentation/widgets/price_sheet.dart';
import 'package:sheasy/features/clients/presentation/client_detail_screen.dart';
import 'package:sheasy/features/clients/presentation/client_edit_sheet.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/onboarding/presentation/hours_step.dart';
import 'package:sheasy/features/onboarding/presentation/name_step.dart';
import 'package:sheasy/features/onboarding/presentation/sector_step.dart';
import 'package:sheasy/features/onboarding/presentation/welcome_screen.dart';
import 'package:sheasy/features/online_booking/domain/online_booking_providers.dart';
import 'package:sheasy/features/online_booking/presentation/online_booking_screen.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';
import 'package:sheasy/features/schedule/presentation/day_off_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/schedule_screen.dart';
import 'package:sheasy/features/services/presentation/service_edit_sheet.dart';
import 'package:sheasy/features/services/presentation/services_screen.dart';
import 'package:sheasy/features/settings/presentation/delete_account_screen.dart';
import 'package:sheasy/features/settings/presentation/email_change_screen.dart';

import '../core/api/fake_backend.dart';
import '../core/widgets/visual_check.dart';
import '../test_me.dart';
import 'appointment_form/appointment_form_test.dart' as form;
import 'auth/auth_harness.dart';
import 'calendar/appointments_harness.dart';
import 'clients/clients_test.dart' as clients;
import 'onboarding/onboarding_flow_test.dart' as onboarding;
import 'online_booking/online_booking_harness.dart';
import 'schedule/schedule_harness.dart';
import 'schedule/special_day_harness.dart' as special;
import 'services/services_screen_test.dart' as services;
import 'settings/account_test.dart' as account;

final _main = find.byType(FilledButton).last;
Finder _inDialog(String text) =>
    find.descendant(of: find.byType(Dialog), matching: find.text(text));

typedef _Case = ({
  String request,
  Future<FakeBackend> Function(WidgetTester t) open,

  /// The way to the button; again before the retry.
  Future<void> Function(WidgetTester t)? to,
  Finder button,
  bool retry,
});

_Case _case(
  String request,
  Future<FakeBackend> Function(WidgetTester t) open, {
  Future<void> Function(WidgetTester t)? to,
  Finder? button,
  bool retry = true,
}) =>
    (request: request, open: open, to: to, button: button ?? _main, retry: retry);

Future<FakeBackend> _screen(WidgetTester t, Widget home) async {
  final fake = form.api();
  await pumpAuth(t, fake, home: home, size: const Size(390, 1200));
  return fake;
}

final _clock = DateTime.utc(2026, 6, 5, 9); // 13:00 Baku
final _range = DateRange(DateTime(2026, 6, 1), DateTime(2026, 6, 7));

/// The card of an appointment that has ended.
Future<FakeBackend> _detail(WidgetTester t, String status,
    {bool settled = true}) async {
  final api = AppointmentsApi([
    appt(
        id: 'a1',
        startsAt: '2026-06-05T06:00:00Z',
        endsAt: '2026-06-05T07:00:00Z',
        status: status),
  ]);
  await pumpScreen(t,
      api: api,
      home: Consumer(builder: (context, ref, _) {
        final list = ref.watch(appointmentsProvider(_range)).valueOrNull;
        return TextButton(
            onPressed: () => showAppointmentDetail(context,
                appointment: list!.first, range: _range, clock: _clock),
            child: const Text('open'));
      }));
  await t.tap(find.text('open'));
  if (settled) await t.pumpAndSettle();
  return api.fake;
}

/// Home with one unclosed appointment.
Future<FakeBackend> _home(WidgetTester t) async {
  final api = AppointmentsApi([
    appt(
        id: 'a1', startsAt: '2026-06-05T06:00:00Z', endsAt: '2026-06-05T07:00:00Z')
  ]);
  await pumpScreen(t,
      api: api,
      overrides: [bookedMe],
      size: const Size(390, 1600),
      home: HomeScreen(clock: _clock));
  return api.fake;
}

/// «Tamamlandı», and «Təkrar» in its place after a failure.
final _homeClose = find.descendant(
    of: find.byKey(const ValueKey('a1')), matching: find.byType(FilledButton));

Future<void> _homeMore(WidgetTester t) async {
  await t.tap(find.byIcon(LucideIcons.ellipsisVertical));
  await settle(t, 6);
}

Future<void> _tapText(WidgetTester t, String text) async {
  await t.ensureVisible(find.text(text).last); // a tall sheet scrolls inside
  await settle(t, 2);
  await t.tap(find.text(text).last);
  await settle(t, 6);
}

Future<FakeBackend> _schedule(WidgetTester t, String row) async {
  final api = ScheduleApi()..weekDays = weekW();
  await pumpSchedule(t, api);
  await t.ensureVisible(find.text(row));
  await tapText(t, row);
  return api.fake;
}

Future<FakeBackend> _booking(WidgetTester t) async {
  final fake = bookingBackend(meInitial: readyMe);
  await pumpBookingScreen(t, fake);
  return fake;
}

Future<FakeBackend> _settings(WidgetTester t) async {
  final api = account.AccountApi();
  await account.pumpAccount(t, api);
  return api.fake;
}

Future<FakeBackend> _changeEmail(WidgetTester t) async {
  final api = account.AccountApi();
  await account.pumpAccount(t, api, home: const EmailChangeScreen());
  await t.enterText(find.byType(TextField), 'yeni@salon.az');
  await settle(t, 2);
  return api.fake;
}

final _cases = <String, _Case>{
  'onboarding: sectors': _case('PATCH /v1/me/profile', (t) async {
    final fake = await _screen(t, SectorStep(onDone: () {}));
    await _tapText(t, 'Bərbər');
    return fake;
  }),
  'onboarding: name': _case('PATCH /v1/me/profile',
      (t) => _screen(t, NameStep(onDone: (_) {}, onBack: () {}, initialName: 'Leyla'))),
  'onboarding: hours': _case('PUT /v1/me/working-hours',
      (t) => _screen(t, HoursStep(onDone: () {}, onBack: () {}))),
  'onboarding: welcome':
      _case('PATCH /v1/me/profile', (t) => _screen(t, const WelcomeScreen())),
  'profile': _case('PATCH /v1/me/profile', (t) async {
    final fake = await _screen(t, const ProfileEditScreen());
    await t.enterText(find.byType(TextField).first, 'Yeni ad');
    await settle(t, 2);
    return fake;
  }),
  'client: save': _case('PATCH /v1/clients/c1', (t) async {
    final api = clients.ClientsApi([clients.leyla]);
    await clients.pumpDetail(t, api);
    await t.tap(find.byTooltip('Redaktə et'));
    await settle(t, 6);
    await t.enterText(find.byType(TextField).at(0), 'Leyla M.');
    await settle(t, 2);
    return api.fake;
  }),
  'appointment: create': _case('POST /v1/appointments', (t) async {
    final fake = form.api();
    await form.pumpForm(t, fake);
    await form.pickLeyla(t);
    await form.tap(t, find.text('Manikür'));
    return fake;
  }),
  'appointment: change': _case('PATCH /v1/appointments/a1', (t) async {
    final fake = form.api();
    await form.pumpForm(t, fake, appointment: form.editable());
    await form.enterPrice(t, '20');
    return fake;
  }),
  'appointment: save over another one': _case('POST /v1/appointments', (t) async {
    final fake = form.api(overlapOnce: true);
    await form.pumpForm(t, fake);
    await form.pickLeyla(t);
    await form.tap(t, find.text('Manikür'));
    await form.tap(t, _main);
    fake.requests.clear();
    return fake;
  }, button: _inDialog('Yenə də saxla'), retry: false),
  'appointment: change over another one': _case('PATCH /v1/appointments/a1', (t) async {
    final fake = form.api(overlapOnce: true);
    await form.pumpForm(t, fake, appointment: form.editable());
    await form.enterPrice(t, '20');
    await form.tap(t, _main);
    fake.requests.clear();
    return fake;
  }, button: _inDialog('Yenə də saxla'), retry: false),
  'card: no-show': _case('POST /v1/appointments/a1/status',
      (t) => _detail(t, 'scheduled'),
      button: find.text('Gəlmədi')),
  'card: back to scheduled': _case('POST /v1/appointments/a1/status',
      (t) => _detail(t, 'completed'),
      button: find.text('Gözlənilir et')),
  'card: cancel': _case('POST /v1/appointments/a1/status',
      (t) => _detail(t, 'scheduled'),
      to: (t) => _tapText(t, 'Ləğv et'), button: _inDialog('Ləğv et')),
  'price: complete': _case('POST /v1/appointments/a1/status', (t) async {
    final fake = await _detail(t, 'scheduled');
    await _tapText(t, 'Tamamlandı');
    return fake;
  }),
  'price: correct': _case('PATCH /v1/appointments/a1', (t) async {
    final fake = await _detail(t, 'completed');
    await _tapText(t, 'Qiymət');
    await t.enterText(find.byType(TextField), '25');
    await settle(t, 2);
    return fake;
  }),
  'home: complete': _case('POST /v1/appointments/a1/status', _home,
      to: (t) => settle(t, 12), button: _homeClose),
  'home: no-show': _case('POST /v1/appointments/a1/status', _home,
      to: _homeMore, button: find.text('Gəlmədi'), retry: false),
  'home: cancel': _case('POST /v1/appointments/a1/status', _home, to: (t) async {
    await _homeMore(t);
    await _tapText(t, 'Ləğv et');
  }, button: _inDialog('Ləğv et'), retry: false),
  'home: change the price and complete':
      _case('POST /v1/appointments/a1/status', (t) async {
    final fake = await _home(t);
    await _homeMore(t);
    await _tapText(t, 'Qiyməti dəyiş və tamamla');
    return fake;
  }),
  'home: undo': _case('POST /v1/appointments/a1/status', (t) async {
    final fake = await _home(t);
    await t.tap(_homeClose);
    await settle(t, 20);
    fake.requests.clear();
    return fake;
  }, button: find.text('Geri al'), retry: false),
  'schedule: day': _case(
      'PUT /v1/me/working-hours', (t) => _schedule(t, 'Bazar ertəsi')),
  'schedule: common break': _case(
      'PUT /v1/me/working-hours', (t) => _schedule(t, 'Ümumi fasilə')),
  'schedule: common break, delete': _case('PUT /v1/me/working-hours', (t) async {
    final api = ScheduleApi(); // 13:00–14:00 on every working day
    await pumpSchedule(t, api);
    await _tapText(t, 'Ümumi fasilə');
    return api.fake;
  }, to: (t) => _tapText(t, 'Fasiləni sil'), button: _inDialog('Sil')),
  'schedule: day off': _case(
      'POST /v1/me/days-off', (t) => _schedule(t, 'İstirahət günü əlavə et')),
  'schedule: day off, delete': _case('DELETE /v1/me/days-off/d2', (t) async {
    final api = ScheduleApi(daysOff: [dayOff('d2', '2026-12-31', '2026-12-31')]);
    await pumpSchedule(t, api);
    await _tapText(t, '31 dekabr');
    return api.fake;
  }, to: (t) => _tapText(t, 'Sil'), button: _inDialog('Sil')),
  'schedule: day off, change': _case('PATCH /v1/me/days-off/d2', (t) async {
    final api = ScheduleApi(daysOff: [dayOff('d2', '2026-12-31', '2026-12-31')]);
    await pumpSchedule(t, api);
    await _tapText(t, '31 dekabr');
    await t.enterText(find.byType(TextField).last, 'Bayram');
    await settle(t, 2);
    return api.fake;
  }),
  'special day: hours': _case('PUT /v1/me/special-days/2026-12-24', (t) async {
    final api = ScheduleApi();
    await special.openDate(t, api, special.thursday);
    await special.moveHour(t, 'Bitmə', -2);
    return api.fake;
  }),
  'special day: closed': _case('POST /v1/me/days-off', (t) async {
    final api = ScheduleApi();
    await special.openDate(t, api, special.thursday);
    await special.toggleWorking(t);
    return api.fake;
  }),
  'special day: back to the usual hours':
      _case('DELETE /v1/me/special-days/2026-12-24', (t) async {
    final api = ScheduleApi(specialDays: [specialDay('2026-12-24')]);
    await special.openDate(t, api, special.thursday);
    return api.fake;
  }, to: (t) => _tapText(t, 'Adi qrafikə qaytar'), button: _inDialog('Qaytar')),
  'service: delete': _case('DELETE /v1/services/s1', (t) async {
    final api = services.ServicesApi([services.svc('s1', 'Masaj', 60, '30.00')]);
    await services.pumpServices(t, api);
    await _tapText(t, 'Masaj');
    return api.fake;
  }, to: (t) => _tapText(t, 'Sil'), button: _inDialog('Sil')),
  'service: save': _case('POST /v1/services', (t) async {
    final api = services.ServicesApi([]);
    await services.pumpServices(t, api);
    await _tapText(t, 'İlk xidməti əlavə edin');
    await services.fill(t, name: 'Masaj', price: '30');
    return api.fake;
  }),
  'service: change': _case('PATCH /v1/services/s1', (t) async {
    final api = services.ServicesApi([services.svc('s1', 'Masaj', 60, '30.00')]);
    await services.pumpServices(t, api);
    await _tapText(t, 'Masaj');
    await services.fill(t, price: '35');
    return api.fake;
  }),
  'online booking: switch':
      _case('PATCH /v1/me/profile', _booking, button: find.byType(Switch)),
  'online booking: switch under the steps': _case('PATCH /v1/me/profile', (t) async {
    final fake = bookingBackend(meInitial: notReadyMe);
    await pumpBookingScreen(t, fake);
    return fake;
  }, button: find.text('Online qeyd qəbulu')),
  'online booking: break':
      _case('PATCH /v1/me/profile', _booking, button: find.text('15 dəq')),
  'online booking: link': _case('PUT /v1/me/profile/slug', (t) async {
    final fake = await _booking(t);
    await t.tap(find.byKey(const Key('slug_edit_btn')));
    await settle(t);
    await t.enterText(find.byType(TextField), 'yeni-link');
    await settle(t);
    return fake;
  }),
  'settings: language': _case('PATCH /v1/me', _settings,
      to: (t) => _tapText(t, 'Dil'), button: find.widgetWithText(ListTile, 'Azərbaycanca')),
  'sign-in: address': _case('POST /v1/auth/email/start', (t) async {
    final fake = backend();
    await pumpAuth(t, fake,
        home: const EmailEntryScreen(initialEmail: 'leyla@salon.az'));
    return fake;
  }),
  'e-mail change: address': _case('POST /v1/me/email/change', _changeEmail),
  'account: code': _case('POST /v1/me/deletion-code', (t) async {
    final api = account.AccountApi();
    await account.pumpAccount(t, api, home: const DeleteAccountScreen());
    return api.fake;
  }),
  'account: delete': _case('DELETE /v1/me', (t) async {
    final api = account.AccountApi();
    await account.pumpAccount(t, api, home: const DeleteAccountScreen());
    await t.tap(_main);
    await settle(t);
    await account.enterCode(t, '123456');
    api.fake.requests.clear();
    return api.fake;
  }),
  'client: delete': _case('DELETE /v1/clients/c1', (t) async {
    final api = clients.ClientsApi([clients.leyla]);
    await clients.pumpDetail(t, api);
    return api.fake;
  }, to: (t) async {
    await t.ensureVisible(find.text('Müştərini sil'));
    await _tapText(t, 'Müştərini sil');
  }, button: _inDialog('Sil')),
  // Signs out without the server too: nothing to try again.
  'settings: log out': _case('POST /v1/auth/logout', _settings,
      to: (t) => _tapText(t, 'Çıxış'),
      button: find.descendant(
          of: find.byType(Dialog), matching: find.byType(FilledButton)).first,
      retry: false),
  'settings: log out everywhere': _case('POST /v1/auth/logout-all', (t) async {
    final fake = await _settings(t);
    await _tapText(t, 'Bütün cihazlardan çıx');
    return fake;
  },
      button: find.descendant(
          of: find.byType(Dialog), matching: find.byType(FilledButton)).first),
};

/// The cases outside a sheet or a dialog that report a failure in a message.
final _onPage =
    RegExp(r'^(onboarding|profile|home: undo|online booking: (switch|break))');

/// A press by a finger, or by a screen reader.
void Function() _presser(WidgetTester t, Finder button, bool reader) {
  if (reader) {
    final node = t.getSemantics(button);
    final owner = node.owner!, id = node.id;
    return () => owner.performAction(id, SemanticsAction.tap);
  }
  final at = t.getCenter(button);
  return () {
    final p = TestPointer();
    t.binding
      ..handlePointerEvent(p.down(at))
      ..handlePointerEvent(p.up());
  };
}

List<String> _writes(FakeBackend f) => [
      for (final r in f.requests)
        if (r.method != 'GET') '${r.method} ${r.uri.path}'
    ];

void main() {
  setUpAll(() async {
    initBakuTime();
    // Messages at the bottom are in the system font; the square test font in
    // its place is wider than the phone.
    await (FontLoader('Roboto')
          ..addFont(rootBundle.load('assets/google_fonts/Inter-Regular.ttf')))
        .load();
  });

  for (final MapEntry(key: name, value: c) in _cases.entries) {
    for (final reader in [false, true]) {
      testWidgets(
          'AC1, AC3${reader ? ', AC4' : ''}: $name: two '
          '${reader ? 'activations' : 'taps'} in one frame and one more '
          'meanwhile send one request; after a failure it sends again',
          (t) async {
        final semantics = reader ? t.ensureSemantics() : null;
        final fake = await c.open(t);
        await c.to?.call(t);
        await t.ensureVisible(c.button);
        await settle(t, 2);
        expect(_writes(fake), isEmpty);
        final answer = fake.write = Completer();
        final press = _presser(t, c.button, reader);
        press();
        await t.idle();
        press();
        await settle(t, 4);
        expect(_writes(fake), [c.request]);
        if (c.button.evaluate().isNotEmpty) press();
        await settle(t, 2);
        expect(_writes(fake), [c.request]);
        answer.complete((500, err('INTERNAL')));
        await settle(t, 6);
        // TECH-106 AC13: a message would be drawn under the sheet.
        expect(find.byType(SnackBar), _onPage.hasMatch(name) ? findsOne : findsNothing);
        if (c.retry) {
          if (c.button.evaluate().isEmpty) await c.to?.call(t);
          _presser(t, c.button, reader)();
          await settle(t, 6);
          expect(_writes(fake), [c.request, c.request]);
          final sent = [for (final r in fake.requests) if (r.method != 'GET') r.data];
          expect(sent.last, sent.first); // the same data
        }
        semantics?.dispose();
        await drain(t);
      });
    }
  }

  // Batch 9 QA: the same list of buttons, other moments.
  for (final MapEntry(key: name, value: c) in _cases.entries) {
    for (final (what, reply) in <(String, (int, Object)?)>[
      ('saved', null),
      ('500', (500, err('INTERNAL'))),
      ('401', (401, err('UNAUTHORIZED'))),
    ]) {
      testWidgets(
          'QA9: $name: the account changes before the answer ($what): '
          'nothing breaks, nothing opens', (t) async {
        final fake = await c.open(t);
        await c.to?.call(t);
        await t.ensureVisible(c.button);
        await settle(t, 2);
        final answer = fake.write = Completer();
        _presser(t, c.button, false)();
        await settle(t, 2);
        // As the end of a session and the next sign-in do.
        final root = t.element(find.byType(MaterialApp));
        unawaited(t
            .state<NavigatorState>(find.byType(Navigator).first)
            .pushAndRemoveUntil(
                MaterialPageRoute<void>(
                    builder: (_) => const Scaffold(body: Text('away'))),
                (_) => false));
        await settle(t, 6);
        final scope = ProviderScope.containerOf(root);
        await scope.read(sessionStoreProvider).startSession(
            AuthTokensResponse.fromJson(tokens('acc-b', 'ref-b').cast()));
        scope.read(accountEpochProvider.notifier).state++;
        scope.invalidate(profileNotifierProvider);
        await settle(t, 2);
        t
            .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first)
            .clearSnackBars();
        answer.complete(reply);
        await settle(t, 12);
        expect(t.takeException(), isNull);
        expect(find.text('away').hitTestable(), findsOneWidget);
        expect(find.byType(SnackBar), findsNothing);
        await drain(t);
      });
    }

    // Log out: whatever the answer is; language: kept on the phone (rule 1).
    if (name != 'settings: log out' && name != 'settings: language') {
      testWidgets('QA9, TECH-116: $name: 200 with a page of a Wi-Fi: '
          'the error, no spinner', (t) async {
        final fake = await c.open(t);
        await c.to?.call(t);
        await t.ensureVisible(c.button);
        await settle(t, 2);
        final answer = fake.write = Completer();
        _presser(t, c.button, false)();
        await settle(t, 2);
        answer.complete((200, offContract['HTML']!));
        await settle(t, 12);
        expect(_writes(fake), [c.request]);
        expect(
            find.textContaining(name.startsWith('onboarding: ') ||
                    name.startsWith('home: ') &&
                        name != 'home: undo' &&
                        name != 'home: change the price and complete'
                ? 'Saxlanmadı'
                : 'Xəta baş verdi'),
            findsWidgets);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        await drain(t);
      });
    }

    testWidgets('QA9: $name: 320 pt, text ×2: busy and failed fit', (t) async {
      final fake = await c.open(t);
      await loadInter(t);
      useTextScale(t, 2);
      t.view.physicalSize = const Size(320, 1600);
      await settle(t, 2);
      await c.to?.call(t);
      await t.ensureVisible(c.button);
      await settle(t, 2);
      final answer = fake.write = Completer();
      _presser(t, c.button, false)();
      await settle(t, 3);
      expect(_writes(fake), [c.request]);
      expect(t.takeException(), isNull);
      answer.complete((500, err('INTERNAL')));
      await settle(t, 6);
      expect(t.takeException(), isNull);
      await drain(t);
    });
  }

  group('rule 3: a second press does not confirm a step not seen yet', () {
    const check = 'Yeni müştəri kimi əlavə olunacaq';

    for (final how in ['finger', 'screen reader', 'Enter']) {
      for (final still in [false, true]) {
        testWidgets('AC2, AC4: the new client card, $how, reduced motion: $still',
            (t) async {
          final semantics = how == 'screen reader' ? t.ensureSemantics() : null;
          if (still) {
            t.platformDispatcher.accessibilityFeaturesTestValue =
                const FakeAccessibilityFeatures(disableAnimations: true);
            addTearDown(
                t.platformDispatcher.clearAccessibilityFeaturesTestValue);
          }
          final fake = form.api(clients: const []);
          await form.pumpForm(t, fake);
          await t.enterText(find.byType(TextField).first, 'Nigar');
          await settle(t, 6);
          await form.tap(t, find.text('Manikür'));
          Future<void> press() async {
            if (how == 'Enter') {
              Focus.of(t.element(find.text('Saxla'))).requestFocus();
              await t.pump();
              await t.sendKeyEvent(LogicalKeyboardKey.enter);
            } else {
              _presser(t, _main, how == 'screen reader')();
            }
          }

          await press();
          await press();
          for (var i = 0; i < 3; i++) {
            await t.pump(const Duration(milliseconds: 100));
            await press();
          }
          await settle(t, 6);
          expect(_writes(fake), isEmpty);
          expect(find.textContaining(check), findsOneWidget);
          await press();
          await settle(t, 2);
          expect(_writes(fake), ['POST /v1/appointments']);
          semantics?.dispose();
          await drain(t);
        });
      }
    }

    testWidgets('«Tamamlandı» → the price sheet still coming in', (t) async {
      final fake = await _detail(t, 'scheduled');
      await t.tap(find.text('Tamamlandı'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 200));
      expect(_main.hitTestable(), findsOneWidget);
      await t.tap(_main);
      await settle(t, 6);
      expect(_writes(fake), isEmpty);
      expect(find.byType(PriceSheet), findsOneWidget);
      await drain(t);
    });

    testWidgets('a row → the card still coming in', (t) async {
      final fake = await _detail(t, 'scheduled', settled: false);
      await t.pump();
      await t.pump(const Duration(milliseconds: 200));
      expect(find.text('Gəlmədi').hitTestable(), findsOneWidget);
      await t.tap(find.text('Gəlmədi'));
      await settle(t, 6);
      expect(_writes(fake), isEmpty);
      expect(find.byType(AppointmentDetailSheet), findsOneWidget);
      await drain(t);
    });
  });

  // The answer is there at once; the second tap of a double tap comes on what
  // has replaced the pressed button.
  group('rule 3: the second tap after a quick answer', () {
    Future<void> twice(WidgetTester t, Finder button, {bool still = false}) async {
      if (still) {
        t.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
        await t.pump();
      }
      final press = _presser(t, button, false);
      press();
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 30));
      }
      press();
      await settle(t, 8);
    }

    testWidgets('QA9: onboarding from a keyboard: Enter twice is one step',
        (t) async {
      final fake = await onboarding.pumpFlow(t, initialName: 'Leyla');
      Future<void> enterTwice() async {
        for (final wait in [30, 30, 30, 800]) {
          await t.sendKeyEvent(LogicalKeyboardKey.enter);
          await t.pump(Duration(milliseconds: wait));
        }
        await settle(t, 8);
      }

      await _tapText(t, 'Bərbər');
      Focus.of(t.element(find.descendant(of: _main, matching: find.byType(Text))))
          .requestFocus();
      await t.pump();
      await enterTwice();
      expect(_writes(fake), hasLength(1));
      expect(find.byType(NameStep).hitTestable(), findsOneWidget);
      // «Done» on the keyboard of the phone, if the field does anything with it.
      await t.tap(find.byType(TextField).first);
      await t.pump();
      for (var i = 0; i < 3; i++) {
        await t.testTextInput.receiveAction(TextInputAction.done);
        await t.pump(const Duration(milliseconds: 30));
      }
      await settle(t, 8);
      expect(_writes(fake).length, lessThanOrEqualTo(2));
      expect(find.byType(WelcomeScreen), findsNothing);
      await drain(t);
    });

    for (final still in [false, true]) {
      testWidgets('onboarding: one step at a time, reduced motion: $still',
          (t) async {
        final fake = await onboarding.pumpFlow(t, initialName: 'Leyla');
        await _tapText(t, 'Bərbər');
        await twice(t, _main, still: still);
        expect(_writes(fake), hasLength(1));
        expect(find.text('Adınız').hitTestable(), findsOneWidget);
        await twice(t, _main);
        expect(_writes(fake), hasLength(2));
        expect(find.byType(HoursStep).hitTestable(), findsOneWidget);
        await t.tap(_main);
        await settle(t);
        expect(_writes(fake), hasLength(3));
        await drain(t);
      });

      testWidgets('onboarding: «Keç» twice skips one step, reduced motion: '
          '$still', (t) async {
        await onboarding.pumpFlow(t);
        await twice(t, find.text('Keç').hitTestable(), still: still);
        expect(find.byType(NameStep).hitTestable(), findsOneWidget);
        await t.tap(find.text('Keç').hitTestable());
        await settle(t, 8);
        expect(find.byType(HoursStep).hitTestable(), findsOneWidget);
        await drain(t);
      });

      for (final (status, button) in [
        ('scheduled', 'Gəlmədi'),
        ('completed', 'Gəlmədi'),
        ('completed', 'Gözlənilir et'),
        ('no_show', 'Gözlənilir et'),
      ]) {
        testWidgets('card, $status: «$button» twice, reduced motion: $still',
            (t) async {
          final fake = await _detail(t, status);
          await twice(t, find.text(button), still: still);
          expect(_writes(fake), ['POST /v1/appointments/a1/status']);
          expect(find.byType(PriceSheet), findsNothing);
          expect(find.byType(AppointmentDetailSheet), findsOneWidget);
          await drain(t);
        });
      }
    }
  });

  group('AC7: one press closes one window', () {
    Future<void> twice(WidgetTester t, Finder button) async {
      final press = _presser(t, button, false);
      press();
      await t.idle();
      press();
      await settle(t, 8);
    }

    for (final (name, open, sheet, under) in <(
      String,
      Future<FakeBackend> Function(WidgetTester),
      Type,
      Type
    )>[
      (
        'service',
        (t) async {
          final api =
              services.ServicesApi([services.svc('s1', 'Masaj', 60, '30.00')]);
          await services.pumpServices(t, api);
          await _tapText(t, 'Masaj');
          return api.fake;
        },
        ServiceEditSheet,
        ServicesScreen
      ),
      (
        'day off',
        (t) async {
          final api =
              ScheduleApi(daysOff: [dayOff('d2', '2026-12-31', '2026-12-31')]);
          await pumpSchedule(t, api);
          await _tapText(t, '31 dekabr');
          return api.fake;
        },
        DayOffEditorSheet,
        ScheduleScreen
      ),
      (
        'client',
        (t) async {
          final api = clients.ClientsApi([clients.leyla]);
          await clients.pumpDetail(t, api);
          await t.tap(find.byTooltip('Redaktə et'));
          await settle(t, 6);
          return api.fake;
        },
        ClientEditSheet,
        ClientDetailScreen
      ),
      (
        'appointment',
        (t) async {
          final fake = await _detail(t, 'scheduled');
          await _tapText(t, 'Redaktə et');
          await settle(t);
          return fake;
        },
        AppointmentFormSheet,
        AppointmentDetailSheet
      ),
      (
        'profile',
        (t) async {
          final fake = await _booking(t);
          unawaited(Navigator.of(t.element(find.byType(OnlineBookingScreen)))
              .push(MaterialPageRoute<void>(
                  builder: (_) => const ProfileEditScreen())));
          await settle(t);
          return fake;
        },
        ProfileEditScreen,
        OnlineBookingScreen
      ),
    ]) {
      testWidgets('$name: «Saxla» twice in one frame, nothing changed', (t) async {
        final fake = await open(t);
        expect(find.byType(sheet), findsOneWidget);
        await twice(t, _main);
        expect(find.byType(sheet), findsNothing);
        expect(find.byType(under), findsOneWidget);
        expect(_writes(fake), isEmpty);
        await drain(t);
      });
    }

    testWidgets('«Ləğv et» in the question: the card stays', (t) async {
      final fake = await _detail(t, 'scheduled');
      await _tapText(t, 'Ləğv et');
      await twice(t, _inDialog('Ləğv et'));
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(AppointmentDetailSheet), findsOneWidget);
      expect(_writes(fake), hasLength(1));
      await drain(t);
    });

    for (final (answer, closed) in [('Geri', false), ('Saxlama', true)]) {
      testWidgets('«$answer» in «drop the changes?»', (t) async {
        final fake = await _schedule(t, 'İstirahət günü əlavə et');
        await t.enterText(find.byType(TextField), 'Toy');
        await settle(t, 2);
        await t.binding.handlePopRoute();
        await settle(t, 6);
        await twice(t, _inDialog(answer));
        expect(find.byType(Dialog), findsNothing);
        expect(find.byType(DayOffEditorSheet), closed ? findsNothing : findsOneWidget);
        expect(find.byType(ScheduleScreen), findsOneWidget);
        expect(_writes(fake), isEmpty);
        await drain(t);
      });
    }
  });

  group('rule 2: actions of one screen', () {
    for (final cancelFirst in [false, true]) {
      testWidgets('card: no-show and cancel in one frame, cancel first: '
          '$cancelFirst', (t) async {
        // The navigator drops touches after a push; a screen reader's it does not.
        final semantics = t.ensureSemantics();
        final fake = await _detail(t, 'scheduled');
        final noShow = _presser(t, find.text('Gəlmədi'), true);
        final cancel = _presser(t, find.text('Ləğv et'), true);
        fake.write = Completer();
        cancelFirst ? cancel() : noShow();
        cancelFirst ? noShow() : cancel();
        await settle(t, 6);
        expect(_writes(fake), hasLength(cancelFirst ? 0 : 1));
        expect(find.byType(Dialog), cancelFirst ? findsOneWidget : findsNothing);
        semantics.dispose();
        await drain(t);
      });
    }

    testWidgets('online booking: a chip while the switch is being saved',
        (t) async {
      final fake = await _booking(t);
      final answer = fake.write = Completer();
      await t.tap(find.byType(Switch));
      await t.pump();
      await t.tap(find.text('15 dəq'));
      await settle(t, 2);
      expect(_writes(fake), hasLength(1));
      answer.complete(null);
      await settle(t);
      await t.tap(find.text('15 dəq'));
      await settle(t);
      expect(_writes(fake), hasLength(2));
      await drain(t);
    });

    for (final (name, home) in [
      ('sectors', SectorStep(onDone: () {})),
      ('name', NameStep(onDone: (_) {}, onBack: () {}, initialName: 'Leyla')),
      ('hours', HoursStep(onDone: () {}, onBack: () {})),
    ]) {
      testWidgets('onboarding: $name: the button, then «retry» of the last error',
          (t) async {
        final fake = await _screen(t, home);
        if (name == 'sectors') await _tapText(t, 'Bərbər');
        fake.write = Completer()..complete((500, err('INTERNAL')));
        await t.tap(_main);
        await settle(t);
        fake.write = Completer();
        // From the keyboard: the button has the focus, not the message.
        Focus.of(t.element(find.descendant(of: _main, matching: find.byType(Text))))
            .requestFocus();
        await t.pump();
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pump();
        await t.tap(find.byType(SnackBarAction));
        await settle(t, 2);
        expect(_writes(fake), hasLength(2));
        await drain(t);
      });
    }
  });

  for (final (name, request, open) in [
    ('sign-in', 'POST /v1/auth/email/verify', (WidgetTester t) async {
      final fake = backend();
      await pumpAuth(t, fake,
          home: const EmailEntryScreen(initialEmail: 'leyla@salon.az'));
      await t.tap(_main);
      await settle(t);
      return fake;
    }),
    ('e-mail change, current', 'POST /v1/me/email/verify-current',
        (WidgetTester t) async {
      final fake = await _changeEmail(t);
      await t.tap(_main);
      await settle(t);
      return fake;
    }),
    ('e-mail change, new', 'POST /v1/me/email/confirm', (WidgetTester t) async {
      final fake = await _changeEmail(t);
      await t.tap(_main);
      await settle(t);
      await account.enterCode(t, '123456');
      return fake;
    }),
  ]) {
    testWidgets('AC1: $name: the sixth digit reported twice sends one request',
        (t) async {
      final fake = await open(t);
      fake.requests.clear();
      fake.write = Completer();
      final done = t.widget<Pinput>(find.byType(Pinput)).onCompleted!;
      done('123456');
      await t.idle();
      done('123456');
      await settle(t, 2);
      expect(_writes(fake), [request]);
      await drain(t);
    });
  }

  testWidgets('settings: other languages while one is sent: the screen changes '
      'at once, the last one is sent after the answer', (t) async {
    final fake = await _settings(t);
    final answer = fake.write = Completer();
    for (final name in ['Русский', 'English', 'Azərbaycanca', 'English']) {
      await t.tap(find.byIcon(LucideIcons.globe));
      await settle(t, 6);
      await _tapText(t, name);
    }
    final c = ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
    expect(c.read(localeProvider).languageCode, 'en');
    expect(_writes(fake), ['PATCH /v1/me']);
    answer.complete((500, err('INTERNAL')));
    await settle(t);
    expect([
      for (final r in fake.requests)
        if (r.method != 'GET') r.data
    ], [
      {'locale': 'ru'},
      {'locale': 'en'}
    ]);
    await drain(t);
  });

  testWidgets('settings: the same language again while it is sent', (t) async {
    final fake = await _settings(t);
    final answer = fake.write = Completer();
    Future<void> choose() async {
      await _tapText(t, 'Dil');
      await _tapText(t, 'Azərbaycanca');
    }

    await choose();
    await choose();
    expect(_writes(fake), ['PATCH /v1/me']);
    answer.complete((500, err('INTERNAL')));
    await settle(t);
    await choose();
    expect(_writes(fake), hasLength(2));
    await drain(t);
  });
}
