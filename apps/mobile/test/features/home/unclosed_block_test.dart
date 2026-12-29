// FB-13b, B1–B20: «Bağlanmamış qeydlər» on Home and «Hamısı», on a server that
// filters by date and status as the real one. Now = 22.12.2026, 11:00 Baku.
import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sheasy/app.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/storage/session_store.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/features/auth/presentation/sign_in_screen.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/calendar/presentation/widgets/price_sheet.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/home/presentation/unclosed_screen.dart';
import 'package:sheasy/features/home/presentation/widgets/today_summary_card.dart';
import 'package:sheasy/features/home/presentation/widgets/unclosed_block.dart';
import 'package:sheasy/features/settings/presentation/session_exit.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/api/fake_backend.dart';
import '../../core/widgets/visual_check.dart';
import '../../test_me.dart';
import '../calendar/appointments_harness.dart';

class _MemoryCache extends SecureCache {
  final data = <dynamic, Object?>{};
  int writes = 0;
  @override
  Future<Box<T>> open<T>(String name) async => _MapBox<T>(data, () => writes++);
  @override
  Future<void> wipe() async => data.clear();
}

class _MapBox<T> implements Box<T> {
  _MapBox(this._data, this._onWrite);
  final Map<dynamic, Object?> _data;
  final void Function() _onWrite;
  @override
  Iterable<dynamic> get keys => _data.keys;
  @override
  T? get(dynamic key, {T? defaultValue}) => _data[key] as T? ?? defaultValue;
  @override
  Future<void> putAll(Map<dynamic, T> entries) async {
    _onWrite();
    _data.addAll(entries);
  }

