import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sheasy/app.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/navigation/sheasy_fab.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/storage/session_store.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/auth/presentation/sign_in_screen.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/domain/new_bookings.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_cell.dart';
import 'package:sheasy/features/calendar/presentation/widgets/status_tabs.dart';
import 'package:sheasy/features/clients/presentation/client_detail_screen.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../awkward_days.dart';
import '../../core/api/fake_backend.dart';
import '../../test_me.dart';
import '../clients/clients_test.dart' show client;
import 'appointments_harness.dart';

/// The encrypted disk cache kept in memory.
class _MemoryCache extends SecureCache {
  final data = <dynamic, Object?>{};
  @override
  Future<Box<T>> open<T>(String name) async => _MapBox<T>(data);
  @override
  Future<void> wipe() async => data.clear();
}

class _MapBox<T> implements Box<T> {
  _MapBox(this._data);
  final Map<dynamic, Object?> _data;
  @override
  Iterable<dynamic> get keys => _data.keys;
  @override
  T? get(dynamic key, {T? defaultValue}) => _data[key] as T? ?? defaultValue;
  @override
  Future<void> putAll(Map<dynamic, T> entries) async => _data.addAll(entries);
  @override
  Future<void> deleteAll(Iterable<dynamic> keys) async =>
      keys.toList().forEach(_data.remove);
  @override
  Future<int> clear() async {
    final n = _data.length;
    _data.clear();
    return n;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Answers with the appointments as they were when the request came in, so a
/// held answer is an old one.
class _Server {
  _Server(this.items);

  List<Map<String, Object?>> items;
  final cache = _MemoryCache();

  /// The status of the list answers; 0 = no connection, -1 = time is up.
  int status = 200;

  /// Set → list requests wait for it. Each request keeps its own.
  Completer<void>? hold;

  /// Set → the answer of a status change waits for it.
  Completer<void>? holdStatus;
  bool sessionOver = false;

  late final fake = FakeBackend((o) async {
    final path = o.uri.path;
    if (sessionOver) {
      return (
        401,
        err(path.endsWith('refresh') ? 'INVALID_REFRESH_TOKEN' : 'UNAUTHORIZED')
      );
    }
    if (path == '/v1/me/days-off' || path == '/v1/me/special-days') {
      return (200, {'items': <Object>[]});
    }
    if (path == '/v1/me/working-hours') return (200, {'days': closedWeek});
    if (path == '/v1/appointments' && o.method == 'GET') {
      final answer = jsonDecode(jsonEncode({'items': items})) as Object;
      final code = status;
      await hold?.future;
      if (code == 0) {
        throw DioException.connectionError(requestOptions: o, reason: 'offline');
      }
      if (code == -1) {
        throw DioException.receiveTimeout(
            timeout: const Duration(seconds: 20), requestOptions: o);
      }
      return code == 200 ? (200, answer) : (code, err('SERVER_ERROR'));
    }
    if (path == '/v1/appointments') {
      final body = o.data as Map;
      final a = _at(today, 1380, id: 'new', name: 'Yeni Müştəri')
        ..['startsAt'] = body['startsAt'];
      items = [...items, a];
      return (201, a);
    }
    if (path.endsWith('/status')) {
      final id = o.uri.pathSegments[2];
      items = [
        for (final a in items)
          if (a['id'] == id) {...a, ...(o.data as Map).cast()} else a
      ];
      final answer = items.firstWhere((a) => a['id'] == id);
      await holdStatus?.future;
      return (200, answer);
    }
    if (o.method == 'PATCH') {
      final id = o.uri.pathSegments[2];
      items = [
        for (final a in items)
          if (a['id'] == id) {...a, ...(o.data as Map).cast()} else a
      ];
      return (200, items.firstWhere((a) => a['id'] == id));
    }
    final c = client('c-a', _name);
    if (path == '/v1/clients') {
      return (200, {'items': [c], 'page': 0, 'size': 20, 'totalItems': 1});
    }
    if (path == '/v1/clients/c-a/appointments') {
      return (200, {'items': <Object>[], 'page': 0, 'size': 100, 'totalItems': 0});
    }
    if (path == '/v1/clients/c-a' && o.method == 'DELETE') {
      deleteClient();
      return (204, <String, Object>{});
    }
    if (path == '/v1/clients/c-a') return (200, c);
    return (404, err('NOT_FOUND'));
  });

  void deleteClient() => items = [for (final a in items) {...a, 'client': null}];

  List<RequestOptions> get lists => [
        for (final r in fake.requests)
          if (r.path == '/v1/appointments' && r.method == 'GET') r
      ];

  /// The disk cache as text.
  String get disk => cache.data.values.join();
}

const _name = 'Aygün Test';
DateTime get today => bakuToday();
DateTime get yesterday => DateTime(today.year, today.month, today.day - 1);
final _l = lookupAppLocalizations(const Locale('az'));

Map<String, Object?> _at(DateTime day, int minutes,
        {String id = 'a',
        String? name = _name,
        String status = 'scheduled',
        String price = '30.00',
        String source = 'manual'}) =>
    appt(
        id: id,
        startsAt: bakuToUtcIso(day, minutes),
        endsAt: bakuToUtcIso(day, minutes + 60),
        clientName: name,
        status: status,
        priceAmount: price,
        source: source);

/// Not pumpAndSettle: some tabs keep a spinner without a backend.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _minute(WidgetTester tester, [int count = 1]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(seconds: 60));
    await tester.pump();
    await tester.pump();
  }
}

