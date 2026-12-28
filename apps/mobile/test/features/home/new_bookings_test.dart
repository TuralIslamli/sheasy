// BOOK-04b: new online bookings on Home, on their own screen and in the
// Calendar, and the mark «seen» (M-AC1…M-AC43, M-AC46, M-AC47).
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart'
    show AuthTokensResponse, BookingReadiness;
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/providers/launcher_provider.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/features/calendar/data/appointments_repository.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/domain/new_bookings.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_cell.dart';
import 'package:sheasy/features/calendar/presentation/widgets/online_badge.dart';
import 'package:sheasy/features/clients/presentation/client_detail_screen.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/home/presentation/new_bookings_screen.dart';
import 'package:sheasy/features/home/presentation/unclosed_screen.dart';
import 'package:sheasy/features/home/presentation/widgets/home_header.dart';
import 'package:sheasy/features/home/presentation/widgets/new_bookings_block.dart';
import 'package:sheasy/features/home/presentation/widgets/share_booking_banner.dart';
import 'package:sheasy/features/home/presentation/widgets/today_summary_card.dart';
import 'package:sheasy/features/home/presentation/widgets/unclosed_block.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/features/schedule/presentation/schedule_conflicts_sheet.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../awkward_days.dart';
import '../../core/api/fake_backend.dart';
import '../../core/widgets/visual_check.dart';
import '../../test_me.dart';
import '../calendar/appointments_harness.dart';
import '../clients/clients_test.dart' show client;
import '../schedule/schedule_harness.dart' show conflict, conflictsBody;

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
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Filters the lists as the server does.
class _Server {
  _Server(this.items);

  List<Map<String, Object?>> items;
  final cache = _MemoryCache();
  bool offline = false;

  /// The status of the answers of the list of new ones and of `/seen`.
  int newStatus = 200;

  /// The lists of Home that answer 500: 'today', 'unclosed', 'new'.
  Set<String> failing = {};

  /// Set → these lists wait for it.
  Completer<void>? holdLists;

  static String listOf(RequestOptions r) => switch (r.uri.queryParameters) {
        {'unseen': _} => 'new',
        {'status': _} => 'unclosed',
        final q => q['from'] == q['to'] ? 'today' : 'week',
      };
  int seenStatus = 204;

  /// Set → `/seen` waits for it.
  Completer<void>? holdSeen;

  late final fake = FakeBackend((o) async {
    if (offline) {
      throw DioException.connectionError(requestOptions: o, reason: 'offline');
    }
    final path = o.uri.path;
    final q = o.uri.queryParameters;
    if (path == '/v1/me/days-off' || path == '/v1/me/special-days') {
      return (200, {'items': <Object>[]});
    }
    if (path == '/v1/me/working-hours') return (200, {'days': closedWeek});
    if (path == '/v1/appointments') {
      await holdLists?.future;
      if (failing.contains(listOf(o))) return (500, err('INTERNAL'));
      if (q['unseen'] == 'true' && newStatus != 200) {
        return (newStatus, err('INTERNAL'));
      }
      return (
        200,
        {
          'items': [
            for (final a in items)
              if (_day(a).compareTo(q['from']!) >= 0 &&
                  _day(a).compareTo(q['to']!) <= 0 &&
                  (q['status'] == null || a['status'] == q['status']) &&
                  (q['unseen'] != 'true' || a['unseen'] == true))
                {...a}
          ]
        }
      );
    }
    if (path.endsWith('/seen')) {
      final status = seenStatus;
      await holdSeen?.future;
      if (offline) {
        throw DioException.connectionError(requestOptions: o, reason: 'offline');
      }
      if (status != 204) return (status, err(status == 404 ? 'NOT_FOUND' : 'X'));
      items = [
        for (final a in items)
          if (a['id'] == o.uri.pathSegments[2]) {...a, 'unseen': false} else a
      ];
      return (204, <String, Object>{});
    }
    if (path.endsWith('/status')) {
      final id = o.uri.pathSegments[2];
      items = [
        for (final a in items)
          if (a['id'] == id) {...a, ...(o.data as Map).cast()} else a
      ];
      return (200, items.firstWhere((a) => a['id'] == id));
    }
    if (path.startsWith('/v1/clients/')) {
      return path.endsWith('/appointments')
          ? (
              200,
              {'items': items, 'page': 0, 'size': 100, 'totalItems': items.length}
            )
          : (200, client('c', 'Leyla'));
    }
    if (path == '/v1/clients') {
      return (200, {'items': <Object>[], 'page': 0, 'size': 20, 'totalItems': 0});
    }
    return (404, err('NOT_FOUND'));
  });

  static String _day(Map a) => AppointmentsRepository.dayKey(
      toBaku(DateTime.parse(a['startsAt'] as String)));

  List<String> get seen => [
        for (final r in fake.requests)
          if (r.uri.path.endsWith('/seen')) '${r.method} ${r.uri.path}'
      ];
  List<String> get newLists => [
        for (final r in fake.requests)
          if (r.uri.queryParameters['unseen'] != null) r.uri.query
      ];
}

DateTime get _today => bakuToday();
DateTime _in(int days) =>
    DateTime(_today.year, _today.month, _today.day + days);

/// An online booking nobody has opened: [days] from today, at [time] in Baku.
Map<String, Object?> _new(String id, int days, String time,
    {String? name,
    bool deleted = false,
    String service = 'Manikür',
    bool unseen = true,
    String source = 'online',
    String status = 'scheduled',
    int minutes = 45}) {
  final [h, m] = [for (final p in time.split(':')) int.parse(p)];
  return {
    ...appt(
        id: id,
        startsAt: bakuToUtcIso(_in(days), h * 60 + m),
        endsAt: bakuToUtcIso(_in(days), h * 60 + m + minutes),
        clientName: deleted ? null : name ?? 'Client $id',
        serviceName: service,
        source: source,
        status: status),
    'unseen': unseen,
  };
}

Future<void> _settle(WidgetTester t, [int n = 12]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

Future<ProviderContainer> _open(WidgetTester t, _Server s,
    {Size size = const Size(390, 1600),
    Locale locale = const Locale('az'),
    bool dark = false,
    bool debug = false,
    int tab = 0,
    List<Override>? overrides}) async {
  await pumpScreen(t,
      api: AppointmentsApi([]),
      size: size,
      dark: dark,
      locale: locale,
      scaffold: false,
      home: const MainShell(),
      overrides: [
        secureCacheProvider.overrideWithValue(s.cache),
        telLauncherProvider.overrideWithValue((_) async => false),
        externalLauncherProvider.overrideWithValue((_, __) async => true),
        apiClientProvider.overrideWith((ref) => buildApiDio(
              store: ref.watch(sessionStoreProvider),
              onSessionExpired: () async {},
              onOffline: (v) => ref.read(offlineProvider.notifier).state = v,
              adapter: s.fake,
              debug: debug,
            )),
        ...overrides ?? [bookedMe],
      ]);
  final c = ProviderScope.containerOf(t.element(find.byType(MainShell)));
  c.read(mainTabIndexProvider.notifier).state = tab;
  await _settle(t);
  s.fake.requests.clear();
  return c;
}

Future<void> _minute(WidgetTester t) async {
  await t.pump(const Duration(seconds: 60));
  await _settle(t);
}

Future<void> _pull(WidgetTester t) async {
  await t.drag(find.byType(CustomScrollView).first, const Offset(0, 400));
  await _settle(t, 30);
}

/// Starts at 23:58 in Baku, on a Wednesday if no [day] of December is given;
/// the time goes on with `pump`.
Future<void> _evening(WidgetTester t, Future<void> Function() body,
    {int day = 23}) {
  final from = t.binding.clock.now();
  final start = DateTime.utc(2026, 12, day, 19, 58);
  return withClock(
      Clock(() => start.add(t.binding.clock.now().difference(from))), body);
}

/// To a minute after midnight, with [check] in every frame around it.
Future<void> _midnight(WidgetTester t, void Function() check) async {
  await t.pump(untilBakuMidnight() - const Duration(milliseconds: 200));
  for (var i = 0; i < 40; i++) {
    await t.pump(const Duration(milliseconds: 50));
    check();
  }
  await _minute(t);
  check();
}

/// The lines [text] is painted in. Needs [loadInter].
List<String> _lines(WidgetTester t, Finder text) {
  final p = t.renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)));
  final s = p.text.toPlainText();
  final lines = <int, String>{};
  for (var i = 0; i < s.length; i++) {
    final box = p
        .getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1))
        .first;
    lines.update(box.top.round(), (l) => l + s[i], ifAbsent: () => s[i]);
  }
  return [
    for (final l in lines.values) l.replaceAll('\u00a0', ' ').trim()
  ];
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await _settle(t);
}

Future<void> _back(WidgetTester t) async {
  t.state<NavigatorState>(find.byType(Navigator).first).pop();
  await _settle(t);
}

final _block = find.byType(NewBookingsBlock);
final _detail = find.byType(AppointmentDetailSheet);
final _screen = find.byType(NewBookingsScreen);
Finder _inBlock(String s) => find.descendant(of: _block, matching: find.text(s));
final _az = lookupAppLocalizations(const Locale('az'));
Finder _title(int n) => find.text(_az.home_new_online_title('$n'));

/// The rows of the screen that are still there, from the top.
List<String> _rows(WidgetTester t) => [
      for (final r in t.widgetList<NewBookingRow>(find.byType(NewBookingRow)))
        r.appointment.id
    ];

Map<DateTime, int> _numbers(WidgetTester t) => t
    .widget<CalendarCard>(find.byType(CalendarCard, skipOffstage: false))
    .newCounts;

Finder _cell(DateTime day) => find
    .byWidgetPredicate((w) => w is DayCell && w.day == day)
    .hitTestable();

Finder _card(String id) => find.descendant(
    of: find.byWidgetPredicate(
        (w) => w is AppointmentCard && w.appointment.id == id),
    matching: find.text('Client $id'));

