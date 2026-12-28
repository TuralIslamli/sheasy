// TECH-89: a load that failed must not look like «nothing there».
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart' as api;
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/labeled_text_field.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/features/auth/presentation/sign_in_screen.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_hours_row.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_summary.dart';
import 'package:sheasy/features/clients/data/clients_repository.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/features/clients/presentation/client_detail_screen.dart';
import 'package:sheasy/features/clients/presentation/clients_screen.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/online_booking/presentation/online_booking_screen.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/presentation/conflicts_banner.dart';
import 'package:sheasy/features/schedule/presentation/schedule_conflicts_sheet.dart';
import 'package:sheasy/features/schedule/presentation/schedule_screen.dart';
import 'package:sheasy/features/services/domain/services_providers.dart';
import 'package:sheasy/features/services/presentation/services_screen.dart';
import 'package:sheasy/features/settings/presentation/account_email_screen.dart';

import '../core/api/fake_backend.dart';
import '../core/widgets/visual_check.dart' show loadInter, textColor, useTextScale;
import '../test_me.dart';
import 'appointment_form/appointment_form_test.dart' as form;
import 'auth/auth_harness.dart';
import 'calendar/appointments_harness.dart' show appt;
import 'clients/clients_test.dart' show client;
import 'online_booking/online_booking_harness.dart' show meJson;
import 'schedule/schedule_harness.dart' show conflict, conflictsBody, dayOff;

const _offline = 'İnternet bağlantısı yoxdur';
const _noServices = 'Xidmətləri yükləmək alınmadı';
const _noSearch = 'Axtarış alınmadı';
const _noMore = 'Qalan müştəriləri yükləmək alınmadı';
const _retry = 'Yenidən cəhd et';
const _stale = 'Məlumatlar köhnə ola bilər';
const _unchecked = 'Qrafikdən kənar qeydləri yoxlamaq alınmadı';

const _services = '/v1/services';
const _clients = '/v1/clients';
const _client = '/v1/clients/c1';
const _history = '/v1/clients/c1/appointments';
const _appts = '/v1/appointments';
const _daysOff = '/v1/me/days-off';
const _special = '/v1/me/special-days';
const _conflicts = '/v1/me/schedule-conflicts';
const _hours = '/v1/me/working-hours';
const _legal = '/v1/public/legal';

/// Paths in [down] answer 500 (or nothing when [offline]); [gates] hold them.
class _Api {
  final down = <String>{};
  bool offline = false;
  final gates = <String, Completer<void>>{};

  List<Map<String, Object?>> services = [
    for (final s in form.services) Map<String, Object?>.from(s)
  ];
  List<Map<String, Object?>> clients = [client('c1', 'Kamala')];
  List<Map<String, Object?>> daysOff = [
    dayOff('d1', '2026-12-02', '2026-12-02')
  ];
  Map<String, Object?> conflicts = conflictsBody([]);

  /// Only page 1 of `/v1/clients` fails.
  bool page1Down = false;

  late final fake = FakeBackend((o) async {
    final path = o.uri.path;
    await gates[path]?.future;
    final page = int.parse(o.uri.queryParameters['page'] ?? '0');
    if (down.contains(path) || (page1Down && path == _clients && page == 1)) {
      if (offline) {
        throw DioException.connectionError(requestOptions: o, reason: 'x');
      }
      return (500, err('INTERNAL'));
    }
    if (o.method == 'DELETE') {
      clients.removeWhere((c) => path.endsWith('/${c['id']}'));
      return (204, <String, Object>{});
    }
    if (o.method == 'POST' && path == _daysOff) {
      return (201, dayOff('d2', '2026-12-20', '2026-12-20'));
    }
    if (o.method == 'POST' || o.method == 'PATCH') {
      return (
        o.method == 'POST' ? 201 : 200,
        appt(
            id: 'new',
            startsAt: '2026-12-02T06:00:00Z',
            endsAt: '2026-12-02T07:00:00Z')
      );
    }
    switch (path) {
      case _services:
        return (200, {'items': services});
      case _clients:
        final q = (o.uri.queryParameters['query'] ?? '').toLowerCase();
        final all = [
          for (final c in clients)
            if ((c['name']! as String).toLowerCase().contains(q)) c
        ];
        return (
          200,
          {
            'items': all.skip(page * 20).take(20).toList(),
            'page': page,
            'size': 20,
            'totalItems': all.length,
          }
        );
      case _client:
        return (200, clients.first);
      case _history:
        return (
          200,
          {
            'items': [
              appt(
                  id: 'h1',
                  startsAt: '2026-11-02T06:00:00Z',
                  endsAt: '2026-11-02T07:00:00Z',
                  serviceName: 'Keçmiş xidmət')
            ],
            'page': 0,
            'size': 100,
            'totalItems': 1
          }
        );
      case _appts:
        return (
          200,
          {
            'items': [
              appt(
                  id: 'a1',
                  startsAt: '2026-12-02T08:00:00Z',
                  endsAt: '2026-12-02T09:00:00Z')
            ]
          }
        );
      case _daysOff:
        return (200, {'items': daysOff});
      case _special:
        return (200, {'items': <Object>[]});
      case _conflicts:
        return (200, conflicts);
      case _hours:
        return (
          200,
          {
            'days': [
              for (var wd = 1; wd <= 7; wd++)
                {
                  'weekday': wd,
                  'isWorking': false,
                  'start': null,
                  'end': null,
                  'breaks': <Object>[]
                }
            ]
          }
        );
      case '/v1/me':
        return (200, meJson(onboardedMe));
      case _legal:
        return (200, legalV1);
    }
    return (404, err('NOT_FOUND'));
  });