List<Override> _over(_Server server, {bool session = false}) => [
      secureCacheProvider.overrideWithValue(server.cache),
      apiClientProvider.overrideWith((ref) => buildApiDio(
            store: ref.watch(sessionStoreProvider),
            onSessionExpired: () async =>
                session ? ref.read(sessionProvider.notifier).expire() : null,
            onOffline: (v) => ref.read(offlineProvider.notifier).state = v,
            adapter: server.fake,
            debug: false,
          )),
    ];

Future<ProviderContainer> _shell(WidgetTester tester, _Server server,
    {int tab = 0, Size size = const Size(390, 1400)}) async {
  await pumpScreen(tester,
      api: AppointmentsApi([]),
      size: size,
      home: const MainShell(),
      overrides: _over(server));
  final c = ProviderScope.containerOf(tester.element(find.byType(MainShell)));
  c.read(mainTabIndexProvider.notifier).state = tab;
  await _settle(tester);
  server.fake.requests.clear();
  return c;
}

Future<void> _tapLast(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f.last);
  await tester.tap(f.last);
  await _settle(tester);
}

/// Müştərilər → the card → «Müştərini sil» → «Sil», as the master does.
Future<void> _deleteClient(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('nav_tab_clients')));
  await _settle(tester);
  await _tapLast(tester, find.text(_name).hitTestable());
  expect(find.byType(ClientDetailScreen), findsOneWidget);
  await _tapLast(tester, find.text(_l.client_delete));
  await _tapLast(tester, find.text(_l.delete));
  await _settle(tester);
  expect(find.byType(ClientDetailScreen), findsNothing);
}

Finder _in(Type screen, Finder f) =>
    find.descendant(of: find.byType(screen, skipOffstage: false), matching: f);
Finder _text(String s) => find.text(s, skipOffstage: false);
Finder _onScreens(String s) =>
    find.descendant(
        of: find.byWidgetPredicate((w) => w is HomeScreen || w is CalendarScreen,
            skipOffstage: false),
        matching: _text(s));

DateRange _homeRange() => DateRange(today, today);

