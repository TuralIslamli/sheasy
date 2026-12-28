// TECH-159: a day saved on the phone after an appointment on it, or its client,
// was changed.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/api/api_models.dart' show AuthTokensResponse;
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/storage/session_store.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/data/appointments_repository.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_empty_state.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_summary.dart';
import 'package:sheasy/features/clients/presentation/client_detail_screen.dart';
import 'package:sheasy/features/home/presentation/widgets/unclosed_block.dart';

import '../../awkward_days.dart';
import '../../core/api/fake_backend.dart';
import '../../test_me.dart';
import '../clients/clients_test.dart' show client;
import 'appointments_harness.dart';

/// 11:00 on Monday 28.12.2026 in Baku.
final monday = DateTime.utc(2026, 12, 28, 7);
final saturday = DateTime(2026, 12, 26);

/// Keeps the appointments and answers as the real server does.
class _Server {
  _Server(this.items);

  final List<Map<String, Object?>> items;
  final clients = [client('c-a', 'Aysel')];
  bool offline = false;

  /// Answer of every write instead of the change.
  (int, Object)? refusal;

  /// The next request answers after it completes, with what is there now.
  Completer<void>? hold;

  late final fake = FakeBackend((o) async {
    final path = o.uri.path;
    final q = o.uri.queryParameters;
    final id = o.uri.pathSegments.length > 2 ? o.uri.pathSegments[2] : '';
    final body = o.data is Map ? (o.data as Map).cast<String, Object?>() : null;
    if (offline) {
      throw DioException.connectionError(requestOptions: o, reason: 'x');
    }
    final (int, Object) reply;
    if (o.method != 'GET' && refusal != null) {
      reply = refusal!;
    } else if (path == '/v1/me/working-hours') {
      reply = (200, {'days': closedWeek});
    } else if (path == '/v1/me/days-off' || path == '/v1/me/special-days') {
      reply = (200, {'items': <Object>[]});
    } else if (path == '/v1/clients') {
      reply = (
        200,
        {'items': clients, 'page': 0, 'size': 20, 'totalItems': clients.length}
      );
    } else if (path == '/v1/clients/$id/appointments') {
      reply = (200, {'items': items, 'page': 0, 'size': 100, 'totalItems': 1});
    } else if (path == '/v1/clients/$id') {
      final c = clients.firstWhere((c) => c['id'] == id)..addAll({...?body});
      for (final a in items) {
        if (a['client'] case final Map old when old['id'] == id) {
          a['client'] = {
            'id': id,
            'name': c['name'],
            'phoneNumber': c['phoneNumber']
          };
        }
      }
      reply = (200, c);
    } else if (path == '/v1/appointments' && o.method == 'GET') {
      String day(Map a) => AppointmentsRepository.dayKey(
          toBaku(DateTime.parse(a['startsAt'] as String)));
      reply = (
        200,
        {
          'items': [
            for (final a in items)
              if (day(a).compareTo(q['from']!) >= 0 &&
                  day(a).compareTo(q['to']!) <= 0 &&
                  (q['status'] == null || q['status'] == a['status']))
                a
          ]
        }
      );
    } else if (path == '/v1/appointments') {
      items.add(_a('new', saturday, 660));
      reply = (201, items.last);
    } else if (path.endsWith('/seen')) {
      items.firstWhere((a) => a['id'] == id)['unseen'] = false;
      reply = (204, <String, Object>{});
    } else if (path.startsWith('/v1/appointments/')) {
      final a = items.firstWhere((a) => a['id'] == id);
      if (body != null) a.addAll(body);
      reply = (200, a);
    } else {
      reply = (404, err('NOT_FOUND'));
    }
    final answer = jsonDecode(jsonEncode(reply.$2)) as Object;
    final wait = hold;
    hold = null;
    await wait?.future;
    return (reply.$1, answer);
  });
}

Map<String, Object?> _a(String id, DateTime day, int minute,
        {String price = '20.00'}) =>
    appt(
        id: id,
        startsAt: bakuToUtcIso(day, minute),
        endsAt: bakuToUtcIso(day, minute + 60),
        clientName: 'Aysel',
        priceAmount: price);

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
    _data.clear();
    return 0;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _BrokenCache extends SecureCache {
  @override
  Future<Box<T>> open<T>(String name) async => throw HiveError('x');
}