  int gets(String path) => fake.requests
      .where((r) => r.method == 'GET' && r.uri.path == path)
      .length;
}

class _NoCache extends SecureCache {
  @override
  Future<Box<T>> open<T>(String name) async => throw HiveError('no cache');
  @override
  Future<void> wipe() async {}
}

/// Wednesday 2026-12-02 10:00 Baku.
final _clock = DateTime.utc(2026, 12, 2, 6);

Future<ProviderContainer> _pump(WidgetTester t, _Api a, Widget home,
        {List<Override> overrides = const []}) =>
    pumpAuth(t, a.fake, home: home, size: const Size(390, 1600), overrides: [
      secureCacheProvider.overrideWithValue(_NoCache()),
      bakuTodayProvider.overrideWithValue(DateTime(2026, 12, 2)),
      ...overrides,
    ]);

Widget _tab(Widget w) => Scaffold(body: w);

Finder get _retryButton => find.text(_retry);

Finder _noticeButton() => find.descendant(
    of: find.byType(StaleNotice), matching: find.byType(TextButton));

VoidCallback? _noticeTap(WidgetTester t) =>
    t.widget<TextButton>(_noticeButton()).onPressed;

/// Two taps with no frame between them.
Future<void> _twice(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await t.tap(f, warnIfMissed: false);
  await settle(t, 4);
}

/// The retry of [path] is held: one request for each of the [lists] on the
/// screen, and after it [done].
Future<void> _oneRetry(WidgetTester t, _Api a, String path, Finder button,
    {int lists = 1,
    required void Function() running,
    required void Function() done}) async {
  final before = a.gets(path);
  a.down.remove(path);
  final gate = a.gates[path] = Completer<void>();
  await _twice(t, button);
  final asked = a.fake.requests
      .where((r) => r.method == 'GET' && r.uri.path == path)
      .skip(before)
      .map((r) => r.uri)
      .toList();
  expect(asked, hasLength(lists), reason: 'one request for each list');
  expect(asked.toSet(), hasLength(lists), reason: 'no list asked twice');
  running();
  gate.complete();
  await settle(t, 8);
  done();
  await drain(t);
}

Future<void> _backOnline(WidgetTester t) async {
  final c = ProviderScope.containerOf(t.element(find.byType(MaterialApp)));
  c.read(offlineProvider.notifier).state = true;
  await t.pump();
  c.read(offlineProvider.notifier).state = false;
  await settle(t, 8);
}

Future<void> _openForm(WidgetTester t, _Api a) => form.pumpForm(t, a.fake);

Future<void> _search(WidgetTester t, String q) async {
  await t.enterText(find.byType(TextField).first, q);
  await settle(t, 6);
}

/// The «Müştərilər» tab with 45 clients, scrolled to the end of page 0 while
/// page 1 fails.
Future<ProviderContainer> _failedPage(WidgetTester t, _Api a) async {
  a
    ..clients = [for (var i = 0; i < 45; i++) client('c$i', 'Client $i')]
    ..page1Down = true;
  final c = await pumpAuth(t, a.fake, home: _tab(const ClientsScreen()));
  await _toEnd(t);
  return c;
}

Future<void> _toEnd(WidgetTester t) async {
  await t.drag(find.byType(CustomScrollView), const Offset(0, -5000));
  await settle(t, 6);
}

List<api.Client> _loaded(ProviderContainer c) =>
    c.read(clientsListProvider).requireValue.items;

/// Page 1 waits for [late] and then answers or fails.
class _LatePages extends ClientsRepository {
  _LatePages({required this.fails}) : super(Dio());
  final bool fails;
  final all = [for (var i = 0; i < 45; i++) client('c$i', 'Client $i')];
  final late = Completer<void>();

  @override
  Future<api.ClientPage> list({String? query, int page = 0}) async {
    final rows = all.skip(page * 20).take(20).map(api.Client.fromJson).toList();
    final total = all.length;
    if (page == 1 && !late.isCompleted) {
      await late.future;
      if (fails) throw const ApiError(ApiError.network);
    }
    return api.ClientPage(items: rows, page: page, size: 20, totalItems: total);
  }
}