  @override
  Future<void> deleteAll(Iterable<dynamic> keys) async {
    _onWrite();
    keys.toList().forEach(_data.remove);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// How the server answers a status change.
enum Write { ok, offline, broken, badBody, lost, cancelledElsewhere }

class UnclosedServer {
  UnclosedServer(this.items);
  List<Map<String, Object?>> items;
  final cache = _MemoryCache();
  Write write = Write.ok;

  /// Set → the answer of a status change waits for it.
  Completer<void>? hold;
  bool failUnclosed = false;
  bool failAll = false;
  bool offline = false;

  /// Set → the lists wait for it.
  Completer<void>? holdLists;

  /// Set → `/seen` waits for it.
  Completer<void>? holdSeen;

  /// The session is over: every GET and the refresh of the token get 401.
  bool expired = false;

  late final fake = FakeBackend((o) async {
    final path = o.uri.path;
    final q = o.uri.queryParameters;
    Never offline() =>
        throw DioException.connectionError(requestOptions: o, reason: 'x');
    if (this.offline) offline();
    if (path == '/v1/auth/refresh') return (401, err('INVALID_REFRESH_TOKEN'));
    if (expired && o.method == 'GET') return (401, err('UNAUTHORIZED'));
    if (path == '/v1/me') return (200, onboardedMe.toJson());
    if (path == '/v1/me/days-off' || path == '/v1/me/special-days') {
      return (200, {'items': <Object>[]});
    }
    if (path == '/v1/me/working-hours') return (200, {'days': closedWeek});
    if (path == '/v1/appointments') {
      await holdLists?.future;
      if (failAll || failUnclosed && q['status'] != null && q['unseen'] == null) {
        return (500, err('INTERNAL'));
      }
      String day(Map a) => toBaku(DateTime.parse(a['startsAt'] as String))
          .toIso8601String()
          .substring(0, 10);
      return (
        200,
        jsonDecode(jsonEncode({
          'items': [
            for (final a in items)
              if (day(a).compareTo(q['from']!) >= 0 &&
                  day(a).compareTo(q['to']!) <= 0 &&
                  (q['status'] == null || q['status'] == a['status']))
                a
          ]
        })) as Object
      );
    }
    if (path.endsWith('/seen')) {
      await holdSeen?.future;
      items.firstWhere((a) => a['id'] == o.uri.pathSegments[2])['unseen'] = false;
      return (204, '');
    }
    if (path.endsWith('/status')) {
      await hold?.future;
      final a = items.firstWhere((a) => a['id'] == o.uri.pathSegments[2]);
      void save() => a.addAll((o.data as Map).cast());
      switch (write) {
        case Write.ok:
          save();
          return (200, jsonDecode(jsonEncode(a)) as Object);
        case Write.offline:
          offline();
        case Write.broken:
          return (500, err('INTERNAL'));
        case Write.badBody:
          return (200, {'id': 1});
        case Write.lost:
          save();
          offline();
        case Write.cancelledElsewhere:
          a['status'] = 'cancelled';
          return (
            409,
            {
              ...err('INVALID_STATUS_TRANSITION'),
              'details': {'from': 'cancelled', 'to': 'completed'}
            }
          );
      }
    }
    return (404, err('NOT_FOUND'));
  });

  List<Object?> get writes =>
      [for (final r in fake.requests) if (r.method != 'GET') r.data];
  List<String> get unclosedLists => [
        for (final r in fake.requests)
          if (r.uri.queryParameters['status'] != null &&
              r.uri.queryParameters['unseen'] == null)
            '${r.uri}'
      ];
}

/// [day] of December 2026 (0 = 30.11, -8 = 22.11), Baku time.
Map<String, Object?> past(String id, int day, int hour,
        {String? name,
        bool deleted = false,
        int minute = 0,
        String price = '20.00',
        String status = 'scheduled',
        String service = 'Manikür'}) =>
    appt(
        id: id,
        startsAt: bakuToUtcIso(DateTime(2026, 12, day), hour * 60 + minute),
        endsAt: bakuToUtcIso(DateTime(2026, 12, day), hour * 60 + minute + 60),
        clientName: deleted ? null : name ?? 'Müştəri $id',
        serviceName: service,
        priceAmount: price,
        status: status);

List<Map<String, Object?>> many(int n) =>
    [for (var i = 0; i < n; i++) past('m$i', 21 - i ~/ 9, 18 - i % 9)];

DateTime now = DateTime.utc(2026, 12, 22, 7);

void _test(String name, Future<void> Function(WidgetTester t) body) =>
    testWidgets(name, (t) {
      now = DateTime.utc(2026, 12, 22, 7);
      return withClock(Clock(() => now), () => body(t));
    });

Future<void> _settle(WidgetTester t, [int n = 12]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _open(WidgetTester t, UnclosedServer s,
    {Size size = const Size(390, 1600),
    bool dark = true,
    Locale locale = const Locale('az')}) async {
  await pumpScreen(t,
      api: AppointmentsApi([]),
      size: size,
      dark: dark,
      locale: locale,
      scaffold: false,
      home: const MainShell(),
      overrides: [
        bookedMe,
        secureCacheProvider.overrideWithValue(s.cache),
        apiClientProvider.overrideWith((ref) => buildApiDio(
              store: ref.watch(sessionStoreProvider),
              onSessionExpired: () async {},
              onOffline: (v) => ref.read(offlineProvider.notifier).state = v,
              adapter: s.fake,
              debug: false,
            )),
      ]);
  await _settle(t);
}

/// The whole app, with the real end of the session.
Future<void> _openApp(WidgetTester t, UnclosedServer s) async {
  t.view
    ..physicalSize = const Size(390, 1600)
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({
    SessionStore.accessTokenKey: 'a',
    SessionStore.refreshTokenKey: 'r',
  });
  await t.pumpWidget(ProviderScope(
    overrides: [
      secureCacheProvider.overrideWithValue(s.cache),
      apiClientProvider.overrideWith((ref) => buildApiDio(
            store: ref.watch(sessionStoreProvider),
            onSessionExpired: () => ref.read(sessionProvider.notifier).expire(),
            onOffline: (v) => ref.read(offlineProvider.notifier).state = v,
            adapter: s.fake,
            debug: false,
          )),
    ],
    child: const SheasyApp(),
  ));
  await t.pump(const Duration(seconds: 3)); // splash
  await _settle(t, 25);
}

Finder _in(String id, Finder f) =>
    find.descendant(of: find.byKey(ValueKey(id)).last, matching: f);
Finder _close(String id) => _in(id, find.byType(FilledButton));
List<String> _rows(WidgetTester t, [Finder? of]) => [
      for (final e in find
          .descendant(
              of: of ?? find.byType(UnclosedCard).last,
              matching: find.byWidgetPredicate((w) =>
                  w.runtimeType.toString() == '_UnclosedRow'))
          .evaluate())
        (e.widget.key! as ValueKey<String>).value
    ];
String _sum(WidgetTester t) =>
    t.widget<TodaySummaryCard>(find.byType(TodaySummaryCard, skipOffstage: false)).sumLabel;

Future<void> _tap(WidgetTester t, Finder f, [int frames = 25]) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await _settle(t, frames);
}

Future<void> _more(WidgetTester t, String id, String action) async {
  await _tap(t, _in(id, find.byIcon(LucideIcons.ellipsisVertical)));
  await _tap(t, find.text(action));
}

const _done = {'status': 'completed', 'priceAmount': '20.00'};
const _undone = {'status': 'scheduled', 'priceAmount': '20.00'};
const _title = 'Bağlanmamış qeydlər\u00a0·\u00a0';
final _toast = find.byType(SnackBar);
Finder _said(String text) => find.descendant(of: _toast, matching: find.text(text));

/// Starts at 23:58 in Baku, on a Wednesday if no [day] of December is given;
/// the time goes on with `pump` and [_asleep].
Future<void> _evening(WidgetTester t, Future<void> Function() body,
    {int day = 23}) {
  _asleep = Duration.zero;
  final from = t.binding.clock.now();
  final start = DateTime.utc(2026, 12, day, 19, 58);
  return withClock(
      Clock(() => start.add(t.binding.clock.now().difference(from) + _asleep)),
      body);
}

/// How long the app was in the background: its timers did not run.
Duration _asleep = Duration.zero;

/// A new day comes: midnight on the open screen or, with [morning], a return
/// from the background at 09:00. [check] in every frame of the 3 s after it.
Future<void> _newDay(WidgetTester t, void Function() check,
    {required bool morning}) async {
  final next = bakuToday().add(const Duration(days: 1));
  if (morning) {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
    _asleep = untilBakuMidnight() + const Duration(hours: 9);
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
    }
  } else {
    await t.pump(untilBakuMidnight() - const Duration(milliseconds: 20));
  }
  for (var i = 0; i < 60; i++) {
    await t.pump(const Duration(milliseconds: 50));
    check();
  }
  expect(bakuToday(), next);
}

Future<void> _minute(WidgetTester t) async {
  await t.pump(const Duration(seconds: 60));
  await _settle(t);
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

void main() {
  setUpAll(() async {
    initBakuTime();
    // The message at the bottom is in the font of the system; the square test
    // font in its place is wider than the phone.
    await (FontLoader('Roboto')
          ..addFont(rootBundle.load('assets/google_fonts/Inter-Regular.ttf')))
        .load();
  });

  group('what and where', () {
    _test('B1: one request; above «Bu gün»; the newest first', (t) async {
      final s = UnclosedServer([past('y', 21, 18), past('t', 22, 9)]);
      await _open(t, s);
      expect(s.unclosedLists, hasLength(1));
      expect(s.unclosedLists.single,
          endsWith('/v1/appointments?from=2026-11-22&to=2026-12-22&status=scheduled'));
      expect(find.text('${_title}2'), findsOneWidget);
      expect(_rows(t), ['t', 'y']);
      expect(_in('t', find.text('Bu gün, 09:00')), findsOneWidget);
      expect(_in('y', find.text('Dünən, 18:00')), findsOneWidget);
      expect(_in('y', find.text('Manikür · 20\u00a0₼')), findsOneWidget);
      expect(t.getBottomLeft(find.byType(UnclosedBlock)).dy,
          lessThan(t.getTopLeft(find.byType(TodaySummaryCard)).dy));
    });

    _test('B2: 30 days back, not 31; a running one appears within a minute',
        (t) async {
      final s = UnclosedServer(
          [past('30', -8, 10), past('31', -9, 10), past('run', 22, 10, minute: 30)]);
      await _open(t, s);
      expect(_rows(t), ['30']);
      expect(_in('30', find.text('22 noyabr, 10:00')), findsOneWidget);
      now = DateTime.utc(2026, 12, 22, 7, 29, 59);
      await t.pump(const Duration(seconds: 60));
      await _settle(t);
      expect(_rows(t), ['30']);
      now = DateTime.utc(2026, 12, 22, 7, 30); // it ends now
      await t.pump(const Duration(seconds: 60));
      await _settle(t);
      expect(_rows(t), ['run', '30']);
    });

    _test('midnight: the 31st day leaves, today and yesterday move', (t) async {
      final s = UnclosedServer([past('30', -8, 10), past('t', 22, 9)]);
      await _open(t, s);
      expect(_rows(t), ['t', '30']);
      now = DateTime.utc(2026, 12, 22, 20, 0, 1);
      await t.pump(const Duration(hours: 13));
      await _settle(t);
      expect(_rows(t), ['t']);
      expect(_in('t', find.text('Dünən, 09:00')), findsOneWidget);
    });

    for (final (n, rows, all) in [
      (0, 0, null),
      (1, 1, null),
      (3, 3, null),
      (4, 3, 'Hamısı (4)'),
      (45, 3, 'Hamısı (45)'),
    ]) {
      _test('B3: $n unclosed', (t) async {
        await _open(t, UnclosedServer(many(n)));
        expect(find.byType(UnclosedBlock), n == 0 ? findsNothing : findsOneWidget);
        if (n > 0) expect(_rows(t), hasLength(rows));
        expect(find.textContaining('Hamısı ('), all == null ? findsNothing : findsOneWidget);
        if (all != null) expect(find.text(all), findsOneWidget);
      });
    }

    _test('B4: «Hamısı» shows all four and closes itself after the last one',
        (t) async {
      await _open(t, UnclosedServer(many(4)));
      await _tap(t, find.text('Hamısı (4)'));
      expect(find.byType(UnclosedScreen), findsOneWidget);
      expect(_rows(t), ['m0', 'm1', 'm2', 'm3']);
      for (final id in ['m0', 'm1', 'm2', 'm3']) {
        expect(find.byType(UnclosedScreen), findsOneWidget);
        await _tap(t, _close(id));
      }
      expect(find.byType(UnclosedScreen), findsNothing);
      expect(find.byType(UnclosedBlock), findsNothing);
      expect(_said('Müştəri m3 · Tamamlandı · +20\u00a0₼'), findsOneWidget);
    });

    _test('«Hamısı» follows midnight', (t) async {
      await _open(t, UnclosedServer([...many(3), past('30', -8, 10)]));
      await _tap(t, find.text('Hamısı (4)'));
      now = DateTime.utc(2026, 12, 22, 20, 0, 1);
      await t.pump(const Duration(hours: 13));
      await _settle(t);
      expect(_rows(t), ['m0', 'm1', 'm2']);
    });

    _test('B5: the client is deleted', (t) async {
      final s = UnclosedServer([past('d', 21, 18, deleted: true)]);
      await _open(t, s);
      expect(_in('d', find.text('Silinmiş müştəri')), findsOneWidget);
      await _tap(t, _close('d'));
      expect(s.writes, [_done]);
      expect(_said('Silinmiş müştəri · Tamamlandı · +20\u00a0₼'), findsOneWidget);
    });
  });

  group('closing', () {
    _test('B6: one POST with the shown price; the row waits for the answer',
        (t) async {
      final s = UnclosedServer(many(3));
      await _open(t, s);
      s.hold = Completer();
      await _tap(t, _close('m0'));
      expect(s.writes, [_done]);
      expect(_in('m0', find.byType(CircularProgressIndicator)), findsOneWidget);
      // Nothing else in the block works meanwhile.
      await _tap(t, _close('m1'));
      await _tap(t, _in('m1', find.byIcon(LucideIcons.ellipsisVertical)));
      await _tap(t, _in('m1', find.text('Müştəri m1')));
      expect(s.writes, hasLength(1));
      expect(find.byType(BottomSheet), findsNothing);
      expect(_rows(t), ['m0', 'm1', 'm2']);
      expect(_toast, findsNothing);

      s.hold!.complete();
      await _settle(t);
      expect(_rows(t), ['m1', 'm2']);
      expect(find.text('${_title}2'), findsOneWidget);
      expect(_said('Müştəri m0 · Tamamlandı · +20\u00a0₼'), findsOneWidget);
      expect(_said('Geri al'), findsOneWidget);
      await t.pump(const Duration(seconds: 5));
      await _settle(t);
      expect(_toast, findsNothing);
    });

    _test('B7: «Məbləğ» grows by a today\'s one only', (t) async {
      await _open(t, UnclosedServer([past('t', 22, 9), past('y', 21, 18)]));
      expect(_sum(t), '0\u00a0₼');
      await _tap(t, _close('y'));
      expect(_sum(t), '0\u00a0₼');
      await _tap(t, _close('t'));
      expect(_sum(t), '20\u00a0₼');
    });

    _test('B8: twice in a frame, during the request, right after the answer',
        (t) async {
      final s = UnclosedServer(many(3));
      await _open(t, s);
      final at = t.getCenter(_close('m0'));
      final hold = s.hold = Completer();
      await t.tapAt(at);
      await t.tapAt(at);
      await _settle(t, 4);
      await t.tapAt(at);
      hold.complete();
      s.hold = null;
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 60));
        await t.tapAt(at);
      }
      await _settle(t, 30);
      expect(s.writes, hasLength(1));
      expect(_rows(t), ['m1', 'm2']);
      await _tap(t, _close('m1')); // and then it works again
      expect(s.writes, hasLength(2));
    });

    _test('B9: «Gəlmədi»', (t) async {
      final s = UnclosedServer(many(2));
      await _open(t, s);
      await _more(t, 'm0', 'Gəlmədi');
      expect(s.writes, [
        {'status': 'no_show'}
      ]);
      expect(_said('Müştəri m0 · Gəlmədi'), findsOneWidget);
      expect(_said('Geri al'), findsOneWidget);
      await _tap(t, find.text('Geri al'));
      expect(s.writes.last, {'status': 'scheduled'}); // B12
      expect(_rows(t), ['m0', 'm1']);
    });

    _test('B10: another price', (t) async {
      final s = UnclosedServer(many(2));
      await _open(t, s);
      await _more(t, 'm0', 'Qiyməti dəyiş və tamamla');
      await t.enterText(find.byType(TextField), '25');
      await t.pump();
      await _tap(t, find.text('Tamamla · 25\u00a0₼'));
      expect(s.writes, [
        {'status': 'completed', 'priceAmount': '25.00'}
      ]);
      expect(find.byType(PriceSheet), findsNothing);
      expect(_said('Müştəri m0 · Tamamlandı · +25\u00a0₼'), findsOneWidget);
      expect(_rows(t), ['m1']);
      // B12: the price before closing comes back.
      await _tap(t, find.text('Geri al'));
      expect(s.writes, hasLength(2));
      expect(s.writes.last, _undone);
      expect(_rows(t), ['m0', 'm1']);
      expect(_in('m0', find.text('Manikür · 20\u00a0₼')), findsOneWidget);
    });

    _test('the price sheet: 409 closes it and the row leaves', (t) async {
      final s = UnclosedServer(many(2))..write = Write.cancelledElsewhere;
      await _open(t, s);
      await _more(t, 'm0', 'Qiyməti dəyiş və tamamla');
      await _tap(t, find.text('Tamamla · 20\u00a0₼'));
      expect(find.byType(PriceSheet), findsNothing);
      expect(_said('Qeydin statusu artıq dəyişib. Yeni statusa baxın'), findsOneWidget);
      expect(_rows(t), ['m1']);
    });

    _test('B11: «Ləğv et» asks first, no undo', (t) async {
      final s = UnclosedServer(many(3));
      await _open(t, s);
      await _tap(t, _close('m2'));
      s.fake.requests.clear();
      await _more(t, 'm0', 'Ləğv et');
      expect(find.text('Qeyd ləğv edilsin?'), findsOneWidget);
      expect(s.writes, isEmpty);
      await _tap(t, find.widgetWithText(FilledButton, 'Ləğv et'));
      expect(s.writes, [
        {'status': 'cancelled'}
      ]);
      expect(_rows(t), ['m1']);
      expect(find.text('Geri al'), findsNothing);
    });

    for (final byMenu in [true, false]) {
      _test('B11: the card of a 30 days old one, by the menu: $byMenu', (t) async {
        final s = UnclosedServer([past('30', -8, 10, name: 'Köhnə')]);
        await _open(t, s);
        byMenu
            ? await _more(t, '30', 'Qeydi aç')
            : await _tap(t, _in('30', find.text('Köhnə')));
        final sheet = find.byType(AppointmentDetailSheet);
        expect(find.descendant(of: sheet, matching: find.text('Köhnə')), findsOneWidget);
        await _tap(t, find.descendant(of: sheet, matching: find.text('Gəlmədi')));
        expect(s.writes, [
          {'status': 'no_show'}
        ]);
        Navigator.of(t.element(sheet)).pop();
        await _settle(t);
        expect(find.byType(UnclosedBlock), findsNothing);
      });
    }
  });

  group('«Geri al»', () {
    _test('B12: one request, the row and «Məbləğ» as before', (t) async {
      final s = UnclosedServer(
          [past('t2', 22, 9), past('t1', 22, 8, price: '20.00'), past('y', 21, 18)]);
      await _open(t, s);
      await _tap(t, _close('t1'));
      expect(_sum(t), '20\u00a0₼');
      await _tap(t, find.text('Geri al'));
      expect(s.writes, [_done, _undone]);
      expect(_rows(t), ['t2', 't1', 'y']);
      expect(_sum(t), '0\u00a0₼');
      expect(_toast, findsNothing);
    });

    _test('four, one closed, undone', (t) async {
      await _open(t, UnclosedServer(many(4)));
      await _tap(t, _close('m0'));
      expect(_rows(t), ['m1', 'm2', 'm3']);
      expect(find.textContaining('Hamısı ('), findsNothing);
      await _tap(t, find.text('Geri al'));
      expect(_rows(t), ['m0', 'm1', 'm2']);
      expect(find.text('Hamısı (4)'), findsOneWidget);
    });

    _test('B13: closed on «Hamısı», undone on Home', (t) async {
      final s = UnclosedServer(many(5));
      await _open(t, s);
      await _tap(t, find.text('Hamısı (5)'));
      await _tap(t, _close('m0'));
      await _tap(t, find.byIcon(LucideIcons.chevronLeft));
      expect(find.byType(UnclosedScreen), findsNothing);
      await _tap(t, find.text('Geri al'));
      expect(s.writes, [_done, _undone]);
      expect(_rows(t), ['m0', 'm1', 'm2']);
      expect(t.takeException(), isNull);
    });

    _test('B13: closed on Home, undone on another tab; the answer comes there',
        (t) async {
      final s = UnclosedServer(many(1));
      await _open(t, s);
      s.hold = Completer();
      await _tap(t, _close('m0'));
      await _tap(t, find.byKey(const ValueKey('nav_tab_settings')));
      s.hold!.complete();
      await _settle(t);
      await _tap(t, find.text('Geri al'));
      expect(s.writes, [_done, _undone]);
      await _tap(t, find.byKey(const ValueKey('nav_tab_home')));
      expect(_rows(t), ['m0']);
    });

    _test('pressed while the next close is on its way: both are sent',
        (t) async {
      final s = UnclosedServer(many(3));
      await _open(t, s);
      await _tap(t, _close('m0'));
      s.hold = Completer();
      await _tap(t, _close('m1'));
      await _tap(t, find.text('Geri al'));
      expect(s.writes, hasLength(2));
      s.hold!.complete();
      await _settle(t, 25);
      expect(s.writes, [_done, _done, _undone]);
      expect(_rows(t), ['m0', 'm2']);
    });

    for (final (write, text) in [
      (Write.cancelledElsewhere, 'Qeydin statusu artıq dəyişib. Yeni statusa baxın'),
      (Write.offline, 'İnternet bağlantısı yoxdur'),
    ]) {
      _test('B14: $write', (t) async {
        final s = UnclosedServer(many(2));
        await _open(t, s);
        await _tap(t, _close('m0'));
        s.write = write;
        final before = s.unclosedLists.length;
        await _tap(t, find.text('Geri al'));
        expect(_said(text), findsOneWidget);
        expect(_rows(t), ['m1']);
        expect(s.unclosedLists.length, greaterThan(before));
      });
    }

    for (final status in ['completed', 'no_show']) {
      _test('TECH-138: saved, the answer lost, after $status: no error',
          (t) async {
        final s = UnclosedServer(many(2));
        await _open(t, s);
        if (status == 'completed') {
          await _tap(t, _close('m0'));
        } else {
          await _tap(t, _in('m0', find.byIcon(LucideIcons.ellipsisVertical)));
          await _tap(t, find.text('Gəlmədi'));
        }
        s.write = Write.lost;
        await _tap(t, find.text('Geri al'));
        expect(s.items.first['status'], 'scheduled');
        expect(_rows(t), ['m0', 'm1']);
        expect(_said('İnternet bağlantısı yoxdur'), findsNothing);
        expect(_sum(t), '0\u00a0₼');
      });
    }

    for (final answered in [true, false]) {
      _test('signed out: no message, no request, answered before: $answered',
          (t) async {
        final s = UnclosedServer(many(1));
        await _open(t, s);
        if (!answered) s.hold = Completer();
        await _tap(t, _close('m0'));
        expect(_toast, answered ? findsOneWidget : findsNothing);
        openSignIn(t.element(find.byType(HomeScreen)));
        await t.pump();
        s.hold?.complete(); // while Home is still under the coming Sign-in
        await _settle(t, 25);
        expect(find.byType(SignInScreen), findsOneWidget);
        expect(_toast, findsNothing);
        expect(find.textContaining('Müştəri m0'), findsNothing);
        expect(s.writes, hasLength(1));
        expect(t.takeException(), isNull);
      });
    }

    for (final write in [null, Write.ok, Write.offline, Write.broken]) {
      _test('the session expired: no name, no request, answer after it: $write',
          (t) async {
        final s = UnclosedServer(many(1));
        await _openApp(t, s);
        if (write != null) s.hold = Completer();
        await _tap(t, _close('m0'));
        expect(find.text('Geri al'), write == null ? findsOneWidget : findsNothing);
        s.expired = true;
        final c = ProviderScope.containerOf(t.element(find.byType(HomeScreen)));
        final over = Completer<void>();
        c.listen(sessionProvider, (_, status) {
          if (status == SessionStatus.expired) over.complete();
        });
        c.read(appointmentsTickProvider.notifier).state++;
        for (var i = 0; !over.isCompleted && i < 50; i++) {
          await t.pump(const Duration(milliseconds: 5));
        }
        expect(over.isCompleted, isTrue);
        await t.pump();
        // Home is still under the coming Sign-in.
        expect(find.byType(HomeScreen, skipOffstage: false), findsOneWidget);
        final sent = s.fake.requests.length;
        if (write != null) s.write = write;
        s.hold?.complete();
        for (var i = 0; i < 25; i++) {
          await t.pump(const Duration(milliseconds: 50));
          // A message that was there before slides away first.
          if (write == null && i < 10) continue;
          expect(find.descendant(of: _toast, matching: find.textContaining('m0')),
              findsNothing);
          expect(find.text('Geri al'), findsNothing);
        }
        expect(find.byType(SignInScreen), findsOneWidget);
        expect(find.textContaining('Müştəri m0'), findsNothing);
        expect(_said('Sessiyanın vaxtı bitib. Yenidən daxil olun'),
            findsOneWidget);
        expect(s.fake.requests.where((r) => r.path.endsWith('/status')),
            hasLength(1));
        // Home, still under Sign-in, may read its list again: with no token.
        for (final r in s.fake.requests.skip(sent)) {
          expect(r.method, 'GET');
          expect(r.headers['Authorization'], isNull);
        }
        expect(t.takeException(), isNull);
        await _settle(t, 200);
      });
    }

    _test('a screen reader has as long as it needs', (t) async {
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(accessibleNavigation: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await _open(t, UnclosedServer(many(1)));
      await _tap(t, _close('m0'));
      await t.pump(const Duration(seconds: 20));
      await _settle(t);
      expect(find.text('Geri al'), findsOneWidget);
    });
  });

  group('TECH-138 rule 5: the error and «Təkrar» stay', () {
    final l = lookupAppLocalizations(const Locale('az'));
    const noShow = {'status': 'no_show'};

    Future<void> resume(WidgetTester t) async {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        t.binding.handleAppLifecycleStateChanged(state);
      }
      await _settle(t, 25);
    }

    void expectError(String id, [String? text]) {
      expect(_in(id, find.text(text ?? l.err_network)), findsOneWidget);
      expect(_in(id, find.text(l.home_unclosed_retry)), findsOneWidget);
    }

    void expectPlain(String id) {
      expect(_in(id, find.text(l.home_unclosed_retry)), findsNothing);
      expect(_in(id, find.text(l.appt_complete)), findsOneWidget);
    }

    _test('5.1 a return to the app keeps it; «Təkrar» closes the row',
        (t) async {
      final s = UnclosedServer(many(2))..write = Write.offline;
      await _open(t, s);
      await _tap(t, _close('m0'));
      await resume(t);
      expectError('m0');
      s.write = Write.ok;
      await _tap(t, _close('m0'));
      expect(_rows(t), ['m1']);
    });

    _test('5.2 «Gəlmədi»: «Təkrar» after a return is still «Gəlmədi»',
        (t) async {
      final s = UnclosedServer(many(2))..write = Write.offline;
      await _open(t, s);
      await _more(t, 'm0', l.appt_no_show);
      await resume(t);
      s.write = Write.ok;
      await _tap(t, _close('m0'));
      expect(s.writes, [noShow, noShow]);
    });

    _test('5.3 closed on another phone: the row and its error leave', (t) async {
      final s = UnclosedServer([past('t', 22, 9), past('y', 21, 18)])
        ..write = Write.offline;
      await _open(t, s);
      await _tap(t, _close('t'));
      s.items.first['status'] = 'completed';
      await resume(t);
      expect(_rows(t), ['y']);
      expect(_toast, findsNothing);
      expect(_sum(t), '20\u00a0₼');
      s.items.first['status'] = 'scheduled';
      await resume(t);
      expectPlain('t');
    });

    _test('5.3 the row leaves while another request runs: its error stays gone',
        (t) async {
      final s = UnclosedServer(many(3))..write = Write.offline;
      await _open(t, s);
      await _tap(t, _close('m0'));
      // The other request fails too: nothing reads the list after it.
      s.hold = Completer<void>();
      await _tap(t, _close('m1'));
      s.items.first['status'] = 'completed';
      await resume(t);
      s.hold!.complete();
      await _settle(t, 25);
      s.items.first['status'] = 'scheduled';
      await resume(t);
      expectPlain('m0');
    });

    _test('5.4 looking is not an action', (t) async {
      final s = UnclosedServer(many(2))..write = Write.offline;
      await _open(t, s);
      await _tap(t, _close('m0'));

      await _tap(t, _in('m0', find.byIcon(LucideIcons.ellipsisVertical)));
      await _tap(t, find.byTooltip(l.close));
      expectError('m0');

      await _more(t, 'm0', l.home_unclosed_open);
      await t.binding.handlePopRoute();
      await _settle(t, 25);
      expectError('m0');

      await _more(t, 'm0', l.appt_complete_with_price);
      expect(find.byType(PriceSheet), findsOneWidget);
      await t.binding.handlePopRoute();
      await _settle(t, 25);
      expectError('m0');

      await _more(t, 'm0', l.appt_cancel);
      await _tap(t, find.text(l.appt_cancel_back));
      expectError('m0');
    });

    _test('5.5 the price sheet sent and failed: the row is plain', (t) async {
      final s = UnclosedServer(many(2))..write = Write.offline;
      await _open(t, s);
      await _more(t, 'm0', l.appt_no_show);
      await _more(t, 'm0', l.appt_complete_with_price);
      await _tap(t,
          find.descendant(of: find.byType(PriceSheet), matching: find.byType(FilledButton)));
      await t.binding.handlePopRoute();
      await _settle(t, 25);
      expect(find.byType(PriceSheet), findsNothing);
      expectPlain('m0');
      expect(_in('m0', find.text('Dünən, 18:00')), findsOneWidget);
    });

    _test('5.6 «Təkrar» sends the price the row shows', (t) async {
      final s = UnclosedServer(many(2))..write = Write.offline;
      await _open(t, s);
      await _tap(t, _close('m0'));
      s.items.first['priceAmount'] = '35.00';
      await resume(t);
      s.write = Write.ok;
      await _tap(t, _close('m0'));
      expect(s.writes.last, {'status': 'completed', 'priceAmount': '35.00'});
    });

    _test('5.7 «Hamısı» shows it too, and it is there after coming back',
        (t) async {
      final s = UnclosedServer(many(4))..write = Write.offline;
      await _open(t, s);
      await _tap(t, _close('m0'));
      await _tap(t, find.text('Hamısı (4)'));
      expectError('m0');
      await t.binding.handlePopRoute();
      await _settle(t, 25);
      expect(find.byType(UnclosedScreen), findsNothing);
      expectError('m0');
    });

    _test('5.8 the block cannot be read again: the error stays', (t) async {
      final s = UnclosedServer(many(2))..write = Write.offline;
      await _open(t, s);
      await _tap(t, _close('m0'));
      s.failAll = true;
      await resume(t);
      expectError('m0');
    });
  });

  group('errors', () {
    for (final (width, scale) in [(320.0, 2.0), (393.0, 1.0)]) {
      _test('163-AC1 AC2: place 18, the icon of the row, $width, ${scale}x',
          (t) async {
        useTextScale(t, scale);
        final s = UnclosedServer(many(1))..write = Write.broken;
        await _open(t, s, size: Size(width, 2400), dark: false);
        await loadInter(t);
        await _tap(t, _close('m0'));
        final icon = _in('m0', find.byIcon(LucideIcons.triangleAlert));
        final row = find.ancestor(of: icon, matching: find.byType(Row)).first;
        expectIconOnFirstLine(t, icon,
            find.descendant(of: row, matching: find.byType(Text)).first,
            size: 16 * scale);
        expectNotCut(t, row);
        expect(t.takeException(), isNull);
      });
    }

    for (final (write, text) in [
      (Write.offline, 'İnternet bağlantısı yoxdur'),
      (Write.broken, 'Saxlanmadı'),
      (Write.badBody, 'Saxlanmadı'),
    ]) {
      _test('B15: $write: in the row, «Təkrar» sends the same', (t) async {
        final s = UnclosedServer(many(2))..write = write;
        await _open(t, s);
        await _tap(t, _close('m0'));
        expect(_in('m0', find.text(text)), findsOneWidget);
        expect(_in('m0', find.text('Dünən, 18:00')), findsNothing);
        expect(_in('m0', find.text('Təkrar')), findsOneWidget);
        expect(_in('m1', find.text('Tamamlandı')), findsOneWidget);
        expect(_toast, findsNothing);
        expect(find.byType(StaleNotice), findsNothing);
        s.write = Write.ok;
        await _tap(t, _close('m0'));
        expect(s.writes, [_done, _done]);
        expect(_rows(t), ['m1']);
      });
    }

    _test('B15: «Təkrar» after «Gəlmədi» is «Gəlmədi»', (t) async {
      final s = UnclosedServer(many(2))..write = Write.broken;
      await _open(t, s);
      await _more(t, 'm0', 'Gəlmədi');
      await _tap(t, _in('m0', find.text('Təkrar')));
      expect(s.writes, [
        {'status': 'no_show'},
        {'status': 'no_show'}
      ]);
    });

    _test('the error leaves with the tab', (t) async {
      await _open(t, UnclosedServer(many(2))..write = Write.broken);
      await _tap(t, _close('m0'));
      expect(find.text('Təkrar'), findsOneWidget);
      await _tap(t, find.byKey(const ValueKey('nav_tab_clients')));
      await _tap(t, find.byKey(const ValueKey('nav_tab_home')));
      expect(find.text('Təkrar'), findsNothing);
      expect(_rows(t), ['m0', 'm1']);
    });

    _test('B16: saved, the answer lost: the row leaves, «Məbləğ» is right',
        (t) async {
      final s = UnclosedServer([past('t', 22, 9), past('y', 21, 18)])
        ..write = Write.lost;
      await _open(t, s);
      await _tap(t, _close('t'));
      expect(_rows(t), ['y']);
      expect(find.text('Təkrar'), findsNothing);
      expect(_toast, findsNothing);
      expect(_sum(t), '20\u00a0₼');
    });

    for (final undo in [false, true]) {
      for (final write in [Write.lost, Write.offline]) {
        _test('TECH-182: ${undo ? '«Geri al»' : '«Tamamlandı»'}, $write, the '
            'mark «seen» of a new booking is answered before the list', (t) async {
          final s = UnclosedServer([
            ...many(2),
            past('n', 22, 15, name: 'Yeni')
              ..addAll({'source': 'online', 'unseen': true}),
          ])
            ..holdSeen = Completer();
          await _open(t, s);
          await _tap(t, find.textContaining('Yeni').hitTestable().first);
          Navigator.of(t.element(find.byType(AppointmentDetailSheet))).pop();
          await _settle(t);
          if (undo) await _tap(t, _close('m0'));
          s.write = write;
          final lists = s.holdLists = Completer();
          await _tap(t, undo ? find.text('Geri al') : _close('m0'));
          final again = s.holdLists = Completer(); // the lists after the mark
          s.holdSeen!.complete();
          await _settle(t);
          lists.complete();
          await _settle(t);
          final saved = write == Write.lost;
          if (saved) {
            expect(find.text('Təkrar'), findsNothing);
            expect(_said('İnternet bağlantısı yoxdur'), findsNothing);
          }
          s.holdLists = null;
          again.complete();
          await _settle(t);
          expect(s.items.last['unseen'], isFalse);
          expect(_rows(t), saved == undo ? ['m0', 'm1'] : ['m1']);
          expect(find.text('Təkrar'),
              saved || undo ? findsNothing : findsOneWidget);
          expect(_said('İnternet bağlantısı yoxdur'),
              undo && !saved ? findsOneWidget : findsNothing);
        });
      }
    }

    _test('B17: cancelled on another phone', (t) async {
      final s = UnclosedServer(many(2))..write = Write.cancelledElsewhere;
      await _open(t, s);
      await _tap(t, _close('m0'));
      expect(_rows(t), ['m1']);
      expect(_said('Qeydin statusu artıq dəyişib. Yeni statusa baxın'), findsOneWidget);
      expect(find.text('Geri al'), findsNothing);
    });

    _test('B18: only the block failed: an error with a retry in its place',
        (t) async {
      final s = UnclosedServer(many(2))..failUnclosed = true;
      await _open(t, s);
      expect(find.byType(TodaySummaryCard), findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(StaleNotice),
              matching: find.text('Bağlanmamış qeydləri yükləmək alınmadı')),
          findsOneWidget);
      expect(find.text('Məlumatlar köhnə ola bilər'), findsNothing);
      s.failUnclosed = false;
      await _tap(t, find.text('Yenidən cəhd et'));
      expect(find.byType(StaleNotice), findsNothing);
      expect(_rows(t), ['m0', 'm1']);
      // With rows on the screen they stay, with the notice of old data.
      s.failUnclosed = true;
      await t.drag(find.byType(CustomScrollView).first, const Offset(0, 400));
      await _settle(t, 30);
      expect(_rows(t), ['m0', 'm1']);
      expect(find.text('Məlumatlar köhnə ola bilər'), findsOneWidget);
    });

    _test('B18: all of Home failed: one error', (t) async {
      await _open(t, UnclosedServer(many(2))..failAll = true);
      expect(
          find.descendant(
              of: find.byType(HomeScreen), matching: find.byType(StateMessage)),
          findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(HomeScreen), matching: find.byType(StaleNotice)),
          findsNothing);
    });
  });

  group('TECH-175 item 8: a new day', () {
    final l = lookupAppLocalizations(const Locale('az'));
    final block = find.byType(UnclosedBlock);
    final screen = find.byType(UnclosedScreen);
    List<String> notices(WidgetTester t) => [
          for (final n in t.widgetList<StaleNotice>(find.byType(StaleNotice)))
            n.text ?? l.home_data_stale
        ];

    for (final morning in [false, true]) {
      final when = morning ? 'back in the morning' : 'midnight';

      /// The block is there in every frame but the one while the saved day is
      /// read from the phone.
      Future<void> newDayWithBlock(WidgetTester t, List<String> rows) async {
        var gone = 0;
        await _newDay(t, morning: morning, () {
          block.evaluate().isEmpty ? gone++ : expect(_rows(t), rows);
        });
        expect(gone, lessThanOrEqualTo(1));
        expect(_rows(t), rows);
      }

      testWidgets('175-AC45, AC53: $when, no network: the block stays, nothing '
          'is written to the phone', (t) => _evening(t, () async {
                final s = UnclosedServer([past('a', 23, 12), past('b', 22, 9)]);
                await _open(t, s);
                expect(_in('a', find.text('Bu gün, 12:00')), findsOneWidget);
                final saved = Map.of(s.cache.data);
                expect(saved.keys, contains('2026-12-24'));
                final writes = s.cache.writes;
                s.offline = true;
                await newDayWithBlock(t, ['a', 'b']);
                await _minute(t);
                expect(_rows(t), ['a', 'b']);
                expect(find.text('${_title}2'), findsOneWidget);
                expect(_in('a', find.text('Dünən, 12:00')), findsOneWidget);
                expect(notices(t), [l.home_data_stale]);
                expect(s.cache.writes, writes);
                expect(s.cache.data, saved);

                s.offline = false;
                await _minute(t);
                expect(_rows(t), ['a', 'b']);
                expect(notices(t), isEmpty);
              }));

      testWidgets('175-AC46: $when, a slow answer: the rows stay until it',
          (t) => _evening(t, () async {
                // The first day of the period: the next one is without it.
                final s = UnclosedServer([past('a', 23, 12), past('z', -7, 10)]);
                await _open(t, s);
                expect(_rows(t), ['a', 'z']);
                final hold = s.holdLists = Completer();
                await newDayWithBlock(t, ['a', 'z']);
                expect(notices(t), isEmpty);
                s.holdLists = null;
                hold.complete();
                await _settle(t);
                expect(_rows(t), ['a']);
                expect(find.text('${_title}1'), findsOneWidget);
              }));

      for (final offline in [true, false]) {
        for (final saved in [true, false]) {
          testWidgets('175-AC47: $when, «Hamısı», '
              '${offline ? 'no network' : 'a slow answer'}, the new day is '
              'saved: $saved: the rows stay until the answer',
              (t) => _evening(t, day: saved ? 23 : 27, () async {
                    final s = UnclosedServer(many(5));
                    await _open(t, s);
                    expect(s.cache.data.containsKey('2026-12-${saved ? 24 : 28}'),
                        saved);
                    await _tap(t, find.text(l.home_unclosed_all(5)));
                    final hold = s.holdLists = offline ? null : Completer();
                    s.offline = offline;
                    void five() {
                      expect(_rows(t), ['m0', 'm1', 'm2', 'm3', 'm4']);
                      expect(
                          find.descendant(
                              of: screen, matching: find.text('${_title}5')),
                          findsOneWidget);
                    }

                    await _newDay(t, five, morning: morning);
                    if (offline) await _minute(t);
                    five();
                    expect(notices(t), [if (offline) l.home_data_stale]);
                    s
                      ..offline = false
                      ..holdLists = null
                      ..items = many(4);
                    hold?.complete();
                    await (offline ? _minute(t) : _settle(t));
                    expect(_rows(t), ['m0', 'm1', 'm2', 'm3']);
                    expect(notices(t), isEmpty);
                  }));
        }
      }
    }

    for (final offline in [true, false]) {
      testWidgets('175-AC49: the new day is not saved, '
          '${offline ? 'no network: the error' : 'a slow answer: the skeleton'},'
          ' nothing of yesterday in «Bu gün»',
          (t) => _evening(t, day: 27, () async {
                final today = find.byType(AppointmentCard);
                final skeleton = find.byWidgetPredicate(
                    (w) => w.runtimeType.toString() == '_HomeSkeleton');
                // The first ends after midnight.
                final s = UnclosedServer(
                    [past('p', 27, 23, minute: 50), past('a', 27, 12)]);
                await _open(t, s);
                expect(today, findsOneWidget);
                expect(_rows(t), ['a']);
                final hold = s.holdLists = offline ? null : Completer();
                s.offline = offline;
                await _newDay(t, morning: false, () {
                  if (bakuToday().day == 28) expect(today, findsNothing);
                  expect(find.byType(StaleNotice), findsNothing);
                });
                expect(skeleton, findsNWidgets(offline ? 0 : 1));
                expect(find.byType(StateMessage), findsNWidgets(offline ? 1 : 0));
                expect(find.text(l.cal_retry), findsNWidgets(offline ? 1 : 0));
                s
                  ..offline = false
                  ..holdLists = null;
                hold?.complete();
                await (offline ? _minute(t) : _settle(t));
                expect(_rows(t), ['a']);
                expect(find.byType(TodaySummaryCard), findsOneWidget);
                expect(today, findsNothing);
              }));
    }

    testWidgets('175-AC50: «Hamısı», the new list is empty: the screen closes',
        (t) => _evening(t, () async {
              final s = UnclosedServer(many(5));
              await _open(t, s);
              await _tap(t, find.text(l.home_unclosed_all(5)));
              final hold = s.holdLists = Completer();
              s.items = [];
              await _newDay(t, () => expect(screen, findsOneWidget),
                  morning: false);
              hold.complete();
              await _settle(t, 25);
              expect(screen, findsNothing);
              expect(block, findsNothing);
            }));

    testWidgets('175-AC51: «Tamamlandı» in a kept row before the answer',
        (t) => _evening(t, () async {
              final s = UnclosedServer([past('a', 23, 12), past('b', 22, 9)]);
              await _open(t, s);
              final hold = s.holdLists = Completer();
              await _newDay(t, () {}, morning: false);
              await _tap(t, _close('a'));
              expect(s.writes, [_done]);
              expect(_rows(t), ['b']);
              expect(_said('Müştəri a · Tamamlandı · +20\u00a0₼'), findsOneWidget);
              hold.complete();
              await _settle(t);
              expect(_rows(t), ['b']);
            }));
  });

  group('TECH-175 item 9: the title', () {
    final block = find.byType(UnclosedBlock);
    final screen = find.byType(UnclosedScreen);
    RenderParagraph paragraph(WidgetTester t, Finder title) =>
        t.renderObject<RenderParagraph>(
            find.descendant(of: title, matching: find.byType(RichText)));

    for (final (lang, right) in [('az', 259.2), ('ru', 254.4), ('en', 275.2)]) {
      final l = lookupAppLocalizations(Locale(lang));
      for (final width in [320.0, 393.0]) {
        for (final scale in [1.0, 1.3, 2.0]) {
          _test('175-AC55, AC56: $lang, ${width.toInt()} × $scale: the number '
              'never stands alone and is whole, smaller only if it must be',
              (t) async {
            useTextScale(t, scale);
            void check(Finder where, int n) {
              final title = find.descendant(
                  of: where, matching: find.text(l.home_unclosed_title(n)));
              final what = '$n ${_lines(t, title)}';
              expect(_lines(t, title).last, matches('[^ ] · $n\$'), reason: what);
              final p = paragraph(t, title);
              expect(p.didExceedMaxLines, isFalse);
              expect(p.overflow, isNot(TextOverflow.ellipsis));
              final line = p.constraints.maxWidth;
              final part = p.getMinIntrinsicWidth(double.infinity);
              expect(part, lessThanOrEqualTo(line), reason: what);
              final style = where == block
                  ? AppTextStyles.titleSm()
                  : AppTextStyles.titleLg();
              final usual = TextPainter(
                  text: TextSpan(text: l.home_unclosed_title(n), style: style),
                  textDirection: TextDirection.ltr,
                  textScaler: TextScaler.linear(scale))
                ..layout();
              final size = style.fontSize!;
              if (usual.minIntrinsicWidth > line) {
                expect(p.textScaler.scale(size), lessThan(size * scale));
                expect(part, greaterThanOrEqualTo(line - 2), reason: what);
              } else {
                expect(p.textScaler.scale(size), size * scale, reason: what);
              }
              usual.dispose();
            }

            for (final n in [1, 5, 12, 100]) {
              await _open(t, UnclosedServer(many(n)),
                  size: Size(width, 1600), locale: Locale(lang));
              await loadInter(t);
              await _settle(t);
              check(block, n);
              if (n > 1) {
                await _tap(t, find.text(l.home_unclosed_all(n)));
                check(screen, n);
              }
              await t.pumpWidget(const SizedBox());
            }
          });
        }
      }

      _test('175-AC57: $lang, 393 × 1: the size and the place as before, read '
          'whole', (t) async {
        final semantics = t.ensureSemantics();
        await _open(t, UnclosedServer(many(5)),
            size: const Size(393, 1600), locale: Locale(lang));
        await loadInter(t);
        await _settle(t);
        final title = find.text(l.home_unclosed_title(5));
        // As on 87d1f94. The reader hears the title first in the block.
        void check(Rect rect) {
          expect(t.getRect(title), rectMoreOrLessEquals(rect, epsilon: .1));
          expect(paragraph(t, title).textScaler.scale(10), 10);
          expect(t.getSemantics(title).label,
              startsWith(l.home_unclosed_title(5)));
        }

        check(Rect.fromLTRB(85, 109, right, 132));
        expect(t.getSemantics(title).flagsCollection.isHeader, isTrue);
        await _tap(t, find.text(l.home_unclosed_all(5)));
        check(const Rect.fromLTRB(56, 14, 373, 42));
        semantics.dispose();
      });
    }
  });

  _test('B20: the filtered answer does not touch the days on the phone',
      (t) async {
    final s = UnclosedServer(
        [past('t', 22, 9), past('done', 21, 12, status: 'completed')]);
    await _open(t, s);
    // The Calendar has loaded the week: yesterday has the completed one.
    expect('${s.cache.data['2026-12-21']}', contains('"id":"done"'));
    final before = Map.of(s.cache.data);
    final asked = s.unclosedLists.length;
    await _tap(t, find.byKey(const ValueKey('nav_tab_clients')));
    await _tap(t, find.byKey(const ValueKey('nav_tab_home')));
    expect(s.unclosedLists.length, asked + 1);
    expect(s.cache.data, before);
    expect(s.cache.data.keys, isNot(contains('2026-11-30')));
  });

  for (final lang in ['az', 'ru', 'en']) {
    for (final dark in [true, false]) {
      for (final (width, scale) in [(320.0, 2.0), (393.0, 1.0)]) {
        _test('B19: $lang, dark: $dark, ${width.toInt()} × $scale', (t) async {
          final l = lookupAppLocalizations(Locale(lang));
          useTextScale(t, scale);
          Future<void> check(String what) async {
            expect(t.takeException(), isNull, reason: what);
            for (final type in [UnclosedCard, BottomSheet, SnackBar]) {
              expectNotCut(t, find.byType(type));
            }
            for (final f in [
              find.descendant(of: find.byType(UnclosedCard), matching: find.byType(FilledButton)),
              find.descendant(of: find.byType(UnclosedCard), matching: find.byType(IconButton)),
              find.descendant(of: find.byType(UnclosedCard), matching: find.byType(TextButton)),
              find.descendant(of: find.byType(BottomSheet), matching: find.byType(ListTile)),
            ]) {
              for (final e in f.evaluate()) {
                expect(e.size!.shortestSide, greaterThanOrEqualTo(44), reason: what);
              }
            }
          }

          for (final n in [1, 3, 4]) {
            final s = UnclosedServer([
              past('m0', 21, 18,
                  name: 'Gülnarə Məmmədova-Hüseynzadə', service: 'Manikür + gel-lak, dizayn', price: '1250.50'),
              ...many(n).skip(1),
            ]);
            await _open(t, s,
                size: Size(width, 852), dark: dark, locale: Locale(lang));
            await loadInter(t);
            await _settle(t);
            await check('$n rows');
            if (n == 3) {
              s.hold = Completer();
              await _tap(t, _close('m0'));
              await check('busy');
              s
                ..write = Write.broken
                ..hold!.complete()
                ..hold = null;
              await _settle(t, 25);
              expect(_in('m0', find.text(l.home_unclosed_retry)), findsOneWidget);
              await check('error');
              await _tap(t, _in('m0', find.byIcon(LucideIcons.ellipsisVertical)));
              expect(find.text(l.home_unclosed_open), findsOneWidget);
              await check('menu');
              Navigator.of(t.element(find.byType(BottomSheet))).pop();
              await _settle(t);
              s.write = Write.ok;
              await _tap(t, _close('m0'));
              expect(find.text(l.undo), findsOneWidget);
              await check('message');
              if (scale > 1) {
                // Under the text, or a word of it does not fit on a line.
                expect(t.getTopLeft(find.text(l.undo)).dy,
                    greaterThan(t.getBottomLeft(find.descendant(of: _toast, matching: find.textContaining('Gülnarə'))).dy));
              }
            }
            await t.pumpWidget(const SizedBox());
          }
        });
      }
    }
  }
}