void main() {
  setUpAll(initBakuTime);

  group('the block', () {
    testWidgets('M-AC1: one booking: first under the greeting; a tap opens its '
        'card', (t) async {
      final s = _Server([_new('a', 1, '14:30', name: 'Leyla Məmmədova')]);
      await _open(t, s);
      expect(_inBlock('Yeni online qeyd'), findsOneWidget);
      expect(_inBlock('Sabah,\u00a014:30'), findsOneWidget);
      expect(_inBlock('Leyla Məmmədova\u00a0· Manikür'), findsOneWidget);
      expect(t.getTopLeft(_block).dy,
          t.getBottomLeft(find.byType(HomeHeader)).dy);
      expect(t.getTopLeft(find.text(_az.today_section_title)).dy,
          t.getBottomLeft(_block).dy + 24);
      await t.tap(_block);
      await t.tap(_block, warnIfMissed: false); // a quick second one
      await _settle(t);
      expect(_detail, findsOneWidget);
      expect(_screen, findsNothing);
      await _back(t);
      expect(_detail, findsNothing);
    });

    testWidgets('M-AC2: three: the nearest, not the last made; the screen in '
        'the order of the start', (t) async {
      final s = _Server(
          [_new('c', 9, '16:00'), _new('a', 1, '14:30'), _new('b', 4, '12:00')]);
      await _open(t, s);
      expect(_inBlock('Yeni online qeydlər\u00a0·\u00a03'), findsOneWidget);
      expect(_inBlock('Ən yaxını: sabah,\u00a014:30'), findsOneWidget);
      await _tap(t, _block);
      expect(_screen, findsOneWidget);
      expect(_detail, findsNothing);
      expect(_rows(t), ['a', 'b', 'c']);
      expect(find.descendant(of: _screen, matching: find.text('Sabah')),
          findsOneWidget);
      expect(find.text('27 dekabr'), findsOneWidget);
      expect(find.text('Ba,\u00a012:00'), findsOneWidget);
    });

    for (final width in [375.0, 393.0, 430.0]) {
      testWidgets('M-AC3: the same height for 1, 2 and 12 at ${width.toInt()}; '
          '12 rows', (t) async {
        for (final locale in ['az', 'ru', 'en']) {
          final heights = <double>{};
          for (final n in [1, 2, 12]) {
            final s = _Server([
              for (var i = 0; i < n; i++)
                _new('$i', 5 + i, '12:00', name: 'Şəhrəbanu Məmmədquluzadə-Rüstəmova')
            ]);
            await _open(t, s, size: Size(width, 1600), locale: Locale(locale));
            await loadInter(t);
            heights.add(t.getSize(_block).height);
            if (n == 12) {
              await _tap(t, _block);
              expect(_rows(t), hasLength(12));
            }
            await t.pumpWidget(const SizedBox());
          }
          expect(heights, hasLength(1), reason: '$locale $heights');
          expect(heights.single, closeTo(83, 1));
        }
      });
    }

    testWidgets('M-AC6: none, or the first load: nothing in its place',
        (t) async {
      final s = _Server([_new('a', 1, '14:30', unseen: false)]);
      await _open(t, s);
      expect(_block, findsNothing);
      expect(t.getTopLeft(find.text(_az.today_section_title)).dy,
          t.getBottomLeft(find.byType(HomeHeader)).dy);
      await t.pumpWidget(const SizedBox());

      s.items = [_new('a', 1, '14:30')];
      await pumpScreen(t, api: AppointmentsApi([]), home: const HomeScreen(),
          overrides: [
            bookedMe,
            appointmentsProvider.overrideWith(_NewNeverComes.new)
          ]);
      expect(find.byType(TodaySummaryCard), findsOneWidget);
      expect(_block, findsNothing);
      expect(find.byType(StaleNotice), findsNothing);
    });

    testWidgets('M-AC7: at its end it moves to «Bağlanmamış qeydlər», never in '
        'both', (t) async {
      // Runs now, 10:15 – 11:03; the tests start at 11:00.
      final s = _Server([_new('a', 0, '10:15', minutes: 48)]);
      await _open(t, s);
      for (var i = 0; i < 5; i++) {
        final isNew = _block.evaluate().length;
        final unclosed = find.byType(UnclosedBlock).evaluate().length;
        expect(isNew + unclosed, 1, reason: 'minute $i');
        final over = !clock
            .now()
            .isBefore(DateTime.parse(s.items.single['endsAt']! as String));
        if (!over) expect(isNew, 1);
        if (i == 4) expect(unclosed, 1);
        await _minute(t);
      }
    });

    for (final (answer, ready) in [
      ('one booking', true),
      ('still none', true),
      ('an error', true),
      ('an error', false),
    ]) {
      testWidgets('M-AC8: the first booking of the master: «share your link» '
          'does not come back; /v1/me is read once and says $answer, '
          'page on: $ready', (t) async {
        var reads = 0;
        final banner = find.byType(ShareBookingBanner);
        final s = _Server([]);
        await _open(t, s, overrides: [
          meProvider.overrideWith((ref) async {
            reads++;
            if (reads > 1 && answer == 'an error') {
              throw const ApiError(ApiError.network);
            }
            return onboardedMe.copyWith(
                profile: onboardedMe.profile.copyWith(
                    onlineBookingCount:
                        reads > 1 && answer == 'one booking' ? 1 : 0),
                bookingReadiness: BookingReadiness(ready: ready, missing: [
                  if (!ready) ...['booking_disabled', 'no_services']
                ]));
          })
        ]);
        expect(banner, findsOneWidget);
        expect(reads, 1);
        s.items = [_new('a', 1, '14:30')];
        await _minute(t);
        expect(_block, findsOneWidget);
        expect(banner, findsNothing);
        expect(reads, 2);
        s.items = [...s.items, _new('b', 2, '14:30')];
        await _minute(t);
        expect(_title(2), findsOneWidget);
        expect(reads, 2);
        await _tap(t, _block);
        for (final id in ['a', 'b']) {
          await _tap(t, find.text('Client $id'));
          await _back(t);
        }
        await _settle(t);
        expect(_screen, findsNothing);
        expect(_block, findsNothing);
        expect(banner, findsNothing);
        await _minute(t);
        expect(banner, findsNothing);
        expect(reads, 2);
      });
    }

    testWidgets('M-AC8: another master on the same phone starts over',
        (t) async {
      final s = _Server([_new('a', 1, '14:30')]);
      final c = await _open(t, s, overrides: const []);
      expect(find.byType(ShareBookingBanner), findsNothing);
      s.items = [];
      c.invalidate(appointmentsProvider);
      await _settle(t);
      expect(find.byType(ShareBookingBanner), findsNothing);
      c.read(accountEpochProvider.notifier).state++;
      await _settle(t);
      expect(find.byType(ShareBookingBanner), findsOneWidget);
    });

    testWidgets('M-AC8: «clients cannot book» is under the block', (t) async {
      final s = _Server([_new('a', 1, '14:30')]);
      await _open(t, s, overrides: [
        meProvider.overrideWith((ref) async => onboardedMe.copyWith(
            bookingReadiness: onboardedMe.bookingReadiness
                .copyWith(ready: false, missing: ['no_services'])))
      ]);
      expect(find.text(_az.home_blocked_title), findsOneWidget);
      expect(t.getTopLeft(find.byType(ShareBookingBanner)).dy,
          t.getBottomLeft(_block).dy + 24);
    });

    for (final now in awkwardDays) {
      testWidgets('today, tomorrow and a date, $now',
          (t) => withClock(Clock.fixed(now), () async {
                final s = _Server([
                  _new('a', 0, '23:00'),
                  _new('b', 1, '09:00'),
                  _new('c', 2, '09:00'),
                  _new('d', 30, '09:00'),
                  _new('e', 31, '09:00'),
                ]);
                await _open(t, s);
                expect(_inBlock('Ən yaxını: bu gün,\u00a023:00'), findsOneWidget);
                expect(_numbers(t).values.every((n) => n == 1), isTrue);
                await _tap(t, _block);
                expect(_rows(t), ['a', 'b', 'c', 'd']);
                expect(find.text('Bu gün'), findsWidgets);
                expect(find.text('Sabah'), findsOneWidget);
                await _back(t);
              }));
    }
  });

  group('the card and the mark', () {
    testWidgets('M-AC4, M-AC5: the card stays after the answer; closed, its row '
        'goes; after the last one the screen closes', (t) async {
      final s = _Server([_new('a', 1, '14:30'), _new('b', 2, '12:00')]);
      await _open(t, s);
      await _tap(t, _block);
      await _tap(t, find.text('Client a'));
      expect(s.seen, ['POST /v1/appointments/a/seen']);
      expect(s.items.first['unseen'], isFalse, reason: 'answered');
      await _settle(t, 30);
      expect(_detail, findsOneWidget);
      expect(_rows(t), ['a', 'b'], reason: 'goes when the card closes');
      await _back(t);
      expect(_detail, findsNothing);
      expect(_rows(t), ['b']);
      expect(_title(1), findsOneWidget);

      await _tap(t, find.text('Client b'));
      expect(_detail, findsOneWidget);
      expect(_screen, findsOneWidget, reason: 'not under the card');
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      // The motion of the card, then that of the screen.
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 50));
        expect(find.textContaining('·\u00a00'), findsNothing);
      }
      expect(_screen, findsNothing);
      expect(_block, findsNothing);
      expect(find.byType(HomeScreen).hitTestable(), findsOneWidget);
    });

    testWidgets('M-AC4: from the block: the block goes after the card, with '
        'its motion', (t) async {
      final s = _Server([_new('a', 1, '14:30')]);
      await _open(t, s);
      final full = t.getSize(_block).height + 24;
      final before = t.getTopLeft(find.byType(TodaySummaryCard)).dy;
      await _tap(t, _block);
      await _settle(t, 30);
      expect(_detail, findsOneWidget);
      expect(_block, findsOneWidget);
      t.state<NavigatorState>(find.byType(Navigator).first).pop();
      while (_detail.evaluate().isNotEmpty) {
        expect(t.getTopLeft(find.byType(TodaySummaryCard)).dy, before);
        await t.pump(const Duration(milliseconds: 10));
      }
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      final half = t.getTopLeft(find.byType(TodaySummaryCard)).dy;
      expect(half, allOf(lessThan(before), greaterThan(before - full)));
      await _settle(t);
      expect(_block, findsNothing);
      expect(t.getTopLeft(find.byType(TodaySummaryCard)).dy, before - full);
    });

    testWidgets('reduced motion: at once', (t) async {
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final s = _Server([]);
      final c = await _open(t, s);
      s.items = [_new('a', 1, '14:30')];
      c.read(appointmentsTickProvider.notifier).state++;
      while (_block.evaluate().isEmpty) {
        await t.pump(const Duration(milliseconds: 1));
      }
      expect(t.getTopLeft(find.text(_az.today_section_title)).dy,
          t.getBottomLeft(_block).dy + 24);
    });

    testWidgets('M-AC13: exactly one request from every place that opens the '
        'card', (t) async {
      Future<void> nav(WidgetTester t, void Function(BuildContext) go) async {
        go(t.element(find.byType(HomeScreen, skipOffstage: false)));
        await _settle(t);
      }

      final places = <String, (int, Future<void> Function())>{
        'the block': (1, () => _tap(t, _block)),
        'the pending ones': (0, () => _tap(t, _card('a').first)),
        'the unclosed ones': (-1, () => _tap(t, find.text('Client a').first)),
        'the calendar': (
          0,
          () async {
            await _tap(t, find.byKey(const ValueKey('nav_tab_calendar')));
            await _tap(t, _card('a').hitTestable());
          }
        ),
        'the client': (
          0,
          () async {
            await nav(
                t,
                (c) => Navigator.of(c).push(MaterialPageRoute<void>(
                    builder: (_) => const ClientDetailScreen(clientId: 'c'))));
            await _tap(
                t,
                find
                    .descendant(
                        of: find.byType(ClientDetailScreen),
                        matching: find.textContaining('Manikür'))
                    .first);
          }
        ),
        'the conflicts': (
          0,
          () async {
            await nav(
                t,
                (c) => showScheduleConflictsSheet(c,
                    initial: ScheduleConflicts.fromJson(conflictsBody([
                      conflict('a', date: AppointmentsRepository.dayKey(_today))
                    ]))));
            await _tap(t, find.textContaining('Səbinə Quliyeva').first);
          }
        ),
      };
      for (final MapEntry(key: place, value: (day, open)) in places.entries) {
        for (final (unseen, source) in [
          (true, 'online'),
          (false, 'online'),
          (false, 'manual')
        ]) {
          if (place == 'the block' && !unseen) continue;
          final s = _Server(
              [_new('a', day, '20:00', unseen: unseen, source: source)]);
          await _open(t, s);
          await open();
          final what = '$place, $source, $unseen';
          expect(_detail, findsOneWidget, reason: what);
          await _settle(t, 30);
          expect(s.seen, unseen ? ['POST /v1/appointments/a/seen'] : isEmpty,
              reason: what);
          await t.pumpWidget(const SizedBox());
        }
      }
    });

    testWidgets('M-AC14: «Zəng et» and «Mesaj» of a card in a list mark it; no '
        'card opens, also when the phone app does not', (t) async {
      for (final tab in [0, 1]) {
        for (final key in ['contact_call', 'contact_message']) {
          final s = _Server([_new('a', 0, '20:00')]);
          await _open(t, s, tab: tab);
          await _tap(t, find.byKey(ValueKey(key)).hitTestable());
          expect(s.seen, hasLength(1), reason: '$tab $key');
          expect(_detail, findsNothing);
          expect(find.text(_az.badge_new), findsNothing);
          expect(find.text(_az.badge_online), findsOneWidget);
          expect(_block, findsNothing);
          expect(_numbers(t), isEmpty);
          await t.pumpWidget(const SizedBox());
        }
      }
    });

    testWidgets('M-AC15: «Tamamlandı» in «Bağlanmamış qeydlər» does not mark',
        (t) async {
      final s = _Server([_new('a', -1, '12:00')]);
      await _open(t, s);
      await _tap(t, find.text(_az.appt_complete));
      expect(s.items.single['status'], 'completed');
      expect(s.seen, isEmpty);
    });

    testWidgets('M-AC16: without network: gone at once, no message; sent when '
        'the network is back, and it does not return', (t) async {
      final s = _Server([_new('a', 1, '14:30')]);
      final c = await _open(t, s);
      s.offline = true;
      await _tap(t, _block);
      expect(_detail, findsOneWidget);
      await _back(t);
      expect(_block, findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(s.items.single['unseen'], isTrue);
      expect(c.read(offlineProvider), isTrue);
      final tried = s.seen.length;
      s.offline = false;
      await t.pump(const Duration(seconds: 11)); // the check of MainShell
      await _settle(t);
      expect(s.seen.length, tried + 1);
      expect(s.items.single['unseen'], isFalse);
      await _minute(t);
      expect(_block, findsNothing);
      expect(s.seen.length, tried + 1);
    });

    testWidgets('M-AC17: 404: no more tries, the lists are read again',
        (t) async {
      final s = _Server([_new('a', 1, '14:30')])..seenStatus = 404;
      await _open(t, s);
      await _tap(t, _block);
      expect(s.seen, hasLength(1));
      expect(s.newLists, hasLength(1));
      await _back(t);
      await _minute(t);
      expect(s.seen, hasLength(1));
    });

    for (final status in [503, 429]) {
      testWidgets('M-AC17: $status: again every minute and on the return to the '
          'app, until it is accepted', (t) async {
        final s = _Server([_new('a', 1, '14:30')])..seenStatus = status;
        await _open(t, s);
        await _tap(t, _block);
        await _back(t);
        expect(_block, findsNothing);
        expect(s.seen, hasLength(1));
        await _minute(t);
        expect(s.seen, hasLength(2));
        expect(_block, findsNothing, reason: 'the list still says unseen');
        s.seenStatus = 204;
        for (final state in [
          AppLifecycleState.inactive,
          AppLifecycleState.resumed
        ]) {
          t.binding.handleAppLifecycleStateChanged(state);
        }
        await _settle(t);
        expect(s.seen, hasLength(3));
        await _minute(t);
        expect(s.seen, hasLength(3));
      });
    }

    testWidgets('M-AC18: opened on another phone: gone within a minute',
        (t) async {
      final s = _Server([_new('a', 1, '14:30')]);
      await _open(t, s);
      s.items = [_new('a', 1, '14:30', unseen: false)];
      await _minute(t);
      expect(_block, findsNothing);
      expect(_numbers(t), isEmpty);
    });

    for (final inFlight in [false, true]) {
      testWidgets('M-AC19: another master signs in: the mark is dropped, '
          '${inFlight ? 'also one on its way' : 'waiting'}', (t) async {
        final s = _Server([_new('a', 1, '14:30')])..seenStatus = 503;
        final hold = Completer<void>();
        if (inFlight) s.holdSeen = hold;
        final c = await _open(t, s);
        await _tap(t, _block);
        await _back(t);
        expect(s.seen, hasLength(1));

        // What logout and `completeSignInProvider` do.
        final store = c.read(sessionStoreProvider);
        await store.clearTokens();
        c.read(appointmentsTickProvider.notifier).state++;
        await _settle(t);
        expect(s.seen, hasLength(1), reason: 'not between the sessions');
        s.items = [];
        await store.startSession(const AuthTokensResponse(
            accessToken: 'B',
            refreshToken: 'rB',
            tokenType: 'Bearer',
            expiresInSeconds: 900,
            refreshExpiresInSeconds: 900));
        c.read(accountEpochProvider.notifier).state++;
        c.invalidate(appointmentsProvider);
        hold.complete();
        await _settle(t);
        expect(c.read(seenBookingsProvider), isEmpty);
        await _minute(t);
        await _minute(t);
        expect(s.seen, hasLength(1));
        expect(_block, findsNothing);
        expect(_numbers(t), isEmpty);
      });
    }

    testWidgets('M-AC19: a mark of a session that is over is not sent, even '
        'when it is already on its way to the network', (t) async {
      final s = _Server([]);
      final c = await _open(t, s);
      final store = c.read(sessionStoreProvider);
      final old = store.session;
      final sent = c.read(appointmentsRepositoryProvider).markSeen('a', session: old);
      unawaited(store.clearTokens());
      await Future.wait([expectLater(sent, throwsA(anything)), _settle(t)]);
      expect(s.seen, isEmpty);
    });

    testWidgets('M-AC28: a mark that failed leaves no name, phone, service or '
        'note in the log', (t) async {
      final log = <String>[];
      final print = debugPrint;
      debugPrint = (m, {wrapWidth}) => log.add('$m');
      try {
        for (final status in [404, 503, 200]) {
          final s = _Server([
            {
              ..._new('a', 1, '14:30', name: 'Leyla Məmmədova'),
              'notes': 'Qeyd üçün mətn'
            }
          ])
            ..seenStatus = status;
          await _open(t, s, debug: true);
          await _tap(t, _block);
          // They were there; the phone is behind «Zəng et».
          for (final text in ['Leyla', 'Manikür', 'Qeyd üçün']) {
            expect(find.descendant(of: _detail, matching: find.textContaining(text)),
                findsWidgets, reason: text);
          }
          await _back(t);
          await _minute(t);
          await t.pumpWidget(const SizedBox());
        }
      } finally {
        debugPrint = print;
      }
      expect(log.where((m) => m.contains('/seen')), isNotEmpty);
      for (final text in ['Leyla', 'Manikür', '2221409', '222 14 09', 'Qeyd']) {
        expect(log.join('\n'), isNot(contains(text)));
      }
      expect(t.takeException(), isNull);
    });
  });

  group('the Calendar', () {
    List<Map<String, Object?>> three() => [
          _new('a', 1, '10:00'),
          _new('b', 1, '12:00'),
          _new('c', 1, '14:00', unseen: false),
          _new('x', 1, '16:00', status: 'cancelled'),
        ];

    testWidgets('M-AC9, M-AC10, M-AC11: the number of the day in the week and '
        'the month, on every tab; «Yeni» or «Online», never both', (t) async {
      final s = _Server(three());
      await _open(t, s, tab: 1);
      final day = _in(1);
      expect(_numbers(t), {day: 2});
      await _tap(t, _cell(day));
      List<bool> badges() => [
            for (final b in t.widgetList<OnlineBadge>(find.descendant(
                of: find.byType(CalendarScreen),
                matching: find.byType(OnlineBadge))))
              b.isNew
          ];
      expect(badges(), [true, true, false, false]);
      for (final tab in [_az.cal_status_completed, _az.cal_status_scheduled]) {
        await _tap(t, find.text(tab).first);
        expect(_numbers(t), {day: 2}, reason: tab);
      }
      await _tap(t, find.text(_az.cal_show_month));
      final mark = find.descendant(
          of: _cell(day), matching: find.byType(NewBookingsMark));
      for (final tab in [
        _az.cal_status_completed, _az.cal_filter_all, _az.cal_status_scheduled //
      ]) {
        await _tap(t, find.text(tab).first);
        expect(_numbers(t), {day: 2}, reason: 'month, $tab');
        expect(find.descendant(of: mark, matching: find.text('2')),
            findsOneWidget, reason: 'month, $tab');
      }
      // M-AC10: looking at the day is not opening a booking.
      await _tap(t, _cell(_today));
      await _tap(t, _cell(day));
      expect(s.seen, isEmpty);
      expect(badges(), [true, true, false]);

      await _tap(t, _card('a').hitTestable());
      expect(find.descendant(of: _detail, matching: find.text('Online')),
          findsOneWidget);
      expect(find.descendant(of: _detail, matching: find.text('Yeni')),
          findsNothing);
      await _back(t);
      expect(_numbers(t), {day: 1});
      expect(badges(), [false, true, false]);
      await _tap(t, _card('b').hitTestable());
      await _back(t);
      expect(_numbers(t), isEmpty);
      expect(mark, findsNothing);
    });

    testWidgets('the legend has the new bookings, also without any', (t) async {
      await _open(t, _Server([]), tab: 1);
      await _tap(t, find.text(_az.cal_show_month));
      expect(_title(1), findsOneWidget);
    });

    testWidgets('M-AC12: ten: «9+», read as 10; a day that did not load has no '
        'number', (t) async {
      final semantics = t.ensureSemantics();
      final s = _Server([
        for (var i = 0; i < 10; i++) _new('$i', 1, '${10 + i}:00'),
      ]);
      await _open(t, s, tab: 1);
      expect(find.text('9+').hitTestable(), findsOneWidget);
      expect(t.getSemantics(_cell(_in(1))).label, endsWith(', 10 yeni online qeyd'));
      await t.pumpWidget(const SizedBox());
      s
        ..cache.data.clear()
        ..offline = true;
      await _open(t, s, tab: 1);
      expect(_numbers(t), isEmpty);
      expect(
          find.descendant(
              of: find.byType(DayCell), matching: find.byType(NewBookingsMark)),
          findsNothing);
      semantics.dispose();
    });

    testWidgets('M-AC20: a cache of the version before: nothing is new',
        (t) async {
      final s = _Server(three());
      await _open(t, s);
      await t.pumpWidget(const SizedBox());
      expect('${s.cache.data}', contains('"unseen":true'));
      s.cache.data.updateAll((_, v) =>
          '$v'.replaceAll(RegExp(',"unseen":(true|false)'), ''));
      s.offline = true;
      await _open(t, s, tab: 1);
      await _tap(t, _cell(_in(1)));
      expect(find.text('Online'), findsWidgets);
      expect(find.text('Yeni'), findsNothing);
      expect(_numbers(t), isEmpty);
    });

    for (final (width, scale) in [(320.0, 1.0), (320.0, 2.0), (393.0, 2.0)]) {
      testWidgets('the number does not cover the date and is not clipped, '
          '${width.toInt()} × $scale', (t) async {
        useTextScale(t, scale);
        final s = _Server([
          for (var d = -2; d < 5; d++)
            for (var i = 0; i < 10; i++) _new('$d-$i', d, '${12 + i}:00')
        ]);
        await _open(t, s, size: Size(width, 2400), tab: 1);
        await loadInter(t);
        final fade = t.getRect(find.byType(AnimatedCrossFade));
        for (var d = 0; d < 5; d++) {
          final cell = _cell(_in(d));
          final mark = t.getRect(
              find.descendant(of: cell, matching: find.byType(NewBookingsMark)));
          final date = t.getRect(find.descendant(
              of: cell, matching: find.text('${_in(d).day}')));
          expect(mark.height, 16);
          expect(mark.right, moreOrLessEquals(t.getRect(cell).right));
          expect(mark.top, greaterThanOrEqualTo(fade.top));
          expect(mark.left, greaterThanOrEqualTo(t.getRect(cell).left));
          // The box of the text has some air above the digits.
          expect(date.top, greaterThan(mark.center.dy), reason: '$d');
          expect(date.height, lessThanOrEqualTo(22.1));
        }
        expect(t.takeException(), isNull);
      });
    }
  });

  group('errors and reading again', () {
    testWidgets('M-AC21: never loaded: its own error with a retry; not over the '
        'skeleton or the error of all Home', (t) async {
      final s = _Server([_new('a', 1, '14:30')])..newStatus = 500;
      await _open(t, s);
      final notice = find.byType(StaleNotice);
      expect(
          find.descendant(
              of: notice, matching: find.text(_az.home_new_online_load_failed)),
          findsOneWidget);
      expect(find.text(_az.home_data_stale), findsNothing);
      s.newStatus = 200;
      await _tap(t, find.text(_az.cal_retry));
      expect(notice, findsNothing);
      expect(_block, findsOneWidget);
      await t.pumpWidget(const SizedBox());

      final none = _Server([])..newStatus = 500;
      await _open(t, none);
      expect(notice, findsOneWidget);
      none.newStatus = 200;
      await _tap(t, find.text(_az.cal_retry));
      expect(notice, findsNothing);
      expect(_block, findsNothing);
      await t.pumpWidget(const SizedBox());

      await _open(t, _Server([])..offline = true);
      expect(
          find.descendant(of: find.byType(HomeScreen), matching: notice),
          findsNothing);
      expect(find.byType(StateMessage), findsWidgets);
    });

    testWidgets('M-AC22: a failed pull: the block stays, one notice',
        (t) async {
      final s = _Server([_new('a', 1, '14:30')]);
      await _open(t, s);
      s.offline = true;
      await t.drag(find.byType(CustomScrollView).first, const Offset(0, 400));
      await _settle(t, 30);
      expect(_block, findsOneWidget);
      expect(find.text(_az.home_data_stale).hitTestable(), findsOneWidget);
      expect(find.text(_az.home_new_online_load_failed), findsNothing);
    });

    testWidgets('rule 19: a failed pull on the screen keeps its list',
        (t) async {
      final s = _Server([_new('a', 1, '14:30'), _new('b', 2, '14:30')]);
      await _open(t, s);
      await _tap(t, _block);
      s.newStatus = 500;
      await t.drag(find.descendant(of: _screen, matching: find.byType(ListView)),
          const Offset(0, 400));
      await _settle(t, 30);
      expect(_rows(t), ['a', 'b']);
      expect(find.text(_az.home_data_stale), findsOneWidget);
      s.newStatus = 200;
      await _tap(t, find.text(_az.cal_retry));
      expect(find.text(_az.home_data_stale), findsNothing);
    });

    testWidgets('M-AC23: one request a minute; none under a window or without '
        'network', (t) async {
      final s = _Server([_new('a', 1, '14:30'), _new('b', 2, '14:30')]);
      final c = await _open(t, s);
      await _minute(t);
      expect(s.newLists,
          ['from=2026-12-23&to=2027-01-22&status=scheduled&unseen=true']);
      await _tap(t, _block);
      s.fake.requests.clear();
      await _minute(t);
      expect(s.newLists, isEmpty);
      await _back(t);
      s.fake.requests.clear();
      s.offline = true;
      final keep = c.listen(offlineProvider, (_, __) {});
      c.read(offlineProvider.notifier).state = true;
      await _minute(t);
      expect(s.newLists, isEmpty);
      keep.close();
    });

    for (final banner in [false, true]) {
      testWidgets('M-AC29: scrolled past the block, nothing on the screen moves '
          'when it comes or goes${banner ? ', nor when it replaces the banner' : ''}',
          (t) async {
        final base = [
          for (var i = 0; i < 9; i++)
            _new('m$i', 0, '${12 + i}:00', source: 'manual', unseen: false)
        ];
        final s = _Server(base);
        final c = await _open(t, s,
            size: const Size(390, 700), overrides: banner ? const [] : null);
        final list = find.byType(CustomScrollView).first;
        await t.drag(list, const Offset(0, -700));
        await _settle(t);
        final position = t.state<ScrollableState>(
            find.descendant(of: list, matching: find.byType(Scrollable)).first).position;
        final seen = _card('m4').hitTestable();
        final at = t.getTopLeft(seen).dy;
        final offset = position.pixels;

        Future<void> reload() async {
          c.read(appointmentsTickProvider.notifier).state++;
          for (var i = 0; i < 400; i++) {
            await t.pump(const Duration(milliseconds: 1));
            expect(t.getTopLeft(_card('m4')).dy, moreOrLessEquals(at),
                reason: 'frame $i');
          }
        }

        s.items = [...base, _new('a', 1, '14:30')];
        await reload();
        expect(position.pixels, isNot(moreOrLessEquals(offset)));
        s.items = base;
        await reload();
        // The banner does not come back (rule 15).
        expect(position.pixels,
            banner ? lessThan(offset) : moreOrLessEquals(offset));
        // At the top it pushes what is below.
        position.jumpTo(0);
        await _settle(t);
        s.items = [...base, _new('a', 1, '14:30')];
        await _minute(t);
        expect(position.pixels, 0);
        expect(_block.hitTestable(), findsOneWidget);
      });
    }
  });

  group('one notice on Home', () {
    final notice = find.descendant(
        of: find.byType(HomeScreen), matching: find.byType(StaleNotice));
    String text(WidgetTester t) => t
        .widget<Text>(
            find.descendant(of: notice, matching: find.byType(Text)).first)
        .data!;
    const incomplete = 'Məlumatlar köhnə və ya natamam ola bilər';
    final today = find.text(_az.today_section_title);

    /// One booking in every list.
    List<Map<String, Object?>> all() => [
          _new('p', 0, '20:00', unseen: false),
          _new('u', -1, '12:00', unseen: false),
          _new('n', 1, '14:30'),
        ];

    testWidgets('M-AC30: started without a network with today saved: one '
        'notice, under the card and above «Bu gün»', (t) async {
      final s = _Server([_new('p', 0, '20:00', unseen: false)]);
      await _open(t, s);
      await t.pumpWidget(const SizedBox());
      s.offline = true;
      await _open(t, s, overrides: const []);
      expect(_card('p'), findsOneWidget);
      expect(notice, findsOneWidget);
      expect(text(t), incomplete);
      expect(t.getTopLeft(notice).dy,
          t.getBottomLeft(find.byType(ShareBookingBanner)).dy + 24);
      expect(t.getTopLeft(today).dy, t.getBottomLeft(notice).dy + 24);
    });

    for (final (missing, stale) in [
      ({'unclosed', 'new'}, <String>{}),
      ({'unclosed', 'new'}, {'today'}),
      ({'new'}, {'unclosed'}),
      ({'new'}, {'today'}),
      ({'new'}, {'today', 'unclosed'}),
      ({'unclosed'}, {'new'}),
      ({'unclosed'}, {'today'}),
    ]) {
      testWidgets('M-AC31: did not load: $missing, stale: $stale', (t) async {
        final s = _Server(all())..failing = missing;
        await _open(t, s);
        s.failing = {...missing, ...stale};
        await _pull(t);
        expect(notice, findsOneWidget);
        expect(text(t), incomplete);
        expect(_card('p'), findsOneWidget);
        expect(_block, missing.contains('new') ? findsNothing : findsOneWidget);
        expect(find.byType(UnclosedBlock),
            missing.contains('unclosed') ? findsNothing : findsOneWidget);
        // Above «Bağlanmamış qeydlər», in the place of `home_data_stale`.
        expect(
            t.getTopLeft(missing.contains('unclosed')
                ? today
                : find.byType(UnclosedBlock)).dy,
            t.getBottomLeft(notice).dy + 24);
      });
    }

    testWidgets('M-AC31: today did not load, or is still loading: no notice',
        (t) async {
      for (final others in [
        <String>{},
        {'new'},
        {'unclosed'},
        {'new', 'unclosed'}
      ]) {
        final s = _Server(all())..failing = {'today', ...others};
        await _open(t, s);
        expect(notice, findsNothing, reason: '$others');
        expect(find.byType(StateMessage), findsOneWidget);
        await t.pumpWidget(const SizedBox());
      }
      await pumpScreen(t, api: AppointmentsApi([]), home: const HomeScreen(),
          overrides: [
            bookedMe,
            appointmentsProvider.overrideWith(_TodayNeverComes.new)
          ]);
      expect(find.byType(TodaySummaryCard), findsNothing);
      expect(find.byType(StaleNotice), findsNothing);
    });

    for (final (missing, stale, says) in [
      ({'new'}, <String>{}, _az.home_new_online_load_failed),
      ({'unclosed'}, <String>{}, _az.home_unclosed_load_failed),
      ({'new', 'unclosed'}, <String>{}, incomplete),
      (<String>{}, {'today'}, _az.home_data_stale),
      (<String>{}, {'new'}, _az.home_data_stale),
      (<String>{}, {'unclosed'}, _az.home_data_stale),
    ]) {
      testWidgets('M-AC21, M-AC22, M-AC32: 24 under the one notice; did not '
          'load: $missing, stale: $stale', (t) async {
        final s = _Server([_new('p', 0, '20:00', unseen: false)])
          ..failing = missing;
        await _open(t, s);
        s.failing = {...missing, ...stale};
        await _pull(t);
        expect(notice, findsOneWidget);
        expect(text(t), says);
        expect(t.getTopLeft(today).dy, t.getBottomLeft(notice).dy + 24);
      });
    }

    testWidgets('M-AC32: the retry reads the three lists; the notice follows '
        'what came', (t) async {
      final s = _Server(all())..failing = {'new', 'unclosed'};
      await _open(t, s);
      final button =
          find.descendant(of: notice, matching: find.byType(TextButton));
      expect(text(t), incomplete);

      for (final (failing, says) in [
        ({'new'}, _az.home_new_online_load_failed),
        (<String>{}, null),
      ]) {
        s
          ..failing = failing
          ..holdLists = Completer()
          ..fake.requests.clear();
        await t.tap(button);
        await _settle(t);
        expect(t.widget<TextButton>(button).onPressed, isNull);
        expect({for (final r in s.fake.requests) _Server.listOf(r)},
            {'today', 'unclosed', 'new'});
        s.holdLists!.complete();
        s.holdLists = null;
        await _settle(t);
        if (says == null) {
          expect(notice, findsNothing);
          expect(_block, findsOneWidget);
        } else {
          expect(notice, findsOneWidget);
          expect(text(t), says);
          expect(t.widget<TextButton>(button).onPressed, isNotNull);
          expect(t.getTopLeft(notice).dy,
              t.getBottomLeft(find.byType(HomeHeader)).dy);
        }
        expect(find.byType(UnclosedBlock), findsOneWidget);
      }
    });

    for (final (lang, says) in [
      ('az', incomplete),
      ('ru', 'Данные могут быть устаревшими или неполными'),
      ('en', 'Data may be out of date or incomplete'),
    ]) {
      testWidgets('M-AC32: the text, $lang', (t) async {
        final s = _Server(all())..failing = {'new', 'unclosed'};
        await _open(t, s, locale: Locale(lang));
        expect(notice, findsOneWidget);
        expect(text(t), says);
      });
    }
  });

  group('the card goes first', () {
    double height(WidgetTester t, Finder f) => t.getSize(f).height;
    double opacity(WidgetTester t, Finder f) => t
        .widget<FadeTransition>(
            find.ancestor(of: f, matching: find.byType(FadeTransition)).first)
        .opacity
        .value;
    void pop(WidgetTester t) =>
        t.state<NavigatorState>(find.byType(Navigator).first).pop();

    /// [what] is whole until the card has gone, then it is away in 200 ms.
    Future<void> expectWaits(WidgetTester t, Finder what, Finder below) async {
      final at = t.getTopLeft(below).dy;
      final full = height(t, what);
      pop(t);
      var closing = 0;
      while (_detail.evaluate().isNotEmpty) {
        await t.pump(const Duration(milliseconds: 10));
        closing++;
        expect(height(t, what), full);
        expect(opacity(t, what), 1);
        expect(t.getTopLeft(below).dy, at);
      }
      expect(closing, greaterThan(15), reason: 'the card has its own motion');
      await t.pump();
      await t.pump(const Duration(milliseconds: 100));
      expect(t.getTopLeft(below).dy, lessThan(at));
      expect(opacity(t, what), inExclusiveRange(0, 1));
      await t.pump(const Duration(milliseconds: 110));
      await t.pump();
      expect(what, findsNothing);
    }

    for (final from in ['the block', 'the pending ones']) {
      testWidgets('M-AC37: the block, the card opened from $from; the list is '
          'read again under it', (t) async {
        final s = _Server([_new('a', 0, '20:00')]);
        final c = await _open(t, s);
        await _tap(t, from == 'the block' ? _block : _card('a').first);
        expect(s.seen, hasLength(1));
        c.invalidate(appointmentsProvider);
        await _settle(t);
        expect(_block, findsOneWidget);
        await expectWaits(t, _block, find.byType(TodaySummaryCard));
      });
    }

    testWidgets('M-AC37: a row of the screen', (t) async {
      final s = _Server([_new('a', 1, '14:30'), _new('b', 2, '12:00')]);
      await _open(t, s);
      await _tap(t, _block);
      await _tap(t, find.text('Client a'));
      await expectWaits(
          t,
          find.byWidgetPredicate(
              (w) => w is NewBookingRow && w.appointment.id == 'a'),
          find.text('Client b'));
    });

    for (final what in ['the block', 'a row of the screen']) {
      testWidgets('M-AC37: reduced motion: $what goes at once after the card',
          (t) async {
        t.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
        final row = what != 'the block';
        final s = _Server(
            [_new('a', 1, '14:30'), if (row) _new('b', 2, '12:00')]);
        await _open(t, s);
        await _tap(t, _block);
        if (row) await _tap(t, find.text('Client a'));
        final goes = row
            ? find.byWidgetPredicate(
                (w) => w is NewBookingRow && w.appointment.id == 'a')
            : _block;
        final full = height(t, goes);
        pop(t);
        while (_detail.evaluate().isNotEmpty) {
          expect(height(t, goes), full);
          expect(opacity(t, goes), 1);
          await t.pump(const Duration(milliseconds: 1));
        }
        await t.pump();
        await t.pump();
        expect(goes, findsNothing);
        if (row) expect(_rows(t), ['b']);
      });
    }

    testWidgets('the session ends with a card open: the block of the next one '
        'does not wait for it', (t) async {
      final s = _Server([_new('a', 1, '14:30')]);
      final c = await _open(t, s);
      await _tap(t, _block);
      expect(c.read(openDetailsProvider), 1);
      unawaited(t
          .state<NavigatorState>(find.byType(Navigator).first)
          .pushAndRemoveUntil(
              MaterialPageRoute<void>(builder: (_) => const SizedBox()),
              (_) => false));
      await _settle(t, 20);
      expect(c.read(openDetailsProvider), 0);
    });

    for (final deleted in [false, true]) {
      testWidgets('M-AC38: no line of the block starts with «·», client '
          'deleted: $deleted', (t) async {
        useTextScale(t, 2);
        final s = _Server(
            [_new('a', 1, '14:30', name: 'Leyla Məmmədova', deleted: deleted)]);
        await _open(t, s, size: const Size(393, 1600), locale: const Locale('ru'));
        await loadInter(t);
        final line =
            find.descendant(of: _block, matching: find.textContaining('·'));
        final text = t.widget<Text>(line).data!;
        expect(text, contains('\u00a0· Manikür'));
        final p = t.renderObject<RenderParagraph>(
            find.descendant(of: line, matching: find.byType(RichText)));
        double top(int at) => p
            .getBoxesForSelection(
                TextSelection(baseOffset: at, extentOffset: at + 1))
            .first
            .top;
        final dot = text.indexOf('·');
        expect(top(dot), top(dot - 2));
      });
    }
  });

  group('M-AC46: midnight', () {
    const stale = 'Məlumatlar köhnə ola bilər';
    List<String> notices(WidgetTester t) => [
          for (final n in t.widgetList<StaleNotice>(find.byType(StaleNotice)))
            n.text ?? stale
        ];
    List<Map<String, Object?>> two() =>
        [_new('a', 1, '10:00'), _new('b', 2, '12:00')];

    for (final pulled in [true, false]) {
      testWidgets('no network, ${pulled ? 'the notice is there' : 'no notice yet'}'
          ': the block stays, then it is read again', (t) => _evening(t, () async {
                final s = _Server([
                  ...two(),
                  // Ends at 23:59.
                  _new('e', 0, '23:14'),
                  _new('u', 0, '12:00', unseen: false),
                ]);
                await _open(t, s);
                expect(_title(3), findsOneWidget);
                s.offline = true;
                if (pulled) await _pull(t);
                expect(notices(t), [if (pulled) stale]);
                await _midnight(t, () => expect(_block, findsOneWidget));
                expect(find.byType(UnclosedBlock), findsOneWidget);
                expect(_title(2), findsOneWidget);
                expect(_inBlock('Ən yaxını: bu gün,\u00a010:00'), findsOneWidget);
                expect(notices(t), [stale]);

                s.offline = false;
                s.items = [...s.items, _new('n', 30, '12:00')];
                s.fake.requests.clear();
                await _minute(t);
                expect(_title(3), findsOneWidget);
                expect(s.newLists.toSet().single, contains('from=2026-12-24'));
              }));
    }

    testWidgets('no network: the screen keeps its rows', (t) => _evening(t, () async {
          final s = _Server([...two(), _new('e', 0, '23:14')]);
          await _open(t, s);
          await _tap(t, _block);
          s.offline = true;
          await _midnight(t, () {
            expect(_screen, findsOneWidget);
            expect(_rows(t), containsAllInOrder(['a', 'b']));
          });
          expect(_rows(t), ['a', 'b']);
          expect(
              find.descendant(of: _screen, matching: find.text('Bu gün')),
              findsOneWidget);
          expect(
              find.descendant(of: _screen, matching: find.text('Sabah')),
              findsOneWidget);
          s.offline = false;
          s.items = [_new('b', 1, '12:00')];
          await _minute(t);
          expect(_rows(t), ['b']);
        }));

    testWidgets('no network, all have ended: the screen closes',
        (t) => _evening(t, () async {
              final s = _Server([_new('e', 0, '23:14'), _new('f', 0, '23:14')]);
              await _open(t, s);
              await _tap(t, _block);
              s.offline = true;
              await _midnight(t, () {});
              expect(_screen, findsNothing);
              expect(_block, findsNothing);
            }));

    for (final onScreen in [false, true]) {
      testWidgets('a slow answer: ${onScreen ? 'the screen' : 'the block'} is '
          'never empty', (t) => _evening(t, () async {
            final s = _Server(two());
            await _open(t, s);
            if (onScreen) await _tap(t, _block);
            await t.pump(untilBakuMidnight() - const Duration(milliseconds: 200));
            final hold = s.holdLists = Completer();
            // The new period has one day more.
            s.items = [...s.items, _new('c', 31, '12:00')];
            for (var i = 0; i < 60; i++) {
              await t.pump(const Duration(milliseconds: 50));
              expect(_title(2), findsOneWidget);
              if (onScreen) expect(_rows(t), ['a', 'b']);
            }
            expect(bakuToday(), DateTime(2026, 12, 24));
            hold.complete();
            await _settle(t);
            expect(_title(3), findsOneWidget);
          }));
    }

    for (final offline in [true, false]) {
      testWidgets('«Hamısı» of «Bağlanmamış qeydlər», '
          '${offline ? 'no network' : 'a slow answer'}: the rows stay until the '
          'answer', (t) => _evening(t, () async {
            final screen = find.byType(UnclosedScreen);
            List<String> rows() => [
                  for (final e in find
                      .descendant(
                          of: screen, matching: find.textContaining('Client '))
                      .evaluate())
                    (e.widget as Text).data!.substring(7, 8)
                ];
            final s = _Server([
              for (final (i, id) in ['a', 'b', 'c'].indexed)
                _new(id, -i, '12:00', unseen: false),
              // The first day of the period: the next one is without it.
              _new('z', -30, '12:00', unseen: false),
            ]);
            await _open(t, s);
            await _tap(t, find.text(_az.home_unclosed_all(4)));
            expect(rows(), ['a', 'b', 'c', 'z']);
            await t.pump(untilBakuMidnight() - const Duration(milliseconds: 200));
            final hold = s.holdLists = offline ? null : Completer();
            s.offline = offline;
            for (var i = 0; i < 64; i++) {
              await t.pump(const Duration(milliseconds: 50));
              expect(rows(), ['a', 'b', 'c', 'z']);
            }
            expect(bakuToday(), DateTime(2026, 12, 24));
            expect(notices(t), [if (offline) stale]);
            s.offline = false;
            s.holdLists = null;
            hold?.complete();
            await (offline ? _minute(t) : _settle(t));
            expect(rows(), ['a', 'b', 'c']);
            expect(notices(t), isEmpty);
          }));
    }

    for (final offline in [true, false]) {
      testWidgets('«Bağlanmamış qeydlər» on Home, '
          '${offline ? 'no network' : 'a slow answer'}, the new day is saved: '
          'the block stays',
          (t) => _evening(t, () async {
                final s = _Server([_new('u', 0, '12:00', unseen: false)]);
                await _open(t, s);
                expect(find.byType(UnclosedBlock), findsOneWidget);
                await t.pump(
                    untilBakuMidnight() - const Duration(milliseconds: 200));
                s.offline = offline;
                final hold = s.holdLists = offline ? null : Completer();
                var gone = 0;
                for (var i = 0; i < 64; i++) {
                  await t.pump(const Duration(milliseconds: 50));
                  if (find.byType(UnclosedBlock).evaluate().isEmpty) gone++;
                }
                // One frame, while the saved day is read from the phone.
                expect(gone, lessThanOrEqualTo(1));
                hold?.complete();
                await _settle(t);
                expect(find.byType(UnclosedBlock), findsOneWidget);
              }));
    }

    testWidgets('no network, the new day is not saved: nothing of yesterday in '
        '«Bu gün», one message, the block stays', (t) => _evening(t, day: 27, () async {
              final s = _Server([
                ...two(),
                // Ends after midnight.
                _new('p', 0, '23:50', unseen: false),
              ]);
              await _open(t, s);
              expect(_card('p'), findsOneWidget);
              s.offline = true;
              await _midnight(t, () {
                expect(_title(2), findsOneWidget);
                if (bakuToday() == DateTime(2026, 12, 28)) {
                  expect(find.textContaining('Client p'), findsNothing);
                }
              });
              expect(_inBlock('Ən yaxını: bu gün,\u00a010:00'), findsOneWidget);
              expect(find.byType(TodaySummaryCard), findsNothing);
              expect(
                  find.byWidgetPredicate(
                      (w) => w is StateMessage || w is StaleNotice),
                  findsOneWidget);
            }));

    for (final (offline, saved) in [(false, false), (true, false), (true, true)]) {
      testWidgets('from Sunday to Monday, ${offline ? 'no' : 'with a'} network, '
          'the new week is saved: $saved: the numbers in «Təqvim» are on their '
          'days', (t) => _evening(t, day: 27, () async {
                /// As painted.
                Map<int, String> painted() => {
                      for (final e in find.byType(DayCell).hitTestable().evaluate())
                        for (final n in find
                            .descendant(
                                of: find.descendant(
                                    of: find.byElementPredicate((x) => x == e),
                                    matching: find.byType(NewBookingsMark)),
                                matching: find.byType(Text))
                            .evaluate())
                          (e.widget as DayCell).day.day: (n.widget as Text).data!
                    };
                final s = _Server([
                  // Of the old week, not over at midnight.
                  _new('e', 0, '23:50'),
                  _new('a', 1, '10:00'),
                  _new('b', 3, '12:00'),
                  _new('c', 3, '14:00'),
                ]);
                await _open(t, s, tab: 1);
                if (saved) {
                  await _tap(t, find.text(_az.cal_show_month));
                  await _tap(t, find.text(_az.cal_collapse));
                }
                expect(painted(), {27: '1'});
                s.offline = offline;
                const week = {28: '1', 30: '2'};
                await _midnight(t, () {
                  expect(
                      painted(),
                      bakuToday().day == 27
                          ? {27: '1'}
                          : anyOf(isEmpty, week));
                });
                expect(painted(), offline && !saved ? isEmpty : week);
                s.offline = false;
                await _minute(t);
                expect(painted(), week);
                expect(_numbers(t),
                    {DateTime(2026, 12, 28): 1, DateTime(2026, 12, 30): 2});
              }));
    }

    testWidgets('no network: the numbers in «Təqvim» stay',
        (t) => _evening(t, () async {
              final s = _Server(two());
              await _open(t, s, tab: 1);
              s.offline = true;
              final days = {DateTime(2026, 12, 24): 1, DateTime(2026, 12, 25): 1};
              await _midnight(t, () => expect(_numbers(t), days));
            }));
  });

  group('the saved days', () {
    testWidgets('M-AC39: seen and accepted, then no network and a new start: '
        'not new; the others and the other days as they were', (t) async {
      final s = _Server([
        _new('a', 0, '20:00'),
        _new('b', 0, '21:00'),
        _new('c', 1, '12:00'),
      ]);
      await _open(t, s);
      await _tap(t, _block);
      await _tap(t, find.descendant(of: _screen, matching: find.text('Client a')));
      // The network is lost right after the answer.
      final hold = s.holdLists = Completer();
      await t.pumpWidget(const SizedBox());
      final fresh = _Server([...s.items])..cache.data.addAll(s.cache.data);
      hold.complete();
      expect(s.seen, hasLength(1));

      fresh.offline = true;
      await _open(t, fresh);
      List<bool> badges() => [
            for (final b in t.widgetList<OnlineBadge>(find.byType(OnlineBadge)))
              b.isNew
          ];
      expect(badges(), [false, true]);
      expect(_block, findsNothing);
      await _tap(t, find.byKey(const ValueKey('nav_tab_calendar')));
      expect(_numbers(t), {_today: 1, _in(1): 1});
      expect(badges(), [false, true]);
      await _tap(t, _cell(_in(1)));
      expect(_card('c').hitTestable(), findsOneWidget);
    });

    testWidgets('M-AC39: the answer comes, the network goes at once',
        (t) async {
      final s = _Server([_new('a', 0, '20:00')])..holdSeen = Completer();
      await _open(t, s);
      await _tap(t, _block);
      expect('${s.cache.data}', contains('"unseen":true'));
      s.failing = {'today', 'unclosed', 'new', 'week'}; // after the answer
      s.holdSeen!.complete();
      await _settle(t);
      expect(s.items.single['unseen'], isFalse);
      expect('${s.cache.data}', isNot(contains('"unseen":true')));
      await t.pumpWidget(const SizedBox());
      s.offline = true;
      await _open(t, s, tab: 1);
      expect(_numbers(t), isEmpty);
      expect(find.text('Online').hitTestable(), findsOneWidget);
      expect(find.text('Yeni'), findsNothing);
    });

    testWidgets('D-339: a mark that was not sent does not change the saved day',
        (t) async {
      final s = _Server([_new('a', 0, '20:00')]);
      await _open(t, s);
      final before = '${s.cache.data}';
      s.offline = true;
      await _tap(t, _block);
      await _back(t);
      expect('${s.cache.data}', before);
      await t.pumpWidget(const SizedBox());
      await _open(t, s, tab: 1);
      expect(_numbers(t), {_today: 1});
    });

    testWidgets('M-AC42: «Zəng et» in «Qrafikdən kənar qeydlər» does not mark, '
        'the card opened there does', (t) async {
      final s = _Server([_new('a', 0, '20:00')]);
      await _open(t, s);
      unawaited(showScheduleConflictsSheet(t.element(find.byType(HomeScreen)),
          initial: ScheduleConflicts.fromJson(conflictsBody([
            conflict('a', date: AppointmentsRepository.dayKey(_today))
          ]))));
      await _settle(t);
      await _tap(t, find.descendant(
          of: find.byType(ScheduleConflictsSheet),
          matching: find.text(_az.client_call)));
      expect(find.text(_az.error_generic), findsOneWidget, reason: 'it called');
      expect(s.seen, isEmpty);
      expect(_block, findsOneWidget);
      expect(find.text(_az.badge_new), findsOneWidget);
      await _tap(t, find.textContaining('Səbinə Quliyeva').first);
      expect(_detail, findsOneWidget);
      expect(s.seen, ['POST /v1/appointments/a/seen']);
    });
  });

  group('M-AC43: the focus of the screen reader', () {
    late List<int> focused;

    /// The screen reader is on; [focused]: where the app has sent it.
    Future<SemanticsHandle> reader(WidgetTester t) async {
      focused = [];
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      t.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
          SystemChannels.accessibility, (m) async {
        if (m case {'type': 'focus', 'nodeId': final int id}) focused.add(id);
        return null;
      });
      addTearDown(() => t.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<Object?>(
              SystemChannels.accessibility, null));
      return t.ensureSemantics();
    }

    Finder row(String id) => find.byWidgetPredicate(
        (w) => w is NewBookingRow && w.appointment.id == id);
    int node(WidgetTester t, Finder f) => t.getSemantics(f).id;
    int rowNode(WidgetTester t, String id) =>
        node(t, find.descendant(of: row(id), matching: find.text('Client $id')));
    int blockNode(WidgetTester t) =>
        node(t, find.descendant(of: _block, matching: find.byType(Text)).first);
    void land(WidgetTester t, int id, {bool on = true}) =>
        t.binding.performSemanticsAction(SemanticsActionEvent(
            type: on
                ? SemanticsAction.didGainAccessibilityFocus
                : SemanticsAction.didLoseAccessibilityFocus,
            nodeId: id,
            viewId: t.view.viewId));

    testWidgets('the next row, else the one before, else Home', (t) async {
      final semantics = await reader(t);
      final s = _Server([
        _new('a', 1, '14:30'),
        _new('b', 2, '14:30'),
        _new('c', 3, '14:30'),
        _new('p', 0, '20:00', unseen: false),
      ]);
      await _open(t, s);
      await _tap(t, _block);
      for (final (open, next) in [('b', 'c'), ('c', 'a')]) {
        await _tap(t, find.text('Client $open'));
        focused.clear();
        await _back(t);
        await _settle(t, 20);
        expect(_rows(t), isNot(contains(open)));
        expect(focused, [rowNode(t, next)], reason: 'after $open');
      }
      await _tap(t, find.text('Client a'));
      focused.clear();
      await _back(t);
      await _settle(t, 30);
      expect(_screen, findsNothing);
      expect(focused, [node(t, find.text(_az.today_section_title))]);
      semantics.dispose();
    });

    testWidgets('the block: the next element of Home', (t) async {
      final semantics = await reader(t);
      final s = _Server([_new('a', 1, '14:30'), _new('u', -1, '12:00', unseen: false)]);
      await _open(t, s);
      await _tap(t, _block);
      focused.clear();
      await _back(t);
      await _settle(t, 20);
      expect(_block, findsNothing);
      expect(focused, [
        node(t, find.descendant(
            of: find.byType(UnclosedBlock), matching: find.byType(Text)).first)
      ]);
      semantics.dispose();
    });

    for (final (card, notice) in [(true, false), (false, true), (true, true)]) {
      for (final from in ['the block', 'the screen']) {
        testWidgets('the first element of Home after the last one from $from; '
            'share card: $card, notice: $notice', (t) async {
          final semantics = await reader(t);
          final ids = ['a', if (from == 'the screen') 'b'];
          final s = _Server([for (final id in ids) _new(id, 1, '14:30')]);
          await _open(t, s, overrides: [
            if (card)
              meProvider.overrideWith((ref) async => onboardedMe.copyWith(
                  bookingReadiness: onboardedMe.bookingReadiness
                      .copyWith(ready: false, missing: ['no_services'])))
            else
              bookedMe
          ]);
          if (notice) {
            s.failing = {'today', 'unclosed', 'new'};
            await _pull(t);
          }
          await _tap(t, _block);
          for (final id in ids) {
            if (from == 'the screen') await _tap(t, find.text('Client $id'));
            focused.clear();
            await _back(t);
            await _settle(t, 30);
          }
          expect(_screen, findsNothing);
          expect(_block, findsNothing);
          expect(find.byType(ShareBookingBanner), findsNWidgets(card ? 1 : 0));
          expect(find.byType(StaleNotice), findsNWidgets(notice ? 1 : 0));
          final first = find.byType(card ? ShareBookingBanner : StaleNotice);
          expect(focused, [
            node(t, find.descendant(of: first, matching: find.byType(Text)).first)
          ]);
          semantics.dispose();
        });
      }
    }

    for (final (where, on) in [
      ('on the block', true),
      ('elsewhere', false),
      ('on the block, then elsewhere', false)
    ]) {
      testWidgets('the block goes and comes with a reload, the focus $where',
          (t) async {
        final semantics = await reader(t);
        final s = _Server([_new('a', 1, '14:30')]);
        await _open(t, s);
        if (where != 'elsewhere') land(t, blockNode(t));
        if (where.contains('then')) land(t, blockNode(t), on: false);
        s.items = [];
        await _minute(t);
        await _settle(t);
        expect(_block, findsNothing);
        expect(focused,
            on ? [node(t, find.text(_az.today_section_title))] : isEmpty);
        focused.clear();
        s.items = [_new('b', 1, '14:30')];
        await _minute(t);
        await _settle(t);
        expect(_block, findsOneWidget);
        expect(focused, isEmpty);
        semantics.dispose();
      });
    }

    testWidgets('a row goes with a reload: only when the focus is on it',
        (t) async {
      final semantics = await reader(t);
      final s = _Server([
        for (final (i, id) in ['a', 'b', 'c', 'd'].indexed)
          _new(id, i + 1, '14:30')
      ]);
      final c = await _open(t, s);
      await _tap(t, _block);
      Future<void> without(String id) async {
        s.items = [for (final a in s.items) if (a['id'] != id) a];
        c.invalidate(appointmentsProvider);
        await _settle(t, 20);
        expect(_rows(t), isNot(contains(id)));
      }

      land(t, rowNode(t, 'd'));
      await without('a');
      expect(focused, isEmpty);
      land(t, rowNode(t, 'd'), on: false);
      land(t, rowNode(t, 'b'));
      await without('b');
      expect(focused, [rowNode(t, 'c')]);
      semantics.dispose();
    });

    testWidgets('without a screen reader nothing is sent', (t) async {
      final semantics = await reader(t);
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures();
      await _open(t, _Server([_new('a', 1, '14:30')]));
      await _tap(t, _block);
      focused.clear();
      await _back(t);
      await _settle(t, 20);
      expect(_block, findsNothing);
      expect(focused, isEmpty);
      semantics.dispose();
    });
  });

  group('texts', () {
    test('M-AC24: the texts of the task', () {
      final expected = {
        'az': [
          'Yeni online qeyd', 'Yeni online qeydlər\u00a0·\u00a02', 'Yeni online qeydlər\u00a0·\u00a021',
          'Ən yaxını: x', 'Sabah', 'Yeni', 'Yeni online qeydləri yükləmək alınmadı',
          '1 yeni online qeyd', '2 yeni online qeyd', '5 yeni online qeyd',
        ],
        'ru': [
          'Новая онлайн-запись', 'Новые онлайн-записи\u00a0·\u00a02', 'Новые онлайн-записи\u00a0·\u00a021',
          'Ближайшая: x', 'Завтра', 'Новая', 'Не удалось загрузить новые онлайн-записи',
          '1 новая онлайн-запись', '2 новые онлайн-записи', '5 новых онлайн-записей',
        ],
        'en': [
          'New online booking', 'New online bookings\u00a0·\u00a02', 'New online bookings\u00a0·\u00a021',
          'Next: x', 'Tomorrow', 'New', "Couldn't load new online bookings",
          '1 new online booking', '2 new online bookings', '5 new online bookings',
        ],
      };
      for (final MapEntry(key: lang, value: texts) in expected.entries) {
        final l = lookupAppLocalizations(Locale(lang));
        expect([
          for (final n in ['1', '2', '21']) l.home_new_online_title(n),
          l.home_new_online_next('x'), l.date_tomorrow, l.badge_new,
          l.home_new_online_load_failed,
          for (final n in [1, 2, 5]) l.home_new_online_day_a11y(n),
        ], texts);
      }
    });

    for (final (lang, title) in [
      ('az', 'Yeni online qeydlər'),
      ('ru', 'Новые онлайн-записи'),
      ('en', 'New online bookings'),
    ]) {
      for (final width in [320.0, 393.0]) {
        for (final scale in [1.0, 2.0]) {
          testWidgets('M-AC47: the number and the time never stand alone, '
              '$lang, ${width.toInt()} × $scale', (t) async {
            useTextScale(t, scale);
            for (final n in [3, 12]) {
              await _open(t, _Server([
                    for (var i = 1; i <= n; i++) _new('$i', i, '14:30')
                  ]),
                  size: Size(width, 3000), locale: Locale(lang));
              await loadInter(t);
              final texts = find.descendant(of: _block, matching: find.byType(Text));
              final block = [
                for (var i = 0; i < 3; i++) _lines(t, texts.at(i))
              ];
              if ((lang, width, scale, n) == ('ru', 320.0, 1.0, 3)) {
                expect(block.first, ['Новые онлайн-', 'записи · 3']);
              }
              await _tap(t, _block);
              final screen = _lines(t,
                  find.descendant(of: _screen, matching: find.textContaining(title)));
              final rows = [
                if (scale == 2)
                  for (final e in find
                      .descendant(
                          of: find.byType(NewBookingRow),
                          matching: find.textContaining('14:30'))
                      .evaluate())
                    _lines(t, find.byElementPredicate((x) => x == e))
              ];
              for (final lines in rows) {
                expect(lines.last, endsWith(' 14:30'));
              }
              expect(rows, hasLength(scale == 2 ? n : 0));
              for (final line in [
                for (final lines in [...block, screen, ...rows]) ...lines
              ]) {
                expect(line, isNot(startsWith('·')));
                expect(line, isNot(matches(r'^[\d:]+$')));
              }
              expect(block.first.last, endsWith(' · $n'));
              expect(block[1].last, endsWith(' 14:30'));
              expect(screen.last, endsWith(' · $n'));
              await t.pumpWidget(const SizedBox());
            }
          });
        }
      }
    }

    for (final n in [3, 12, 60]) {
      testWidgets('M-AC47: en, 320 × 2, $n: the title is as large as the line '
          'allows, not cut, the number is whole', (t) async {
        useTextScale(t, 2);
        await _open(t, _Server([
              for (var i = 0; i < n; i++) _new('$i', 1 + i % 30, '14:30')
            ]),
            size: const Size(320, 3000), locale: const Locale('en'));
        await loadInter(t);
        final title =
            find.descendant(of: _block, matching: find.byType(Text)).first;
        expect(_lines(t, title), ['New online', 'bookings · $n']);
        expectNotCut(t, _block);
        final p = t.renderObject<RenderParagraph>(
            find.descendant(of: title, matching: find.byType(RichText)));
        // The unbreakable part takes the line but for 2 at most.
        final part = p.getMinIntrinsicWidth(double.infinity);
        final line = p.constraints.maxWidth;
        expect(part, inInclusiveRange(line - 2, line));
        expect(p.textScaler.scale(16) / 32, inExclusiveRange(.85, 1));
      });
    }

    const service = 'Manikür və pedikür, gel-lak örtüyü ilə birlikdə';
    const name = 'Şəhrəbanu Məmmədquluzadə-Rüstəmova';
    for (final (lang, one, two, row, card, tomorrow) in [
      ('az', 'Yeni online qeyd. Sabah, 14:30, ',
          'Yeni online qeydlər, 2. Ən yaxını: sabah, 14:30, ', 'sabah, 14:30',
          'Yeni online qeyd', 'Sabah'),
      ('ru', 'Новая онлайн-запись. Завтра, 14:30, ',
          'Новые онлайн-записи, 2. Ближайшая: завтра, 14:30, ', 'завтра, 14:30',
          'Новая онлайн-запись', 'Завтра'),
      ('en', 'New online booking. Tomorrow, 14:30, ',
          'New online bookings, 2. Next: tomorrow, 14:30, ', 'tomorrow, 14:30',
          'New online booking', 'Tomorrow'),
    ]) {
      testWidgets('M-AC25, M-AC26: what the screen reader gets, $lang',
          (t) async {
        final semantics = t.ensureSemantics();
        final l = lookupAppLocalizations(Locale(lang));
        final a = _new('a', 1, '14:30', name: name, service: service);
        final s = _Server([a]);
        await _open(t, s, locale: Locale(lang));
        SemanticsNode node(String label) =>
            t.getSemantics(find.bySemanticsLabel(label));
        expect(node('$one$name, $service'),
            containsSemantics(isButton: true, hasTapAction: true));
        expect(t.getSize(_block).height, greaterThanOrEqualTo(44));

        s.items = [
          _new('a', 1, '14:30', deleted: true, service: service),
          _new('b', 4, '12:00', name: name, service: service),
        ];
        await _minute(t);
        expect(_inBlock('${l.client_deleted}\u00a0· $service'), findsOneWidget);
        expect(node('$two${l.client_deleted}, $service'),
            containsSemantics(isButton: true, hasTapAction: true));
        await _tap(t, _block);
        final title = find.descendant(
            of: _screen, matching: find.text(l.home_new_online_title('2')));
        expect(t.getSemantics(title).label.replaceAll('\u00a0', ' '),
            '${two.split(',').first} · 2');
        expect(find.text(tomorrow), findsOneWidget);
        expect(node('${l.client_deleted}, $service, $row'),
            containsSemantics(isButton: true, hasTapAction: true));
        for (final r in find.byType(NewBookingRow).evaluate()) {
          expect(r.size!.height, greaterThanOrEqualTo(44));
        }
        await _back(t);

        // The card in the list of the day: first what it is, «Yeni» not again.
        s.items = [_new('a', 0, '20:00', name: name)];
        await _minute(t);
        final label = t.getSemantics(find.descendant(
            of: find.byType(AppointmentCard), matching: find.text(name))).label;
        expect(label, startsWith('$card\n'));
        expect(label.split('\n'), isNot(contains(l.badge_new)));
        expect(label.split('\n').where((x) => x == card), hasLength(1));
        semantics.dispose();
      });
    }

    for (final lang in ['az', 'ru', 'en']) {
      for (final (width, scale) in [(320.0, 2.0), (320.0, 1.0), (393.0, 2.0)]) {
        testWidgets('M-AC27: nothing is cut or sticks out, $lang, '
            '${width.toInt()} × $scale', (t) async {
          final l = lookupAppLocalizations(Locale(lang));
          useTextScale(t, scale);
          final s = _Server([
            _new('a', 0, '20:00', name: 'Leyla'),
            _new('b', 0, '21:00', name: 'Nigar', unseen: false),
            _new('c', 14, '12:00', name: 'Könül'),
          ]);
          await _open(t, s, size: Size(width, 2600), locale: Locale(lang));
          await loadInter(t);
          await _settle(t);
          expect(t.takeException(), isNull);
          expectNotCut(t, _block);
          for (final (id, text) in [('a', l.badge_new), ('b', l.badge_online)]) {
            final card = find.byWidgetPredicate((w) =>
                w is AppointmentCard && w.appointment.id == id);
            final pill = find.descendant(
                of: card, matching: find.byType(OnlineBadge));
            expectOneLineInside(
                t, find.descendant(of: pill, matching: find.text(text)), pill);
            expect(t.getRect(pill).right,
                lessThanOrEqualTo(t.getRect(find.byKey(const ValueKey('contact_call')).first).left));
          }
          await _tap(t, _block);
          expect(t.takeException(), isNull);
          expectNotCut(t, _screen);
          await _back(t);
        });
      }
    }
  });
}

/// Today is still on its way, the other lists have failed.
class _TodayNeverComes extends AppointmentsNotifier {
  @override
  Future<List<Never>> build(DateRange arg) => arg.status == null
      ? Completer<List<Never>>().future
      : Future.error(const ApiError(ApiError.network));
}

/// The list of new ones is still on its way.
class _NewNeverComes extends AppointmentsNotifier {
  @override
  Future<List<Never>> build(DateRange arg) =>
      arg.unseen ? Completer<List<Never>>().future : Future.value(const []);
}