void main() {
  group('services in the form', () {
    testWidgets('AC1: a 500 shows the error and retry above «Başqa xidmət»',
        (t) async {
      final a = _Api()..down.add(_services);
      await _openForm(t, a);
      expect(find.text(_noServices), findsOneWidget);
      expect(t.getCenter(_retryButton).dy,
          lessThan(t.getCenter(find.text('Başqa xidmət')).dy));
      await drain(t);
    });

    testWidgets('AC1: no network shows err_network', (t) async {
      final a = _Api()
        ..down.add(_services)
        ..offline = true;
      await _openForm(t, a);
      expect(find.text(_offline), findsOneWidget);
      await drain(t);
    });

    testWidgets(
        'AC2 AC19: retry keeps the input; a failed one keeps the '
        'message; one request', (t) async {
      final a = _Api()..down.add(_services);
      await _openForm(t, a);
      await _search(t, 'Kam');
      await t.enterText(find.byType(TextField).last, 'qeyd');
      await t.pump();
      await form.tap(t, _retryButton); // fails again
      expect(find.text(_noServices), findsOneWidget);
      await _oneRetry(t, a, _services, _retryButton, running: () {
        final button =
            t.widget<TextButton>(find.widgetWithText(TextButton, _retry));
        expect(button.onPressed, isNull);
      }, done: () {
        expect(find.text(_noServices), findsNothing);
        expect(find.text('Manikür'), findsOneWidget);
        expect(find.text('Kam'), findsOneWidget);
        expect(find.text('qeyd'), findsOneWidget);
      });
    });

    testWidgets('AC3: «Başqa xidmət» is saved while services are down',
        (t) async {
      final a = _Api()..down.add(_services);
      await _openForm(t, a);
      await form.newClient(t, 'Nigar');
      await form.tap(t, find.text('Başqa xidmət'));
      await t.enterText(
          find.descendant(
              of: find.byWidgetPredicate(
                  (w) => w is LabeledTextField && w.label == 'Xidmətin adı'),
              matching: find.byType(TextField)),
          'Qaş');
      await form.enterPrice(t, '20');
      await form.tap(t, find.text('Saxla'));
      expect(form.sent(a.fake, 'POST').single['serviceName'], 'Qaş');
      await drain(t);
    });

    testWidgets('AC4: an empty list has no message', (t) async {
      final a = _Api()..services = [];
      await _openForm(t, a);
      expect(_retryButton, findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await drain(t);
    });

    testWidgets('AC4: no answer yet shows an indicator, not a message',
        (t) async {
      final a = _Api()..gates[_services] = Completer<void>();
      await _openForm(t, a);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(_retryButton, findsNothing);
      a.gates[_services]!.complete();
      await settle(t, 6);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await drain(t);
    });

    testWidgets('AC5: an edit saved while services are down sends no serviceId',
        (t) async {
      final a = _Api()..down.add(_services);
      await form.pumpForm(t, a.fake, appointment: form.editable());
      await t.enterText(find.byType(TextField).last, 'yeni');
      await t.pump();
      await form.tap(t, find.text('Saxla'));
      final body = form.sent(a.fake, 'PATCH').single;
      expect(body['notes'], 'yeni');
      expect(body.containsKey('serviceId'), isFalse);
      await drain(t);
    });

    testWidgets(
        'AC6: an earlier list stays, with no message, after a failed '
        'reload', (t) async {
      final a = _Api();
      final c = await form.pumpForm(t, a.fake);
      a.down.add(_services);
      c.invalidate(servicesProvider);
      await settle(t, 6);
      expect(c.read(servicesProvider).hasError, isTrue);
      expect(find.text('Manikür'), findsOneWidget);
      expect(_retryButton, findsNothing);
      await drain(t);
    });

    testWidgets('AC18: services load when the network is back', (t) async {
      final a = _Api()
        ..down.add(_services)
        ..offline = true;
      await _openForm(t, a);
      a.down.clear();
      await _backOnline(t);
      expect(find.text('Manikür'), findsOneWidget);
      await drain(t);
    });
  });

  group('client search', () {
    testWidgets(
        'AC7: the new client row, then the error and retry; nobody from '
        'the text before', (t) async {
      final a = _Api();
      await _openForm(t, a);
      await _search(t, 'Kam');
      expect(find.text('Kamala'), findsOneWidget);
      a.down.add(_clients);
      await _search(t, 'Kama');
      expect(find.text('Kamala'), findsNothing);
      final row = t.getCenter(find.text('Yeni müştəri: «Kama»')).dy;
      final error = t.getCenter(find.text(_noSearch)).dy;
      expect(row, lessThan(error));
      expect(error, lessThan(t.getCenter(_retryButton).dy));
      await drain(t);
    });

    testWidgets('AC8 AC19: retry asks for the text once; an edit starts anew',
        (t) async {
      final a = _Api()..down.add(_clients);
      await _openForm(t, a);
      await _search(t, 'Kam');
      a.down.clear();
      a.gates[_clients] = Completer<void>();
      final before = a.gets(_clients);
      await _twice(t, _retryButton);
      expect(a.gets(_clients), before + 1);
      expect(a.fake.requests.last.uri.queryParameters['query'], 'Kam');
      expect(find.text(_noSearch), findsOneWidget,
          reason: 'stays while running');
      a.gates.remove(_clients)!.complete();
      await settle(t, 6);
      expect(find.text(_noSearch), findsNothing);
      expect(find.text('Kamala'), findsOneWidget);

      a.down.add(_clients);
      await _search(t, 'Kama');
      a.down.clear();
      final asked = a.gets(_clients);
      await t.enterText(find.byType(TextField).first, 'Kamal');
      await t.pump();
      expect(find.text(_noSearch), findsNothing);
      await settle(t, 6);
      expect(a.gets(_clients), asked + 1);
      await drain(t);
    });

    testWidgets('AC9: nobody found is not an error', (t) async {
      final a = _Api();
      await _openForm(t, a);
      await _search(t, 'Zzz');
      expect(find.text('Yeni müştəri: «Zzz»'), findsOneWidget);
      expect(_retryButton, findsNothing);
      await drain(t);
    });

    testWidgets('AC18: the search runs again when the network is back',
        (t) async {
      final a = _Api()
        ..down.add(_clients)
        ..offline = true;
      await _openForm(t, a);
      await _search(t, 'Kam');
      a.down.clear();
      await _backOnline(t);
      expect(find.text('Kamala'), findsOneWidget);
      expect(find.text(_offline), findsNothing);
      await drain(t);
    });
  });

  group('days off in the Calendar', () {
    Future<void> open(WidgetTester t, _Api a) =>
        _pump(t, a, _tab(CalendarScreen(clock: _clock)));

    bool marked(WidgetTester t) =>
        t.widget<DaySummary>(find.byType(DaySummary)).isDayOff;

    testWidgets('a one-line notice is 48 high, in the main text colour',
        (t) async {
      await open(t, _Api()..down.add(_daysOff));
      t.view.physicalSize = const Size(393, 852);
      await loadInter(t);
      await settle(t, 2);
      expect(t.getSize(find.byType(StaleNotice)).height, 48);
      expect(textColor(t, find.text(_stale)),
          t.element(_noticeButton()).tokens.textPrimary);
      await drain(t);
    });

    testWidgets('AC10 AC28: one notice above the day; retry marks the day off',
        (t) async {
      final a = _Api()..down.add(_daysOff);
      await open(t, a);
      expect(find.text(_stale), findsOneWidget);
      expect(t.getCenter(find.text(_stale)).dy,
          lessThan(t.getCenter(find.byType(DaySummary)).dy));
      final appts = a.gets(_appts);
      await _oneRetry(t, a, _daysOff, _noticeButton(), running: () {
        expect(_noticeTap(t), isNull);
      }, done: () {
        expect(find.text(_stale), findsNothing);
        expect(marked(t), isTrue);
        expect(a.gets(_appts), appts, reason: 'only what failed');
      });
    });

    // TECH-89 rule 21: what FB-10 added, and the hours row it draws from them.
    for (final path in [_special, _hours]) {
      testWidgets('AC23: $path failed: one notice, no hours row; retry asks '
          'only it', (t) async {
        final a = _Api()..down.add(path);
        await open(t, a);
        expect(find.text(_stale), findsOneWidget);
        expect(find.byType(DayHoursRow), findsNothing);
        final before = (a.gets(_appts), a.gets(_daysOff));
        await _oneRetry(t, a, path, _noticeButton(), running: () {
          expect(_noticeTap(t), isNull);
        }, done: () {
          expect(find.text(_stale), findsNothing);
          expect(find.byType(DayHoursRow), findsOneWidget);
          expect((a.gets(_appts), a.gets(_daysOff)), before);
        });
      });

      testWidgets('AC23: $path fails after it was loaded: no hours row; back '
          'online it returns', (t) async {
        final a = _Api();
        await open(t, a);
        expect(find.byType(DayHoursRow), findsOneWidget);
        a.down.add(path);
        await t.fling(find.byType(ListView).first, const Offset(0, 500), 1000);
        await settle(t, 20);
        expect(find.text(_stale), findsOneWidget);
        expect(find.byType(DayHoursRow), findsNothing);
        a.down.clear();
        await _backOnline(t);
        expect(find.text(_stale), findsNothing);
        expect(find.byType(DayHoursRow), findsOneWidget);
        await drain(t);
      });
    }

    testWidgets(
        'AC11 AC28: both failed with records shown: one notice, both '
        'asked', (t) async {
      final a = _Api();
      await open(t, a);
      a.down.addAll([_appts, _daysOff]);
      final c =
          ProviderScope.containerOf(t.element(find.byType(CalendarScreen)));
      c.invalidate(daysOffProvider);
      await t.fling(find.byType(ListView).first, const Offset(0, 500), 1000);
      await settle(t, 20);
      expect(find.text(_stale), findsOneWidget);
      final (appts, off) = (a.gets(_appts), a.gets(_daysOff));
      a.down.clear();
      await _twice(t, _noticeButton());
      await settle(t, 6);
      expect((a.gets(_appts), a.gets(_daysOff)), (appts + 1, off + 1));
      expect(find.text(_stale), findsNothing);
      await drain(t);
    });

    testWidgets(
        'AC11 AC28: nothing to show: the full error, no notice; retry '
        'asks both and shows loading', (t) async {
      final a = _Api()..down.addAll([_appts, _daysOff]);
      await open(t, a);
      expect(find.text(_stale), findsNothing);
      final off = a.gets(_daysOff);
      a.down.remove(_daysOff);
      await _oneRetry(t, a, _appts, _retryButton, running: () {
        expect(_retryButton, findsNothing, reason: 'skeleton while running');
        expect(a.gets(_daysOff), off + 1);
      }, done: () {
        expect(find.byType(DaySummary), findsOneWidget);
        expect(find.text(_stale), findsNothing);
      });
    });

    testWidgets('AC12: no days off and a good answer: no notice', (t) async {
      final a = _Api()..daysOff = [];
      await open(t, a);
      expect(find.text(_stale), findsNothing);
      await drain(t);
    });

    testWidgets('AC18: days off load when the network is back', (t) async {
      final a = _Api()
        ..down.add(_daysOff)
        ..offline = true;
      await open(t, a);
      a.down.clear();
      await _backOnline(t);
      expect(find.text(_stale), findsNothing);
      expect(marked(t), isTrue);
      await drain(t);
    });
  });

  group('schedule conflicts', () {
    Future<void> open(WidgetTester t, _Api a) =>
        _pump(t, a, const ScheduleScreen());

    _Api two() =>
        _Api()..conflicts = conflictsBody([conflict('a'), conflict('b')]);

    testWidgets(
        'AC13 AC19: a failed check shows a notice; retry shows the '
        'banner', (t) async {
      final a = two()..down.add(_conflicts);
      await open(t, a);
      expect(find.text(_unchecked), findsOneWidget);
      expect(find.byType(ConflictsBanner), findsNothing);
      await _oneRetry(t, a, _conflicts, _noticeButton(), running: () {
        expect(_noticeTap(t), isNull);
        expect(find.byType(ConflictsBanner), findsNothing);
      }, done: () {
        expect(find.text(_unchecked), findsNothing);
        expect(find.byType(ConflictsBanner), findsOneWidget);
      });
    });

    testWidgets(
        'AC14: no banner and no notice for 0 conflicts or a first check '
        'still running', (t) async {
      final a = _Api();
      await open(t, a);
      expect(find.byType(StaleNotice), findsNothing);
      expect(find.byType(ConflictsBanner), findsNothing);
      await drain(t);
      final b = two()..gates[_conflicts] = Completer<void>();
      await open(t, b);
      expect(find.byType(StaleNotice), findsNothing);
      expect(find.byType(ConflictsBanner), findsNothing);
      b.gates[_conflicts]!.complete();
      await settle(t);
      await drain(t);
    });

    testWidgets(
        'AC15: a failed check after saving hours opens no sheet and '
        'shows the notice, not the old banner', (t) async {
      final a = two();
      await open(t, a);
      expect(find.byType(ConflictsBanner), findsOneWidget);
      a.down.add(_conflicts);
      a.gates[_conflicts] = Completer<void>()..complete();
      await t.tap(find.text('Bazar ertəsi'));
      await settle(t);
      await t.tap(find.byType(Switch).first);
      await settle(t, 4);
      await t.tap(find.text('Saxla'));
      await settle(t, 20);
      expect(a.fake.requests.where((r) => r.method == 'PUT'), hasLength(1));
      expect(find.byType(ScheduleConflictsSheet), findsNothing);
      expect(find.text(_unchecked), findsOneWidget);
      expect(find.byType(ConflictsBanner), findsNothing);
      await drain(t);
    });

    for (final (what, action) in [('adding', 'add'), ('deleting', 'delete')]) {
      testWidgets('AC15: the same after $what a day off', (t) async {
        final a = _Api()..daysOff = [dayOff('d1', '2026-12-10', '2026-12-10')];
        await open(t, a);
        a.down.add(_conflicts);
        if (action == 'add') {
          await t.tap(find.text('İstirahət günü əlavə et'));
          await settle(t);
          await t.tap(find.text('20'));
          await settle(t, 4);
          await t.tap(find.text('Saxla'));
        } else {
          await t.tap(find.textContaining('10 dekabr'));
          await settle(t);
          await t.tap(find.text('Sil'));
          await settle(t);
          await t.tap(find.text('Sil').last);
        }
        await settle(t, 20);
        expect(
            a.fake.requests.where(
                (r) => r.method == (action == 'add' ? 'POST' : 'DELETE')),
            hasLength(1));
        expect(find.byType(ScheduleConflictsSheet), findsNothing);
        expect(find.text(_unchecked), findsOneWidget);
        await drain(t);
      });
    }

    testWidgets('an answer that does not parse is a failed check too',
        (t) async {
      final a = two();
      await open(t, a);
      a.conflicts = {'total': 'x'};
      final asked = a.gets(_conflicts);
      await t.tap(find.text('Bazar ertəsi'));
      await settle(t);
      await t.tap(find.byType(Switch).first);
      await settle(t, 4);
      await t.tap(find.text('Saxla'));
      await settle(t, 20);
      expect(a.gets(_conflicts), asked + 2, reason: 'the banner asks again');
      expect(find.text(_unchecked), findsOneWidget);
      expect(find.byType(ConflictsBanner), findsNothing);
      await drain(t);
    });

    testWidgets('AC18: the check runs again when the network is back',
        (t) async {
      final a = two()
        ..down.add(_conflicts)
        ..offline = true;
      await open(t, a);
      a.down.clear();
      await _backOnline(t);
      expect(find.byType(ConflictsBanner), findsOneWidget);
      await drain(t);
    });
  });

  group('next page of clients', () {
    testWidgets('AC16 AC19: 20 clients, the error and retry; retry loads 40',
        (t) async {
      final a = _Api();
      final c = await _failedPage(t, a);
      expect(_loaded(c), hasLength(20));
      expect(find.text(_noMore), findsOneWidget);
      a.page1Down = false;
      final gate = a.gates[_clients] = Completer<void>();
      final before = a.gets(_clients);
      await _twice(t, _retryButton);
      expect(a.gets(_clients), before + 1);
      expect(_retryButton, findsNothing, reason: 'skeleton row instead');
      gate.complete();
      await settle(t, 6);
      expect(_loaded(c), hasLength(40));
      expect(find.text(_noMore), findsNothing);
      await drain(t);
    });

    testWidgets(
        'AC17: scrolling does not ask again; a search drops the message',
        (t) async {
      final a = _Api();
      await _failedPage(t, a);
      final before = a.gets(_clients);
      await t.drag(find.byType(CustomScrollView), const Offset(0, 800));
      await settle(t, 6);
      await _toEnd(t);
      expect(a.gets(_clients), before);
      await t.drag(find.byType(CustomScrollView), const Offset(0, 5000));
      await settle(t, 6);
      await t.enterText(find.byType(TextField), 'Client 4');
      await settle(t, 8);
      await _toEnd(t);
      expect(find.text(_noMore), findsNothing);
      await drain(t);
    });

    for (final fails in [false, true]) {
      test(
          'AC24: a late ${fails ? 'error' : 'answer'} of page 1 after a '
          'deletion is dropped', () async {
        final repo = _LatePages(fails: fails);
        final c = ProviderContainer(
            overrides: [clientsRepositoryProvider.overrideWithValue(repo)]);
        addTearDown(c.dispose);
        c.listen(clientsListProvider, (_, __) {});
        await c.read(clientsListProvider.future);
        final more = c.read(clientsListProvider.notifier).loadMore();
        repo.all.removeWhere((x) => x['id'] == 'c5');
        c.read(clientsListProvider.notifier).remove('c5');
        c.invalidate(clientsListProvider);
        await c.read(clientsListProvider.future);
        repo.late.complete();
        await more;
        expect(c.read(clientsListProvider).requireValue.moreError, isNull);
        await c.read(clientsListProvider.notifier).loadMore();
        final ids = [for (final x in _loaded(c)) x.id];
        // No row twice and none skipped: the first 40 the server has now.
        expect(ids, [for (final x in repo.all.take(40)) x['id']]);
        expect(ids, isNot(contains('c5')));
        expect(ids.toSet(), hasLength(ids.length));
      });
    }

    testWidgets('AC25: a deletion removes the error row; the end asks page 1',
        (t) async {
      final a = _Api();
      final c = await _failedPage(t, a);
      a.page1Down = false;
      a.clients.removeAt(0);
      final before = a.gets(_clients);
      c.read(clientsListProvider.notifier).remove('c0');
      c.invalidate(clientsListProvider);
      await settle(t, 6);
      expect(find.text(_noMore), findsNothing);
      // The reload, then page 1: the end is still in view (TECH-113).
      expect(a.gets(_clients), before + 2);
      expect(a.fake.requests.last.uri.queryParameters['page'], '1');
      expect(_loaded(c), hasLength(40));
      await drain(t);
    });

    testWidgets(
        'AC26: the reload after a deletion failed: the notice and the error at '
        'the end (D-300), no next page', (t) async {
      final a = _Api();
      final c = await _failedPage(t, a);
      a
        ..page1Down = false
        ..down.add(_clients);
      c.read(clientsListProvider.notifier).remove('c0');
      c.invalidate(clientsListProvider);
      await settle(t, 6);
      expect(find.text('Client 0'), findsNothing);
      expect(find.text('Client 1'), findsOneWidget);
      expect(find.byType(StaleNotice), findsOneWidget);
      expect(find.text(_noMore), findsOneWidget);
      final before = a.gets(_clients);
      await c.read(clientsListProvider.notifier).loadMore();
      await c.read(clientsListProvider.notifier).loadMore(retry: true);
      expect(a.gets(_clients), before);
      await drain(t);
    });

    testWidgets('AC18: the failed page loads when the network is back',
        (t) async {
      final a = _Api()..offline = true;
      final c = await _failedPage(t, a);
      a.page1Down = false;
      await _backOnline(t);
      expect(_loaded(c), hasLength(40));
      await drain(t);
    });
  });

  testWidgets(
      'AC21: at 320 and large text the notice puts retry under the '
      'message', (t) async {
    useTextScale(t, 2);
    final a = _Api()..down.add(_conflicts);
    await pumpAuth(t, a.fake,
        home: const ScheduleScreen(), size: const Size(320, 1600));
    final button = t.getRect(_noticeButton());
    expect(button.top,
        greaterThanOrEqualTo(t.getRect(find.text(_unchecked)).bottom));
    expect(button.height, greaterThanOrEqualTo(44));
    await drain(t);
  });

  testWidgets('at 320 three lines of the notice do not touch its edges',
      (t) async {
    final a = _Api()..down.add(_conflicts);
    await pumpAuth(t, a.fake,
        home: const ScheduleScreen(), size: const Size(320, 1600));
    await loadInter(t);
    final box = t.getRect(find.byType(StaleNotice));
    final text = t.getRect(find.text(_unchecked));
    expect(text.height, greaterThanOrEqualTo(54), reason: 'three lines');
    expect(text.top - box.top, greaterThanOrEqualTo(8));
    expect(box.bottom - text.bottom, greaterThanOrEqualTo(8));
    expect(t.getRect(_noticeButton()).left, greaterThanOrEqualTo(text.right));
    expect(textColor(t, find.text(_retry)),
        t.element(_noticeButton()).tokens.textAccent);
    await drain(t);
  });

  // «Retry» is narrower than the smallest button.
  for (final (lang, scale) in [('az', 2.0), ('en', 1.4)]) {
    testWidgets('large text: retry starts where the message does, $lang',
        (t) async {
      useTextScale(t, scale);
      final a = _Api()..down.add(_conflicts);
      await pumpAuth(t, a.fake,
          home: const ScheduleScreen(),
          size: const Size(320, 1600),
          locale: Locale(lang));
      await loadInter(t);
      final texts = find.descendant(
          of: find.byType(StaleNotice), matching: find.byType(Text));
      final text = t.getRect(texts.first);
      expect(t.getRect(texts.last).left, text.left);
      expect(text.top - t.getRect(find.byType(StaleNotice)).top, 8);
      await drain(t);
    });
  }

  group('a background check does not touch the error on the screen', () {
    for (final (name, screen, shown) in [
      ('account e-mail', const AccountEmailScreen(), onboardedMe.email),
      ('profile edit', const ProfileEditScreen(), 'Saxla'),
    ]) {
      testWidgets('$name: the shell asks for the profile every 10 s',
          (t) async {
        final a = _Api()..down.add('/v1/me');
        await _pump(t, a, const MainShell(), overrides: [
          // The real one: [pumpAuth] replaces it.
          meProvider.overrideWith((ref) async => api.MeResponse.fromJson(
              (await ref
                      .watch(apiClientProvider)
                      .get<Map<String, dynamic>>('/v1/me'))
                  .data!)),
        ]);
        unawaited(Navigator.of(t.element(find.byType(MainShell)))
            .push(MaterialPageRoute<void>(builder: (_) => screen)));
        await settle(t);
        expect(_retryButton, findsOneWidget);
        final asked = a.gets('/v1/me');
        final gate = a.gates['/v1/me'] = Completer<void>();
        for (var i = 0; i < 110; i++) {
          await t.pump(const Duration(milliseconds: 100));
          expect(_retryButton, findsOneWidget, reason: '$i');
          expect(find.byType(CircularProgressIndicator), findsNothing);
        }
        expect(a.gets('/v1/me'), greaterThan(asked), reason: 'it did ask');
        gate.complete();
        await settle(t);
        expect(_retryButton, findsOneWidget);
        a.down.clear();
        await settle(t, 110);
        expect(find.text(shown), findsOneWidget);
        await drain(t);
      });
    }

    testWidgets('Calendar: the minute tick leaves the notice alone', (t) async {
      final a = _Api()..down.add(_daysOff);
      final c = await _pump(t, a, _tab(CalendarScreen(clock: _clock)));
      expect(find.text(_stale), findsOneWidget);
      final (appts, off) = (a.gets(_appts), a.gets(_daysOff));
      final gate = a.gates[_appts] = Completer<void>();
      c.read(appointmentsTickProvider.notifier).state++;
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
        if (i == 5) gate.complete();
        expect(find.text(_stale), findsOneWidget);
        expect(_noticeTap(t), isNotNull);
      }
      expect((a.gets(_appts), a.gets(_daysOff)), (appts + 1, off));
      await drain(t);
    });
  });

  group('retry buttons that were there', () {
    testWidgets(
        'AC27: client history: an indicator, one request, then the '
        'history', (t) async {
      final a = _Api()..down.add(_history);
      await _pump(t, a, const ClientDetailScreen(clientId: 'c1'));
      await _oneRetry(t, a, _history, _retryButton, running: () {
        expect(_retryButton, findsNothing);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
      }, done: () {
        expect(find.textContaining('Keçmiş xidmət'), findsOneWidget);
      });
    });

    /// One full-screen or block error: loading instead of it, one request.
    void screen(String name, String path, Widget Function() home,
        Finder Function() shown,
        {Finder Function()? loading, int lists = 1}) {
      testWidgets('AC28: $name', (t) async {
        final a = _Api()..down.add(path);
        await _pump(t, a, home());
        await _oneRetry(t, a, path, _retryButton, lists: lists, running: () {
          expect(_retryButton, findsNothing);
          if (loading != null) expect(loading(), findsWidgets);
        }, done: () {
          expect(shown(), findsWidgets);
        });
      });
    }

    Finder spinner() => find.byType(CircularProgressIndicator);
    screen(
        'client card',
        _client,
        () => const ClientDetailScreen(clientId: 'c1'),
        () => find.text('Kamala'),
        loading: spinner);
    screen('clients list', _clients, () => _tab(const ClientsScreen()),
        () => find.text('Kamala'),
        loading: () => find.bySemanticsLabel('Yüklənir'));
    screen('services', _services, () => const ServicesScreen(),
        () => find.text('Manikür'));
    screen('online booking', '/v1/me', () => const OnlineBookingScreen(),
        () => find.byType(Switch));
    screen('working hours', _hours, () => const ScheduleScreen(),
        () => find.text('Bazar ertəsi'),
        loading: () => find.bySemanticsLabel('Yüklənir'));
    screen('days off', _daysOff, () => const ScheduleScreen(),
        () => find.text('İstirahət günü əlavə et'),
        loading: () => find.bySemanticsLabel('Yüklənir'));
    screen('Home, full error', _appts, () => _tab(HomeScreen(clock: _clock)),
        () => find.textContaining('Könül'),
        lists: 3); // the day, the unclosed (FB-13) and the new ones (BOOK-04)
    screen(
        'Calendar, full error',
        _appts,
        () => _tab(CalendarScreen(clock: _clock)),
        () => find.byType(DaySummary));

    testWidgets('AC28: the notice on Home (StaleNotice)', (t) async {
      final a = _Api();
      await _pump(t, a, _tab(HomeScreen(clock: _clock)));
      a.down.add(_appts);
      await t.fling(
          find.byType(CustomScrollView).first, const Offset(0, 500), 1000);
      await settle(t, 20);
      await _oneRetry(t, a, _appts, _noticeButton(), lists: 3, running: () {
        expect(_noticeTap(t), isNull);
      }, done: () {
        expect(find.byType(StaleNotice), findsNothing);
      });
    });

    for (final broken in [false, true]) {
      testWidgets('AC28: conflicts sheet${broken ? ', bad answer' : ''}',
          (t) async {
        final a = _Api();
        final good = a.conflicts;
        broken ? a.conflicts = {'total': 'x'} : a.down.add(_conflicts);
        await _pump(
          t,
          a,
          Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => showScheduleConflictsSheet(context,
                    initial: ScheduleConflicts.fromJson(
                        conflictsBody([conflict('a')]))),
                child: const Text('open'),
              ),
            ),
          ),
        );
        await t.tap(find.text('open'));
        await settle(t);
        // A row that is gone makes the sheet reload, which fails.
        await t.tap(find.textContaining('Səbinə'));
        await settle(t, 20);
        a.conflicts = good;
        await _oneRetry(t, a, _conflicts, _retryButton, running: () {
          expect(_retryButton, findsNothing);
          expect(find.byType(CircularProgressIndicator), findsOneWidget);
        }, done: () {
          expect(find.byType(ScheduleConflictsSheet), findsNothing);
        });
      });
    }

    testWidgets('AC28: sign-in: two taps send one request', (t) async {
      final a = _Api()..down.add(_legal);
      await _pump(t, a, const SignInScreen());
      await _oneRetry(t, a, _legal, _retryButton, running: () {
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
      }, done: () {
        expect(_retryButton, findsNothing);
      });
    });

    /// Screens that read [meProvider] itself.
    void meScreen(String name, Widget home, Finder Function() shown) {
      testWidgets('AC28: $name', (t) async {
        var calls = 0;
        var fail = true;
        Completer<void>? gate;
        final a = _Api();
        await pumpAuth(t, a.fake, home: home, overrides: [
          meProvider.overrideWith((ref) async {
            calls++;
            await gate?.future;
            if (fail) throw const ApiError(ApiError.unknown);
            return onboardedMe;
          }),
        ]);
        fail = false;
        gate = Completer<void>();
        final before = calls;
        await _twice(t, _retryButton);
        expect(calls, before + 1);
        expect(_retryButton, findsNothing);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        gate.complete();
        await settle(t);
        expect(shown(), findsWidgets);
        await drain(t);
      });
    }

    meScreen('account e-mail', const AccountEmailScreen(),
        () => find.text(onboardedMe.email));
    meScreen(
        'profile edit', const ProfileEditScreen(), () => find.text('Saxla'));
  });
}