void main() {
  setUpAll(initBakuTime);

  testWidgets('AC1, AC2: a minute later the new appointment is on Home and in '
      'the Calendar, by one request for each range', (tester) async {
    for (final tab in [0, 1]) {
      final server = _Server([]);
      await _shell(tester, server, tab: tab);
      server.items = [_at(today, 1380, source: 'online')];
      await tester.pump(const Duration(seconds: 50));
      expect(server.fake.requests, isEmpty);
      await tester.pump(const Duration(seconds: 10));
      await _settle(tester);

      expect(_in(HomeScreen, _text(_name)), findsOneWidget);
      expect(_in(CalendarScreen, _text(_name)), findsOneWidget);
      final week = weekRange(today);
      final home = _homeRange();
      String ymd(DateTime d) => d.toIso8601String().substring(0, 10);
      expect([for (final r in server.fake.requests) (r.path, '${r.queryParameters}')], [
        for (final range in [
          home,
          unclosedRange(today),
          newBookingsRange(today),
          week
        ])
          (
            '/v1/appointments',
            '{from: ${ymd(range.from)}, to: ${ymd(range.to)}'
                '${range.status == null ? '' : ', status: scheduled'}'
                '${range.unseen ? ', unseen: true' : ''}}'
          )
      ]);
      expect(server.disk, contains(_name));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('AC2: many rebuilds leave one timer', (tester) async {
    final server = _Server([]);
    final c = await _shell(tester, server);
    for (final tab in [1, 2, 3, 0, 1]) {
      c.read(mainTabIndexProvider.notifier).state = tab;
      await _settle(tester);
    }
    server.fake.requests.clear();
    await _minute(tester, 3);
    expect(server.lists, hasLength(12));
  });

  testWidgets('AC3: cancelled and moved elsewhere → list, sum and dots',
      (tester) async {
    final other = weekRange(today).from == today
        ? DateTime(today.year, today.month, today.day + 1)
        : weekRange(today).from;
    final server = _Server([
      _at(today, 600, id: 'x', name: 'Lalə', status: 'completed'),
      _at(today, 720, id: 'y', name: 'Nigar', status: 'completed', price: '12.00'),
      _at(today, 1380, id: 'z', name: 'Rauf'),
    ]);
    await _shell(tester, server, tab: 1);
    Map<DateTime, int> dots() =>
        tester.widget<CalendarCard>(find.byType(CalendarCard)).dotCounts;
    expect(dots(), {today: 3});
    expect(_in(CalendarScreen, find.textContaining('42')), findsWidgets);

    server.items = [
      _at(today, 600, id: 'x', name: 'Lalə', status: 'completed'),
      _at(today, 720, id: 'y', name: 'Nigar', status: 'cancelled', price: '12.00'),
      _at(other, 1380, id: 'z', name: 'Rauf'),
    ];
    await _minute(tester);
    expect(dots(), {today: 1, other: 1});
    expect(_in(CalendarScreen, find.text('Rauf')), findsNothing);
    expect(_in(CalendarScreen, find.textContaining('42')), findsNothing);
  });

  testWidgets('AC4: scroll, day and tab stay; nothing blinks', (tester) async {
    final week = weekRange(today);
    final day = week.from == today ? week.to : week.from;
    final server = _Server([
      for (var i = 0; i < 9; i++) _at(day, 540 + i * 60, id: 's$i', name: 'Test $i')
    ]);
    await _shell(tester, server, tab: 1, size: const Size(390, 844));
    await tester.tap(find
        .byWidgetPredicate((w) => w is DayCell && w.day == day)
        .hitTestable());
    await _settle(tester);
    await _tapLast(tester,
        find.descendant(of: find.byType(StatusTabs), matching: find.text(_l.cal_status_scheduled)));
    final list = _in(CalendarScreen, find.byType(Scrollable)).first;
    await tester.drag(list, const Offset(0, -300));
    await _settle(tester);
    final offset = tester.state<ScrollableState>(list).position.pixels;
    expect(offset, greaterThan(100));

    server
      ..hold = Completer()
      ..items = [...server.items, _at(day, 1200, id: 'n', name: 'Test yeni')];
    await tester.pump(const Duration(seconds: 60));
    await tester.pump(const Duration(milliseconds: 100));
    expect(server.lists, isNotEmpty);
    expect(find.byType(RefreshProgressIndicator), findsNothing);
    expect(find.byType(AppointmentCard), findsWidgets); // no skeleton
    server.hold!.complete();
    await _settle(tester);

    expect(tester.state<ScrollableState>(list).position.pixels, offset);
    await tester.drag(list, const Offset(0, -2000));
    await _settle(tester);
    expect(find.text('Test yeni'), findsOneWidget);
    await tester.drag(list, const Offset(0, 1500));
    await _settle(tester);
    expect(tester.widget<CalendarCard>(find.byType(CalendarCard)).selectedDay, day);
    expect(tester.widget<StatusTabs>(find.byType(StatusTabs)).current,
        CalendarFilter.scheduled);
  });

  testWidgets('AC5: the focused card keeps its semantics node; nothing is '
      'announced', (tester) async {
    final semantics = tester.ensureSemantics();
    final said = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
        SystemChannels.accessibility, (m) async {
      said.add(m);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockDecodedMessageHandler<Object?>(SystemChannels.accessibility, null));
    for (final (tab, screen) in [(0, HomeScreen), (1, CalendarScreen)]) {
      final server = _Server([_at(today, 1380)]);
      await _shell(tester, server, tab: tab);
      final card = _in(screen, find.text(_name));
      final id = tester.getSemantics(card).id;
      said.clear();
      server.items = [_at(today, 1370, id: 'n', name: 'Yeni'), ...server.items];
      await _minute(tester);
      await _settle(tester);
      expect(_in(screen, find.text('Yeni')), findsOneWidget);
      expect(tester.getSemantics(card).id, id);
      expect(said, isEmpty);
      await tester.pumpWidget(const SizedBox());
    }
    semantics.dispose();
  });

  testWidgets('AC6: nothing on «Müştərilər» and «Ayarlar»', (tester) async {
    for (final tab in [2, 3]) {
      final server = _Server([]);
      await _shell(tester, server, tab: tab);
      await _minute(tester, 2);
      expect(server.lists, isEmpty);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('AC7: nothing under the form, the card, a dialog or a page; '
      'within a minute after it closes', (tester) async {
    final server = _Server([_at(today, 1380)]);
    await _shell(tester, server, tab: 1);
    final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
    final opens = <String, Future<void> Function()>{
      'form': () async => tester.tap(find.byType(SheasyFab)),
      'card': () async => tester.tap(find.byType(AppointmentCard)),
      'dialog': () async => unawaited(showDialog<void>(
          context: nav.context, builder: (_) => const AlertDialog())),
      'page': () async => unawaited(nav.push(
          MaterialPageRoute<void>(builder: (_) => const Scaffold()))),
    };
    for (final MapEntry(key: what, value: open) in opens.entries) {
      await open();
      await _settle(tester);
      if (what == 'form') {
        expect(find.byType(AppointmentFormSheet), findsOneWidget);
        await tester.enterText(find.byType(TextField).last, 'yazdım');
      }
      if (what == 'card') expect(find.byType(AppointmentDetailSheet), findsOneWidget);
      server.fake.requests.clear();
      await _minute(tester, 2);
      expect(server.lists, isEmpty, reason: what);
      if (what == 'form') expect(find.text('yazdım'), findsOneWidget);
      nav.popUntil((r) => r.isFirst);
      await _settle(tester);
      server.fake.requests.clear();
      await _minute(tester);
      expect(server.lists, hasLength(4), reason: what);
    }
  });

  testWidgets('AC8: nothing in the background; one reload on return, then the '
      'minute starts over', (tester) async {
    final server = _Server([]);
    await _shell(tester, server);
    addTearDown(() => tester.binding
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed));
    await tester.pump(const Duration(seconds: 40));
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await _minute(tester, 10);
    expect(server.fake.requests, isEmpty);

    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump(const Duration(seconds: 1));
    expect(server.lists, hasLength(4)); // Home (three lists) and the Calendar
    await tester.pump(const Duration(seconds: 58));
    expect(server.lists, hasLength(4));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(server.lists, hasLength(8));
  });

  testWidgets('AC9: nothing without network; goes on when it is back',
      (tester) async {
    final server = _Server([]);
    final c = await _shell(tester, server);
    // The other timer checks the server every 10 s and would clear the flag.
    server.status = 0;
    final keep = c.listen(offlineProvider, (_, __) {});
    c.read(offlineProvider.notifier).state = true;
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 9500));
      c.read(offlineProvider.notifier).state = true;
    }
    await tester.pump(const Duration(seconds: 3));
    // The check that got through: only the unclosed (FB-13b rule 29) and the
    // new ones (BOOK-04 rule 32).
    expect(server.lists.where((r) => r.queryParameters['status'] == null), isEmpty);
    server.fake.requests.clear();

    server.status = 200;
    c.read(offlineProvider.notifier).state = false;
    await _minute(tester);
    expect(server.lists, hasLength(6));
    keep.close();
  });

  testWidgets('AC10: a range that is loading is not asked for again',
      (tester) async {
    final server = _Server([]);
    await _shell(tester, server);
    server.hold = Completer();
    await tester.drag(_in(HomeScreen, find.byType(CustomScrollView)), const Offset(0, 400));
    await _settle(tester);
    expect(server.lists, hasLength(3));
    await _minute(tester);
    expect(server.lists, hasLength(4)); // the Calendar's only
    server.hold!.complete();
    server.hold = null;
    await _settle(tester);
    await _minute(tester);
    expect(server.lists, hasLength(8));
  });

  testWidgets('AC10: the first load is not asked for again', (tester) async {
    final server = _Server([])..hold = Completer();
    await _shell(tester, server);
    await _minute(tester);
    expect(server.lists, isEmpty);
    server.hold!.complete();
    await _settle(tester);
  });

  for (final status in [500, 429, -1, 0]) {
    testWidgets('AC11: a failed quiet reload ($status) changes nothing',
        (tester) async {
      final server = _Server([_at(today, 1380)]);
      final c = await _shell(tester, server);
      server.status = status;
      // The unclosed ones are read again with the connection (FB-13b rule 29).
      Iterable<RequestOptions> days() =>
          server.lists.where((r) => r.queryParameters['status'] == null);
      await _minute(tester);
      expect(days(), hasLength(2));
      expect(c.read(appointmentsProvider(_homeRange())).hasError, isFalse);
      expect(_text(_l.home_data_stale), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(_in(HomeScreen, find.text(_name)), findsOneWidget);
      await tester.pump(const Duration(seconds: 55));
      expect(days(), hasLength(2));
      expect(server.disk, contains(_name));
    });
  }

  testWidgets('AC12: a quiet reload replaces the load error; a failed one '
      'keeps it', (tester) async {
    for (final (tab, screen, title) in [
      (0, HomeScreen, null),
      (1, CalendarScreen, _l.cal_error_title)
    ]) {
      final server = _Server([_at(today, 1380)])..status = 500;
      await _shell(tester, server, tab: tab);
      final error = title == null
          ? _in(screen, find.text(_l.cal_retry))
          : _in(screen, find.text(title));
      expect(error, findsOneWidget);
      await _minute(tester);
      expect(error, findsOneWidget);
      server.status = 200;
      await _minute(tester);
      expect(error, findsNothing);
      expect(_in(screen, find.text(_name)), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('AC13: 401 without a new token opens the sign-in; no timer left',
      (tester) async {
    final server = _Server([]);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({
      SessionStore.accessTokenKey: 'a',
      SessionStore.refreshTokenKey: 'r',
    });
    await tester.pumpWidget(ProviderScope(
      overrides: [meOverride, ..._over(server, session: true)],
      child: const SheasyApp(),
    ));
    await tester.pump(const Duration(seconds: 3)); // splash
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(MainShell), findsOneWidget);
    server.sessionOver = true;
    await _minute(tester);
    await _settle(tester);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.byType(MainShell), findsNothing);
    server.fake.requests.clear();
    await _minute(tester, 3);
    expect(server.lists, isEmpty);
  });

  for (final now in awkwardDays) {
    testWidgets('AC14: completed meanwhile: the old answer changes neither the '
        'screen nor the cache, $now', (tester) => withClock(Clock.fixed(now), () async {
      // Today: yesterday is not in the Calendar's week on a Monday.
      final server = _Server([_at(today, 540)]);
      await _shell(tester, server);
      final old = server.hold = Completer();
      await _minute(tester);
      expect(server.lists, hasLength(4));
      server.hold = null;
      await tester.tap(find.text(_l.appt_complete));
      await _settle(tester);
      expect(find.text(_l.home_unclosed_title(1)), findsNothing);
      old.complete();
      await _settle(tester);
      expect(find.text(_l.home_unclosed_title(1)), findsNothing);
      expect(server.disk, contains('"status":"completed"'));
      expect(server.disk, isNot(contains('"status":"scheduled"')));
    }));
  }

  for (final quiet in [true, false]) {
    testWidgets(
        quiet
            ? 'AC15, AC17: the client is deleted during a quiet reload'
            : 'AC21: the client is deleted during a pull to refresh',
        (tester) async {
      final server = _Server([_at(today, 1380)]);
      final c = await _shell(tester, server, tab: 1);
      expect(server.disk, contains(_name));
      final old = server.hold = Completer();
      if (quiet) {
        await _minute(tester);
      } else {
        await tester.drag(
            _in(CalendarScreen, find.byType(ListView)), const Offset(0, 400));
        await _settle(tester);
      }
      expect(server.lists, isNotEmpty);
      server.hold = null;
      await _deleteClient(tester);
      old.complete();
      await _settle(tester);
      expect(_onScreens(_name), findsNothing);
      expect(server.disk, isNot(contains(_name)));
      expect(server.disk, isNot(contains('+994')));

      c.read(mainTabIndexProvider.notifier).state = 1;
      server.items = [
        ...server.items,
        _at(today, 1320, id: 'b', name: 'Yeni Müştəri')
      ];
      await _minute(tester);
      await _settle(tester);
      expect(_in(CalendarScreen, find.text('Yeni Müştəri')), findsOneWidget);
      expect(_in(CalendarScreen, find.text(_l.client_deleted)), findsOneWidget);
      expect(server.disk, contains('Yeni Müştəri'));
    });
  }

  testWidgets('AC15: the old answer comes before anything asks again: not cached', (tester) async {
    final server = _Server([_at(today, 1380)]);
    final c = await _shell(tester, server);
    final old = server.hold = Completer();
    await _minute(tester);
    server
      ..hold = null
      ..deleteClient();
    await c.read(appointmentsRepositoryProvider).clearCache();
    old.complete();
    await _settle(tester);
    expect(server.disk, isEmpty);
  });

  testWidgets('AC16: signed out meanwhile: the cache stays empty', (tester) async {
    final server = _Server([_at(today, 1380)]);
    final c = await _shell(tester, server);
    final old = server.hold = Completer();
    await _minute(tester);
    await c.read(sessionProvider.notifier).signOutLocally();
    await tester.pumpWidget(const SizedBox()); // the sign-in replaces the tabs
    old.complete();
    await _settle(tester);
    expect(server.cache.data, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('AC18: after midnight in Baku the new days are asked for',
      (tester) async {
    final server = _Server([]);
    Widget screens(DateTime clock) => Column(children: [
          Expanded(child: HomeScreen(clock: clock)),
          Expanded(child: CalendarScreen(clock: clock)),
        ]);
    // Sunday 7 Jun 2026, 23:59:30 Baku.
    final now = ValueNotifier(DateTime.utc(2026, 6, 7, 19, 59, 30));
    addTearDown(now.dispose);
    await pumpScreen(tester,
        api: AppointmentsApi([]),
        size: const Size(390, 2400),
        overrides: _over(server),
        home: ValueListenableBuilder(
            valueListenable: now, builder: (_, clock, __) => screens(clock)));
    now.value = DateTime.utc(2026, 6, 7, 20, 0, 1);
    await tester.pump();
    await tester.pump(const Duration(seconds: 31));
    await _settle(tester);
    server.fake.requests.clear();
    // What MainShell does every minute.
    ProviderScope.containerOf(tester.element(find.byType(HomeScreen)))
        .read(appointmentsTickProvider.notifier)
        .state++;
    await _settle(tester);
    expect([for (final r in server.lists) '${r.queryParameters}'], unorderedEquals([
      '{from: 2026-06-08, to: 2026-06-08}',
      '{from: 2026-06-08, to: 2026-06-14}',
      '{from: 2026-05-09, to: 2026-06-08, status: scheduled}',
      '{from: 2026-06-08, to: 2026-07-08, status: scheduled, unseen: true}',
    ]));
  });

  testWidgets('AC20: created or edited meanwhile: the old answer is dropped',
      (tester) async {
    for (final create in [true, false]) {
      final server = _Server([_at(today, 1380)]);
      final c = await _shell(tester, server, tab: 1);
      final old = server.hold = Completer();
      await _minute(tester);
      server.hold = null;
      // As the form does after «Yadda saxla».
      final repo = c.read(appointmentsRepositoryProvider);
      // Not awaited alone: the answer needs the test's clock to move.
      final Future<Appointment> saved;
      if (create) {
        saved = repo.create({
          'client': {'name': 'Yeni Müştəri'},
          'serviceName': 'Test',
          'durationMinutes': 60,
          'priceAmount': '30.00',
          'startsAt': bakuToUtcIso(today, 1380),
        });
      } else {
        saved = repo.update('a', {'priceAmount': '77.00'});
      }
      await _settle(tester);
      await saved;
      invalidateAppointmentData(c.invalidate);
      await _settle(tester);
      final now = create ? find.text('Yeni Müştəri') : find.textContaining('77');
      expect(_in(CalendarScreen, now), findsWidgets);
      old.complete();
      await _settle(tester);
      expect(_in(CalendarScreen, now), findsWidgets);
      expect(server.disk, contains(create ? 'Yeni Müştəri' : '77.00'));
      if (!create) expect(server.disk, isNot(contains('30.00')));
      await tester.pumpWidget(const SizedBox());
    }
  });

  group('one range', () {
    late _Server server;
    late ProviderContainer c;
    late final p = appointmentsProvider(DateRange(today, today));

    Future<void> flush(WidgetTester tester) => _settle(tester);
    Future<void> open(WidgetTester tester, _Server s, {bool wait = true}) async {
      FlutterSecureStorage.setMockInitialValues({'sheasy_access_token': 'acc'});
      server = s;
      c = ProviderContainer(overrides: _over(s));
      addTearDown(c.dispose);
      c.listen(p, (_, __) {});
      if (wait) await flush(tester);
    }

    String? name() => c.read(p).valueOrNull?.single.clientName;

    testWidgets('two ticks at once send one request (rule 2)', (tester) async {
      await open(tester, _Server([_at(today, 600)]));
      final before = server.lists.length;
      unawaited(c.read(p.notifier).refreshQuietly());
      unawaited(c.read(p.notifier).refreshQuietly());
      await flush(tester);
      expect(server.lists.length, before + 1);
    });

    testWidgets('a pull that started later wins, on screen and on disk, also '
        'when it fails (rules 9, 10)', (tester) async {
      for (final fails in [false, true]) {
        await open(tester, _Server([_at(today, 600)]));
        final old = server.hold = Completer();
        unawaited(c.read(p.notifier).refreshQuietly());
        await flush(tester);
        server
          ..hold = null
          ..status = fails ? 500 : 200
          ..items = [_at(today, 600, name: 'Yeni')];
        await Future.wait([c.read(p.notifier).refresh(), flush(tester)]);
        expect(c.read(p).hasError, fails);
        old.complete();
        await flush(tester);
        expect(c.read(p).hasError, fails, reason: 'the notice stays');
        expect(name(), fails ? _name : 'Yeni');
        if (!fails) expect(server.disk, isNot(contains(_name)));
      }
    });

    testWidgets('an older list does not overwrite the days another range wrote',
        (tester) async {
      await open(tester, _Server([_at(today, 600)]));
      final repo = c.read(appointmentsRepositoryProvider);
      final old = server.hold = Completer();
      final week = weekRange(today);
      final late = repo.list(week.from, week.to);
      await flush(tester);
      server
        ..hold = null
        ..items = [_at(today, 600, name: 'Yeni')];
      await Future.wait([repo.list(yesterday, today), flush(tester)]);
      old.complete();
      await Future.wait([late, flush(tester)]);
      expect(server.disk, contains('Yeni'));
      expect(server.disk, isNot(contains(_name)));
    });

    testWidgets('the first load, late: the refresh that overtook it stays',
        (tester) async {
      final old = Completer<void>();
      await open(tester, _Server([_at(today, 600)])..hold = old);
      server
        ..hold = null
        ..items = [_at(today, 600, name: 'Yeni')];
      await Future.wait([c.read(p.notifier).refresh(), flush(tester)]);
      expect(name(), 'Yeni');
      old.complete();
      await flush(tester);
      expect(name(), 'Yeni');
    });

    testWidgets('the client is deleted during the first load: it asks again '
        'and never shows the name', (tester) async {
      final old = Completer<void>();
      await open(tester, _Server([_at(today, 600)])..hold = old);
      final seen = <String?>[];
      c.listen(p, (_, next) => seen.addAll([
            for (final a in next.valueOrNull ?? const <Appointment>[]) a.clientName
          ]));
      server
        ..hold = null
        ..deleteClient();
      await c.read(appointmentsRepositoryProvider).clearCache();
      old.complete();
      await flush(tester);
      expect(c.read(p).hasValue, isTrue);
      expect(seen, isNotEmpty);
      expect(seen, everyElement(isNull));
      expect(server.disk, isNot(contains(_name)));
    });

    testWidgets('a status answer that arrives after the client was deleted '
        'does not show the name', (tester) async {
      await open(tester, _Server([_at(today, 600)]));
      final old = server.holdStatus = Completer();
      final change = c.read(p.notifier).changeStatus('a', AppointmentStatus.completed);
      await flush(tester);
      server.deleteClient();
      await c.read(appointmentsRepositoryProvider).clearCache();
      c.invalidate(p);
      await flush(tester);
      expect(name(), isNull);
      final seen = <String?>[];
      c.listen(p, (_, next) => seen.add(next.valueOrNull?.single.clientName));
      old.complete();
      await Future.wait([change, flush(tester)]);
      expect(seen, everyElement(isNull));
      expect(c.read(p).requireValue.single.status, AppointmentStatus.completed);
    });

    testWidgets('a status answer that arrives after another write was accepted: '
        'the range reloads and shows both', (tester) async {
      await open(tester, _Server([_at(today, 600)]));
      final old = server.holdStatus = Completer();
      final change = c.read(p.notifier).changeStatus('a', AppointmentStatus.completed);
      await flush(tester);
      // As the form.
      await Future.wait([
        c
            .read(appointmentsRepositoryProvider)
            .create({'startsAt': bakuToUtcIso(today, 1380)}),
        flush(tester)
      ]);
      c.invalidate(p);
      await flush(tester);
      final before = server.lists.length;
      old.complete();
      await Future.wait([change, flush(tester)]);
      expect(server.lists.length, before + 1);
      expect({for (final a in c.read(p).requireValue) a.id: a.status}, {
        'a': AppointmentStatus.completed,
        'new': AppointmentStatus.scheduled,
      });
    });

    for (final quiet in [true, false]) {
      testWidgets(
          'AC14: the old answer comes between the status change and its reload, '
          'which then fails (${quiet ? 'quiet' : 'pull'})', (tester) async {
        await open(tester, _Server([_at(today, 600)]));
        AppointmentStatus status() => c.read(p).requireValue.single.status;
        final old = server.hold = Completer();
        final n = c.read(p.notifier);
        unawaited(quiet ? n.refreshQuietly() : n.refresh());
        await flush(tester);
        final reload = server.hold = Completer();
        server.status = 500;
        await Future.wait(
            [n.changeStatus('a', AppointmentStatus.completed), flush(tester)]);
        expect(status(), AppointmentStatus.completed);
        old.complete();
        await flush(tester);
        expect(status(), AppointmentStatus.completed);
        reload.complete();
        await flush(tester);
        expect(c.read(p).hasError, isTrue);
        expect(status(), AppointmentStatus.completed);
      });
    }

    testWidgets('a rejected write does not drop a refresh', (tester) async {
      await open(tester, _Server([_at(today, 600)]));
      final gate = server.hold = Completer();
      server.items = [_at(today, 600, name: 'Yeni')];
      unawaited(c.read(p.notifier).refresh());
      await flush(tester);
      server.fake.write = Completer()..complete((409, err('APPOINTMENT_OVERLAP')));
      final write = c.read(appointmentsRepositoryProvider).update('a', {'priceAmount': '1.00'});
      await Future.wait([expectLater(write, throwsA(anything)), flush(tester)]);
      gate.complete();
      await flush(tester);
      expect(name(), 'Yeni');
    });
  });
}