/// The real storage; the next [open] waits for [slow].
class _SlowCache extends SecureCache {
  Completer<void>? slow;
  @override
  Future<Box<T>> open<T>(String name) async {
    final wait = slow;
    slow = null;
    await wait?.future;
    return super.open<T>(name);
  }
}

void main() {
  setUpAll(initBakuTime);

  group('the repository, a real box on the disk', () {
    late SessionStore store;
    late SecureCache cache;
    final friday = DateTime(2026, 12, 25);
    final weekStart = DateTime(2026, 12, 21), weekEnd = DateTime(2026, 12, 27);

    void check(String name, Future<void> Function() body) =>
        test(name, () => withClock(Clock.fixed(monday), body));

    setUp(() async {
      FlutterSecureStorage.setMockInitialValues(
          {SessionStore.accessTokenKey: 'a', SessionStore.refreshTokenKey: 'r'});
      final dir = await Directory.systemTemp.createTemp('hive');
      Hive.init(dir.path);
      addTearDown(() async {
        await Hive.close();
        await dir.delete(recursive: true);
      });
      store = SessionStore();
      cache = SecureCache();
    });

    /// The whole last week is saved: «f» on Friday, «a» and «b» on Saturday.
    Future<(AppointmentsRepository, _Server)> saved([SecureCache? own]) async {
      final s = _Server(
          [_a('f', friday, 600), _a('a', saturday, 600), _a('b', saturday, 720)]);
      final repo = AppointmentsRepository(
          buildApiDio(
              store: store,
              onSessionExpired: () async {},
              adapter: s.fake,
              debug: false),
          own ?? cache);
      await repo.list(weekStart, weekEnd);
      return (repo, s);
    }

    /// What the phone shows without a network; null: the day is not loaded.
    Future<List<Appointment>?> day(AppointmentsRepository repo, DateTime d) =>
        repo.cached(d, d);
    Future<Appointment> a(AppointmentsRepository repo) async =>
        (await day(repo, saturday))!.firstWhere((a) => a.id == 'a');

    for (final to in [
      AppointmentStatus.completed,
      AppointmentStatus.noShow,
      AppointmentStatus.cancelled,
    ]) {
      check('159-AC1, AC2: ${to.name}, then back', () async {
        final (repo, _) = await saved();
        await repo.changeStatus('a', to, priceAmount: '35.00');
        expect((await a(repo)).status, to);
        expect((await a(repo)).priceAmount, '35.00');
        await repo.changeStatus('a', AppointmentStatus.scheduled,
            priceAmount: '20.00');
        expect((await a(repo)).status, AppointmentStatus.scheduled);
        expect((await a(repo)).priceAmount, '20.00');
      });
    }

    check('159-AC2: a corrected price', () async {
      final (repo, _) = await saved();
      await repo.update('a', {'priceAmount': '99.00'});
      expect((await a(repo)).priceAmount, '99.00');
    });

    check('159-AC3: moved to another day and to another time', () async {
      final (repo, _) = await saved();
      Future<void> move(String id, DateTime d, int minute) =>
          repo.update(id, {'startsAt': bakuToUtcIso(d, minute)});
      Future<List<String>> ids(DateTime d) async =>
          [for (final x in (await day(repo, d))!) x.id];
      await move('a', friday, 540);
      expect(await ids(saturday), ['b']);
      expect(await ids(friday), ['a', 'f']); // in the order of the server
      await move('b', friday, 660);
      expect(await ids(saturday), isEmpty);
      expect(await ids(friday), ['a', 'f', 'b']);
      await move('a', DateTime(2027, 1, 20), 600); // that day is not saved
      expect(await ids(friday), ['f', 'b']);
      expect(await day(repo, DateTime(2027, 1, 20)), isNull);
    });

    check('159-AC4: a new appointment', () async {
      final (repo, _) = await saved();
      await repo.create({
        'client': {'id': 'c-a'},
        'serviceName': 'Manikür',
        'durationMinutes': 60,
        'priceAmount': '20.00',
        'startsAt': bakuToUtcIso(saturday, 660),
      });
      expect([for (final x in (await day(repo, saturday))!) x.id],
          ['a', 'new', 'b']);
    });

    check('159-AC5: the other days of the week stay', () async {
      final (repo, _) = await saved();
      await repo.changeStatus('a', AppointmentStatus.completed);
      expect((await day(repo, friday))!.single.id, 'f');
      expect(await day(repo, weekStart), isEmpty);
      expect(await day(repo, weekEnd), isEmpty);
    });

    for (final code in [500, 409, null]) {
      check('159-AC6: refused with ${code ?? 'no network'}', () async {
        final (repo, s) = await saved();
        Future<Map<dynamic, Object?>> disk() async => Map.of(
            (await cache.open<String>(AppointmentsRepository.boxName)).toMap());
        final before = await disk();
        s.offline = code == null;
        if (code != null) s.refusal = (code, err('X'));
        await expectLater(
            repo.changeStatus('a', AppointmentStatus.completed), throwsA(anything));
        expect(await disk(), before);
      });
    }

    check('159-AC7: a list asked for before the change arrives after it',
        () async {
      final (repo, s) = await saved();
      final late = s.hold = Completer<void>();
      final list = repo.list(weekStart, weekEnd);
      while (s.hold != null) {
        await Future<void>.delayed(Duration.zero);
      }
      await repo.changeStatus('a', AppointmentStatus.completed);
      late.complete();
      await list;
      expect((await a(repo)).status, AppointmentStatus.completed);
    });

    check('159-AC8: the storage does not open', () async {
      final (repo, _) = await saved(_BrokenCache());
      final done = await repo.changeStatus('a', AppointmentStatus.completed);
      expect(done.status, AppointmentStatus.completed);
    });

    for (final next in [false, true]) {
      check('159-AC9: signed out before the answer (another signed in: $next)',
          () async {
        final (repo, s) = await saved();
        final late = s.hold = Completer<void>();
        final change = repo.changeStatus('a', AppointmentStatus.completed);
        while (s.hold != null) {
          await Future<void>.delayed(Duration.zero);
        }
        await SessionNotifier(store, cache).signOutLocally();
        if (next) {
          await store.startSession(const AuthTokensResponse(
              accessToken: 'b',
              refreshToken: 'b',
              tokenType: 'Bearer',
              expiresInSeconds: 900,
              refreshExpiresInSeconds: 9000));
        }
        late.complete();
        await expectLater(change, throwsA(anything));
        expect((await cache.open<String>(AppointmentsRepository.boxName)).keys,
            isEmpty);
      });
    }

    /// Everything the phone has.
    Future<String> disk() async =>
        '${(await cache.open<String>(AppointmentsRepository.boxName)).toMap()}';

    /// Starts [send]; its answer is ready but waits for the completer.
    Future<(Completer<void>, Future<Appointment>)> held(
        _Server s, Future<Appointment> Function() send) async {
      final late = s.hold = Completer<void>();
      final change = send();
      while (s.hold != null) {
        await Future<void>.delayed(Duration.zero);
      }
      return (late, change);
    }

    for (final (how, now) in <(String, Map<String, Object?>?)>[
      ('a new name', {'id': 'c-a', 'name': 'Nigar', 'phoneNumber': '+994502221409'}),
      ('a new phone', {'id': 'c-a', 'name': 'Aysel', 'phoneNumber': '+994501112233'}),
      ('deleted', null),
    ]) {
      check('159-AC16: the client changed while the write was on its way: $how',
          () async {
        final (repo, s) = await saved();
        final (late, change) = await held(
            s, () => repo.changeStatus('a', AppointmentStatus.completed));
        for (final a in s.items) {
          a['client'] = now;
        }
        await repo.clearCache();
        await repo.list(weekStart, weekEnd);
        late.complete();
        expect((await change).status, AppointmentStatus.completed);
        if (now?['name'] != 'Aysel') expect(await disk(), isNot(contains('Aysel')));
        if (now?['phoneNumber'] != '+994502221409') {
          expect(await disk(), isNot(contains('+994502221409')));
        }
        expect(await day(repo, saturday), isNull);
        expect((await day(repo, friday))!.single.id, 'f');
        await repo.list(weekStart, weekEnd); // the screens reload
        expect((await a(repo)).status, AppointmentStatus.completed);
      });
    }

    check('159-AC17: the answers of two changes in the other order', () async {
      final (repo, s) = await saved();
      final (late, first) = await held(
          s, () => repo.changeStatus('a', AppointmentStatus.completed));
      await repo.changeStatus('a', AppointmentStatus.cancelled);
      expect((await a(repo)).status, AppointmentStatus.cancelled);
      late.complete();
      await first;
      expect(await day(repo, saturday), isNull);
      expect((await day(repo, friday))!.single.id, 'f');
    });

    check('159-AC17: the later change moved it to another day', () async {
      final (repo, s) = await saved();
      final (late, first) = await held(
          s, () => repo.changeStatus('a', AppointmentStatus.completed));
      await repo.update('a', {'startsAt': bakuToUtcIso(friday, 660)});
      expect((await day(repo, friday))!.length, 2);
      late.complete();
      await first;
      expect(await day(repo, saturday), isNull);
      expect(await day(repo, friday), isNull);
      expect(await day(repo, weekStart), isEmpty);
    });

    check('rule 13: a list asked for after the change has arrived before its '
        'answer', () async {
      final (repo, s) = await saved();
      final (late, change) = await held(
          s, () => repo.changeStatus('a', AppointmentStatus.completed));
      s.items[1]['priceAmount'] = '99.00'; // on another phone
      await repo.list(weekStart, weekEnd);
      late.complete();
      await change;
      expect(await day(repo, saturday), isNull);
      expect((await day(repo, friday))!.single.id, 'f');
    });

    check('rule 13: the client changes while the answer waits for the storage',
        () async {
      final slow = cache = _SlowCache();
      final (repo, s) = await saved();
      final late = slow.slow = Completer();
      final change = repo.changeStatus('a', AppointmentStatus.completed);
      await pumpEventQueue();
      expect(slow.slow, isNull); // the answer is here
      for (final a in s.items) {
        a['client'] = null;
      }
      await repo.clearCache();
      await repo.list(weekStart, weekEnd);
      late.complete();
      await change;
      expect(await disk(), isNot(contains('Aysel')));
    });

    /// The saved week with «a» new (BOOK-04).
    Future<(AppointmentsRepository, _Server)> savedNew([SecureCache? own]) async {
      final (repo, s) = await saved(own);
      s.items[1].addAll({'source': 'online', 'unseen': true});
      await repo.list(weekStart, weekEnd);
      return (repo, s);
    }

    check('M-AC40: an accepted mark changes only the flag of its booking',
        () async {
      final (repo, _) = await savedNew();
      final was = await disk();
      expect(was, contains('"unseen":true'));
      await repo.markSeen('a', session: store.session);
      expect(await disk(), was.replaceFirst('"unseen":true', '"unseen":false'));
      expect(await day(repo, DateTime(2027, 1, 20)), isNull);
    });

    check('M-AC40: the day is not saved: it is not made', () async {
      final (repo, _) = await savedNew();
      await (await cache.open<String>(AppointmentsRepository.boxName))
          .delete(AppointmentsRepository.dayKey(saturday));
      await repo.markSeen('a', session: store.session);
      expect(await day(repo, saturday), isNull);
      expect((await day(repo, friday))!.single.id, 'f');
    });

    check('M-AC40: a list asked for before the mark arrives after it', () async {
      final (repo, s) = await savedNew();
      final late = s.hold = Completer<void>();
      final list = repo.list(weekStart, weekEnd);
      await pumpEventQueue();
      expect(s.hold, isNull); // answered, on its way
      await repo.markSeen('a', session: store.session);
      late.complete();
      expect((await list)[1].unseen, isTrue);
      expect((await a(repo)).unseen, isFalse);
    });

    check('M-AC40: the storage does not open: no error', () async {
      final (repo, _) = await savedNew(_BrokenCache());
      await repo.markSeen('a', session: store.session);
    });

    for (final slow in [false, true]) {
      check('M-AC40: signed out while the mark is on its way '
          '${slow ? 'to the storage' : 'from the server'}', () async {
        final storage = cache = _SlowCache();
        final (repo, s) = await savedNew();
        final late = Completer<void>();
        slow ? storage.slow = late : s.hold = late;
        final mark = repo.markSeen('a', session: store.session);
        final done = expectLater(mark, slow ? completes : throwsA(anything));
        await pumpEventQueue();
        expect(slow ? storage.slow : s.hold, isNull);
        await SessionNotifier(store, cache).signOutLocally();
        late.complete();
        await done;
        expect((await cache.open<String>(AppointmentsRepository.boxName)).keys,
            isEmpty);
      });
    }

    for (final first in ['status', 'mark']) {
      for (final answered in ['status', 'mark']) {
        check('M-AC41: the mark and a new status on their way together: the '
            'server took the $first first, the answer of the $answered came '
            'first', () async {
          final (repo, s) = await savedNew();
          final late = {'status': Completer<void>(), 'mark': Completer<void>()};
          final sent = <String, Future<void>>{};
          for (final what in [first, first == 'mark' ? 'status' : 'mark']) {
            s.hold = late[what];
            sent[what] = what == 'mark'
                ? repo.markSeen('a', session: store.session)
                : repo.changeStatus('a', AppointmentStatus.completed);
            await pumpEventQueue();
            expect(s.hold, isNull);
          }
          for (final what in [answered, answered == 'mark' ? 'status' : 'mark']) {
            late[what]!.complete();
            await sent[what];
          }
          final now = await day(repo, saturday);
          for (final x in now ?? const <Appointment>[]) {
            if (x.id != 'a') continue;
            expect(x.unseen, isFalse);
            expect(x.status, AppointmentStatus.completed);
          }
          expect(await disk(), isNot(contains('"unseen":true')));
          expect((await day(repo, friday))!.single.id, 'f');
        });
      }
    }

    for (final next in [false, true]) {
      check('159-AC18: the session ended before the loaded days were written '
          '(another signed in: $next)', () async {
        final slow = cache = _SlowCache();
        final (repo, _) = await saved();
        final late = slow.slow = Completer();
        final list = repo.list(weekStart, weekEnd);
        await pumpEventQueue();
        expect(slow.slow, isNull); // the answer is here, the storage is not open
        await SessionNotifier(store, cache).signOutLocally();
        if (next) {
          await cache.wipe(); // as the sign-in does
          await store.startSession(const AuthTokensResponse(
              accessToken: 'b',
              refreshToken: 'b',
              tokenType: 'Bearer',
              expiresInSeconds: 900,
              refreshExpiresInSeconds: 9000));
        }
        late.complete();
        expect(await list, hasLength(3)); // it was the answer of that session
        expect((await cache.open<String>(AppointmentsRepository.boxName)).keys,
            isEmpty);
      });
    }
  });

  group('the app', () {
    late _MemoryCache cache;
    setUp(() => cache = _MemoryCache());

    Future<void> settle(WidgetTester t, [int n = 25]) async {
      for (var i = 0; i < n; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    Future<ProviderContainer> open(WidgetTester t, _Server s) async {
      await pumpScreen(t,
          api: AppointmentsApi([]),
          size: const Size(390, 1600),
          scaffold: false,
          home: const MainShell(),
          overrides: [
            bookedMe,
            secureCacheProvider.overrideWithValue(cache),
            apiClientProvider.overrideWith((ref) => buildApiDio(
                  store: ref.watch(sessionStoreProvider),
                  onSessionExpired: () async {},
                  onOffline: (v) => ref.read(offlineProvider.notifier).state = v,
                  adapter: s.fake,
                  debug: false,
                )),
          ]);
      return ProviderScope.containerOf(t.element(find.byType(MainShell)));
    }

    /// «Təqvim» on [day], as after a tap on it.
    Future<void> show(WidgetTester t, ProviderContainer c, DateTime day) async {
      await t.tap(find.byKey(const ValueKey('nav_tab_calendar')));
      c.read(calendarFocusDayProvider.notifier).state = day;
      await settle(t);
    }

    Finder inCalendar(Finder f) =>
        find.descendant(of: find.byType(CalendarScreen), matching: f);
    Finder onCard(String text) =>
        find.descendant(of: find.byType(AppointmentCard), matching: find.text(text));

    Future<void> closeAt(DateTime now, WidgetTester t) async {
      final today = bakuToday();
      // On a Monday yesterday is in another week; else the last Saturday.
      final day = DateTime(today.year, today.month,
          today.day - (today.weekday == 1 ? 1 : today.weekday + 1));
      final s = _Server([_a('a', day, 600)]);
      final c = await open(t, s);
      await show(t, c, day);
      expect(onCard('Gözlənilir'), findsOneWidget);
      await show(t, c, today);

      await t.tap(find.byKey(const ValueKey('nav_tab_home')));
      await settle(t);
      final asked = s.fake.requests.length;
      await t.tap(find.descendant(
          of: find.byType(UnclosedCard), matching: find.byType(FilledButton)));
      await settle(t);
      // 159-AC10: the write, the three lists of Home (BOOK-04), the week of the
      // Calendar and the clients.
      expect(
          [for (final r in s.fake.requests.skip(asked)) '${r.method} ${r.path}'],
          [
            'POST /v1/appointments/a/status',
            for (var i = 0; i < 4; i++) 'GET /v1/appointments',
            'GET /v1/clients',
          ]);

      s.offline = true;
      await show(t, c, day);
      expect(onCard('Gözlənilir'), findsNothing);
      expect(onCard('Tamamlandı'), findsOneWidget);
      expect(find.text('Məlumatlar köhnə ola bilər'), findsWidgets);
      expect(t.takeException(), isNull);
    }

    for (final now in awkwardDays) {
      testWidgets('159-AC1, AC10: closed on Home, then no network, $now',
          (t) => withClock(Clock.fixed(now), () => closeAt(now, t)));
    }

    testWidgets('rule 10: a day that was not opened is not an empty one',
        (t) => withClock(Clock.fixed(monday), () async {
              final s = _Server([_a('a', saturday, 600)]);
              final c = await open(t, s);
              s.offline = true;
              await show(t, c, saturday);
              expect(find.byType(CalendarEmptyState), findsNothing);
              expect(find.byType(DaySummary), findsNothing);
              expect(inCalendar(find.text('İnternet bağlantısı yoxdur')),
                  findsOneWidget);
            }));

    testWidgets('the month cannot load, the days of the phone are on the screen: '
        'they show the change too', (t) => withClock(Clock.fixed(monday), () async {
      final s = _Server([_a('a', saturday, 600)]);
      final c = await open(t, s);
      await show(t, c, saturday);
      final range = monthRange(saturday);
      final days = c.listen(cachedDaysProvider(range), (_, __) {});
      await settle(t, 3);
      expect(days.read().requireValue[saturday]!.single.status,
          AppointmentStatus.scheduled);
      unawaited(c
          .read(appointmentsProvider(weekRange(saturday)).notifier)
          .changeStatus('a', AppointmentStatus.completed));
      await settle(t);
      expect(days.read().requireValue[saturday]!.single.status,
          AppointmentStatus.completed);
    }));

    /// Edits the client in the card; «Saxla».
    Future<void> edit(WidgetTester t, _Server s, int field, String text,
        {void Function()? before}) async {
      unawaited(Navigator.of(t.element(find.byType(CalendarScreen))).push(
          MaterialPageRoute<void>(
              builder: (_) => const ClientDetailScreen(clientId: 'c-a'))));
      await settle(t);
      await t.tap(find.byTooltip('Redaktə et'));
      await settle(t);
      await t.enterText(find.byType(TextField).at(field), text);
      await settle(t);
      before?.call();
      await t.tap(find.text('Saxla'));
      await settle(t);
    }

    for (final (what, field, text, old) in [
      ('AC12: the name', 0, 'Nigar', 'Aysel'),
      ('AC13: the phone', 1, '501112233', '+994502221409'),
    ]) {
      testWidgets('159-$what of the client is changed, then no network',
          (t) => withClock(Clock.fixed(monday), () async {
                final s = _Server([_a('a', saturday, 600)]);
                final c = await open(t, s);
                await show(t, c, saturday);
                expect(onCard('Aysel'), findsOneWidget);
                await show(t, c, bakuToday());
                expect('${cache.data}', contains(old));

                await edit(t, s, field, text);
                s.offline = true;
                Navigator.of(t.element(find.byType(ClientDetailScreen))).pop();
                await settle(t);
                expect('${cache.data}', isNot(contains(old)));
                await show(t, c, saturday);
                expect(inCalendar(find.text('Aysel')), findsNothing);
                expect(find.byType(CalendarEmptyState), findsNothing);
                expect(inCalendar(find.text('İnternet bağlantısı yoxdur')),
                    findsOneWidget);
                expect(t.takeException(), isNull);
              }));
    }

    for (final (how, field, text) in [
      ('500', 0, 'Nigar'),
      ('no network', 0, 'Nigar'),
      ('notes only', 2, 'Allergiya'),
    ]) {
      testWidgets('159-AC14: $how: the saved days stay',
          (t) => withClock(Clock.fixed(monday), () async {
                final s = _Server([_a('a', saturday, 600)]);
                final c = await open(t, s);
                await show(t, c, saturday);
                await show(t, c, bakuToday());
                await edit(t, s, field, text, before: () {
                  if (how == '500') s.refusal = (500, err('INTERNAL'));
                  if (how == 'no network') s.offline = true;
                });
                expect(s.fake.requests.where((r) => r.method == 'PATCH'),
                    hasLength(1));
                s.offline = true;
                Navigator.of(t.element(find.byType(CalendarScreen, skipOffstage: false)))
                    .popUntil((r) => r.isFirst);
                await settle(t);
                await show(t, c, saturday);
                expect(onCard('Aysel'), findsOneWidget);
                expect(onCard('Gözlənilir'), findsOneWidget);
              }));
    }
  });
}

