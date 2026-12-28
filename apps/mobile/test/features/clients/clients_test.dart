import 'package:dio/dio.dart' show DioException, RequestOptions;
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:sheasy/core/widgets/labeled_text_field.dart';
import 'package:sheasy/l10n/app_localizations.dart';
import 'package:hive/hive.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/widgets/confirm_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/features/clients/presentation/client_detail_screen.dart';
import 'package:sheasy/features/clients/presentation/client_edit_sheet.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/core/api/api_models.dart' show AuthTokensResponse, Client;
import 'package:sheasy/features/auth/presentation/sign_in_screen.dart';
import 'package:sheasy/features/settings/presentation/session_exit.dart';
import 'package:sheasy/features/clients/presentation/clients_screen.dart';

import '../../core/api/fake_backend.dart';
import '../../core/widgets/unsaved_close.dart';
import '../../core/widgets/visual_check.dart';
import '../auth/auth_harness.dart';
import '../calendar/appointments_harness.dart' show appt;

const _nb = '\u00A0';

/// Real Hive file I/O never completes under the test clock: the cache misses.
class _NoCache extends SecureCache {
  @override
  Future<Box<T>> open<T>(String name) async => throw HiveError('no cache');
  @override
  Future<void> wipe() async {}
}

Map<String, Object?> client(String id, String name,
        {String? phone = '+994559876543',
        int visits = 3,
        String? last = '2026-11-26T08:00:00Z',
        String? next,
        String total = '285.00',
        String? notes}) =>
    {
      'id': id,
      'name': name,
      'phoneNumber': phone,
      'notes': notes,
      'visitsCount': visits,
      'lastVisitAt': last,
      'nextAppointmentAt': next,
      'totalSpentAmount': total,
      'currency': 'AZN',
      'createdAt': '2026-11-01T08:00:00Z',
      'updatedAt': '2026-11-26T08:00:00Z',
    };

/// The encrypted disk cache kept in memory.
class _MemoryCache extends SecureCache {
  final data = <dynamic, Object?>{};

  /// Set → the phone is slow.
  Completer<void>? gate;
  @override
  Future<Box<T>> open<T>(String name) async {
    await gate?.future;
    return _MapBox<T>(data);
  }
}

class _MapBox<T> implements Box<T> {
  _MapBox(this._data);
  final Map<dynamic, Object?> _data;
  @override
  T? get(dynamic key, {T? defaultValue}) => _data[key] as T? ?? defaultValue;
  @override
  Future<void> putAll(Map<dynamic, T> entries) async => _data.addAll(entries);
  @override
  Future<int> clear() async {
    _data.clear();
    return 0;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// In-memory `/v1/clients*`; [takenPhone] answers `409 CLIENT_PHONE_EXISTS`.
class ClientsApi {
  ClientsApi(this.clients,
      {this.history = const [], this.takenPhone, this.fail = false, this.patchReply});

  final List<Map<String, Object?>> clients;
  final List<Map<String, Object?>> history;
  final String? takenPhone;
  bool fail;

  /// «Tarixçə» does not load: `500`, or no network when [historyOffline].
  bool historyFail = false;
  (int, Object) historyError = (500, err('INTERNAL'));
  bool historyOffline = false;

  /// Nothing connects.
  bool offline = false;

  /// Answer for the card instead of the client.
  (int, Object)? cardReply;

  /// Set → the answer for the card waits for it.
  Completer<void>? cardGate;

  /// Answers for the next DELETEs, null = no network; then the in-memory one.
  final deleteReplies = <(int, Object)?>[];

  /// Answer for every PATCH instead of the in-memory update.
  final (int, Object)? patchReply;

  late final fake = FakeBackend((o) async {
    if (offline) {
      throw DioException.connectionError(requestOptions: o, reason: 'offline');
    }
    final segs = o.uri.pathSegments; // v1, clients, {id}, appointments
    if (o.method == 'GET' && o.uri.path == '/v1/clients') {
      if (fail) return (500, err('INTERNAL'));
      final q = (o.uri.queryParameters['query'] ?? '').toLowerCase();
      final page = int.parse(o.uri.queryParameters['page'] ?? '0');
      final size = int.parse(o.uri.queryParameters['size'] ?? '20');
      final digits = q.replaceAll(RegExp(r'\D'), '');
      final all = [
        for (final c in clients)
          if ((c['name']! as String).toLowerCase().contains(q) ||
              (digits.length >= 3 && '${c['phoneNumber']}'.contains(digits)))
            c
      ];
      final from = (page * size).clamp(0, all.length).toInt();
      return (
        200,
        {
          'items': all.sublist(from, (from + size).clamp(0, all.length).toInt()),
          'page': page,
          'size': size,
          'totalItems': all.length,
        }
      );
    }
    if (segs.length >= 3 && segs[1] == 'clients') {
      if (o.method == 'GET' && segs.length == 3) {
        await cardGate?.future;
        if (cardReply != null) return cardReply!;
      }
      final c = clients.where((x) => x['id'] == segs[2]).firstOrNull;
      if (o.method == 'DELETE' && deleteReplies.isNotEmpty) {
        final reply = deleteReplies.removeAt(0);
        if (reply != null) return reply;
        throw DioException.connectionError(requestOptions: o, reason: 'offline');
      }
      if (c == null) return (404, err('NOT_FOUND'));
      if (o.method == 'DELETE') {
        clients.remove(c);
        for (final a in history) {
          a['client'] = null;
        }
        return (204, <String, Object>{});
      }
      if (o.method == 'GET' && segs.length == 4) {
        if (historyOffline) {
          throw DioException.connectionError(requestOptions: o, reason: 'offline');
        }
        if (historyFail) return historyError;
        return (200, {'items': history, 'page': 0, 'size': 100, 'totalItems': history.length});
      }
      if (o.method == 'GET') return (200, c);
      if (o.method == 'PATCH') {
        if (patchReply != null) return patchReply!;
        final b = Map<String, Object?>.from(o.data as Map);
        if (b['phoneNumber'] == takenPhone && takenPhone != null) {
          return (409, err('CLIENT_PHONE_EXISTS'));
        }
        return (200, c..addAll(b));
      }
    }
    if (o.method == 'GET' && o.uri.path == '/v1/appointments') {
      return (200, {'items': history});
    }
    return (404, err('NOT_FOUND'));
  });

  List<RequestOptions> gets(String path) =>
      [for (final r in fake.requests) if (r.method == 'GET' && r.uri.path == path) r];

  List<Object?> bodies(String method) =>
      [for (final r in fake.requests) if (r.method == method) r.data];
}

Future<void> pumpClients(WidgetTester tester, ClientsApi api) =>
    pumpAuth(tester, api.fake, home: const Scaffold(body: ClientsScreen()));

Future<void> pumpDetail(WidgetTester tester, ClientsApi api,
    {List<Uri>? launched,
    Future<bool> Function(Uri)? launch,
    String id = 'c1',
    Size size = const Size(390, 1200),
    bool dark = true}) async {
  await pumpAuth(
    tester,
    api.fake,
    dark: dark,
    size: size,
    home: ClientDetailScreen(clientId: id),
    overrides: [
      secureCacheProvider.overrideWithValue(_NoCache()),
      telLauncherProvider.overrideWithValue(launch ??
          (u) async {
            launched?.add(u);
            return true;
          }),
    ],
  );
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await settle(tester, 6);
}

bool saveEnabled(WidgetTester t) =>
    t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Saxla')).onPressed != null;

Map<String, Object?> get leyla =>
    client('c1', 'Leyla Məmmədova', notes: 'Gel-lak: açıq çalarlar');

void main() {
  testWidgets('AC1: first page of 20 loads; scrolling loads the next page',
      (tester) async {
    final api = ClientsApi([
      for (var i = 1; i <= 45; i++) client('c$i', 'Klient ${i.toString().padLeft(2, '0')}')
    ]);
    await pumpClients(tester, api);
    expect(api.gets('/v1/clients'), hasLength(1));
    expect(api.gets('/v1/clients').single.queryParameters, {'page': 0, 'size': 20});
    expect(find.text('Klient 20'), findsOneWidget);
    expect(find.text('Klient 21'), findsNothing);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -5000));
    await settle(tester, 6);
    expect([for (final r in api.gets('/v1/clients')) r.queryParameters['page']], contains(1));
    expect(find.text('Klient 21'), findsOneWidget);
    await drain(tester);
  });

  testWidgets('item: avatar initials, phone, «3 vizit · son: 26 noyabr»',
      (tester) async {
    await pumpClients(
        tester,
        ClientsApi([
          leyla,
          client('c2', 'Aysel', phone: null, visits: 0, last: null, total: '0.00'),
        ]));
    expect(find.text('LM'), findsOneWidget);
    expect(find.text('+994 55 987-65-43'), findsOneWidget);
    expect(find.text('3 vizit · son: 26 noyabr'), findsOneWidget);
    expect(find.text('Nömrə yoxdur'), findsOneWidget);
    expect(find.text('Hələ vizit yoxdur'), findsOneWidget);
    await drain(tester);
  });

  testWidgets('AC2: «ley» is sent as query=ley after 300 ms', (tester) async {
    final api = ClientsApi([leyla, client('c2', 'Aysel Hüseynova')]);
    await pumpClients(tester, api);
    await tester.enterText(find.byType(TextField), 'ley');
    await tester.pump(const Duration(milliseconds: 250));
    expect(api.gets('/v1/clients'), hasLength(1));
    await tester.pump(const Duration(milliseconds: 100));
    await settle(tester, 4);
    expect(api.gets('/v1/clients').last.queryParameters['query'], 'ley');
    expect(find.text('Leyla Məmmədova'), findsOneWidget);
    expect(find.text('Aysel Hüseynova'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump(const Duration(milliseconds: 350));
    await settle(tester, 4);
    expect(find.text('Heç nə tapılmadı'), findsOneWidget);
    await drain(tester);
  });

  testWidgets('search by phone digits: sent as typed, the match is listed',
      (tester) async {
    final api = ClientsApi(
        [leyla, client('c2', 'Aysel Hüseynova', phone: '+994500000002')]);
    await pumpClients(tester, api);
    await tester.enterText(find.byType(TextField), '98765');
    await tester.pump(const Duration(milliseconds: 350));
    await settle(tester, 4);
    expect(api.gets('/v1/clients').last.queryParameters['query'], '98765');
    expect(find.text('Leyla Məmmədova'), findsOneWidget);
    expect(find.text('Aysel Hüseynova'), findsNothing);
    await drain(tester);
  });

  testWidgets('offline list error → err_network', (tester) async {
    final fake = FakeBackend((o) async =>
        throw DioException.connectionError(requestOptions: o, reason: 'offline'));
    await pumpAuth(tester, fake, home: const Scaffold(body: ClientsScreen()));
    expect(find.text(lookupAppLocalizations(const Locale('az')).err_network),
        findsOneWidget);
    await drain(tester);
  });

  testWidgets('empty list: «Hələ müştəri yoxdur», no search field', (tester) async {
    await pumpClients(tester, ClientsApi([]));
    expect(find.text('Hələ müştəri yoxdur'), findsOneWidget);
    expect(find.text('Müştərilər qeydlərdən avtomatik əlavə olunur'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await drain(tester);
  });

  testWidgets('error: «Yenidən cəhd et» reloads', (tester) async {
    final api = ClientsApi([leyla], fail: true);
    await pumpClients(tester, api);
    expect(find.text('Yüklənmədi'), findsOneWidget);
    api.fail = false;
    await tapText(tester, 'Yenidən cəhd et');
    expect(find.text('Leyla Məmmədova'), findsOneWidget);
    await drain(tester);
  });

  for (final offline in [false, true]) {
    testWidgets('TECH-84 E-1, E-2: history fails (offline: $offline) → message, retry',
        (tester) async {
      final api = ClientsApi([leyla], history: [
        appt(id: 'h1', startsAt: '2026-12-01T08:00:00Z', endsAt: '2026-12-01T08:30:00Z',
            clientName: 'Leyla Məmmədova', serviceName: 'Pedikür'),
      ])
        ..historyFail = !offline
        ..historyOffline = offline;
      await pumpDetail(tester, api);
      final l = lookupAppLocalizations(const Locale('az'));
      expect(find.text(l.client_history), findsOneWidget);
      expect(find.text(offline ? l.err_network : l.cal_error_title), findsOneWidget);
      api
        ..historyFail = false
        ..historyOffline = false;
      await tapText(tester, l.retry);
      expect(find.textContaining('Pedikür'), findsOneWidget);
      expect(find.text(l.retry), findsNothing);
      await drain(tester);
    });
  }

  testWidgets('TECH-84 E-1: a known error has its own text, as in the list',
      (tester) async {
    final api = ClientsApi([leyla])..historyFail = true;
    api.historyError = (429, err('RATE_LIMITED'));
    await pumpDetail(tester, api);
    expect(find.text('Çox sayda sorğu. Bir az gözləyin'), findsOneWidget);
    await drain(tester);
  });

  testWidgets('TECH-84 E-1: the error fits 320×568 with text ×2', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final semantics = tester.ensureSemantics();
    await pumpDetail(tester, ClientsApi([leyla])..historyFail = true,
        size: const Size(320, 568));
    final l = lookupAppLocalizations(const Locale('az'));
    await tester.ensureVisible(find.text(l.retry));
    await settle(tester, 4);
    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel(l.cal_error_title), findsOneWidget);
    expect(tester.getSemantics(find.text(l.retry)),
        containsSemantics(label: l.retry, isButton: true, hasTapAction: true));
    semantics.dispose();
    await drain(tester);
  });

  testWidgets('TECH-84 E-3: empty history → no section', (tester) async {
    await pumpDetail(tester, ClientsApi([leyla]));
    expect(find.text('Tarixçə'), findsNothing);
    await drain(tester);
  });

  testWidgets('detail: stats, notes as plain text, history newest first',
      (tester) async {
    final h = [
      appt(id: 'h1', startsAt: '2026-12-01T08:00:00Z', endsAt: '2026-12-01T08:30:00Z',
          clientName: 'Leyla Məmmədova', status: 'scheduled', priceAmount: '30.00'),
      appt(id: 'h2', startsAt: '2026-11-26T12:00:00Z', endsAt: '2026-11-26T13:00:00Z',
          clientName: 'Leyla Məmmədova', status: 'completed', serviceName: 'Pedikür',
          priceAmount: '45.50'),
    ];
    await pumpDetail(
        tester,
        ClientsApi([
          client('c1', 'Leyla Məmmədova', notes: '**bold** <b>x</b>', next: '2026-12-01T08:00:00Z')
        ], history: h));
    expect(find.text('3'), findsOneWidget);
    expect(find.text('285$_nb₼'), findsOneWidget);
    expect(find.text('1 dekabr, 12:00'), findsNWidgets(2)); // next tile + history row
    expect(find.text('**bold** <b>x</b>'), findsOneWidget);
    expect(find.text('Manikür · 30$_nb₼'), findsOneWidget);
    expect(find.text('Pedikür · 45,50$_nb₼'), findsOneWidget);
    expect(find.text('26 noyabr, 16:00'), findsOneWidget);
    await drain(tester);
  });

  testWidgets('AC3: «Zəng et» opens the dialer with the number', (tester) async {
    final launched = <Uri>[];
    await pumpDetail(tester, ClientsApi([leyla]), launched: launched);
    await tapText(tester, 'Zəng et');
    expect(launched.single.toString(), 'tel:+994559876543');
    await drain(tester);
  });

  testWidgets('no phone: «Nömrə əlavə et» replaces the call button', (tester) async {
    await pumpDetail(tester, ClientsApi([client('c1', 'Aysel', phone: null)]));
    expect(find.text('Zəng et'), findsNothing);
    await tapText(tester, 'Nömrə əlavə et');
    expect(find.text('Müştərini redaktə et'), findsOneWidget);
    await drain(tester);
  });

  testWidgets('TECH-80: after an edit the appointments are requested again; '
      'Home and the appointment sheet show the new name and phone',
      (tester) async {
    final a = appt(
        id: 'a1',
        startsAt: '2026-06-05T10:00:00Z',
        endsAt: '2026-06-05T11:00:00Z',
        clientName: 'Aysel',
        phone: '+994559876543');
    (a['client']! as Map)['id'] = 'c1';
    final api = ClientsApi([client('c1', 'Aysel')], history: [a]);
    await pumpAuth(tester, api.fake,
        size: const Size(390, 1200),
        home: Scaffold(body: HomeScreen(clock: DateTime.utc(2026, 6, 5, 9))),
        overrides: [secureCacheProvider.overrideWithValue(_NoCache())]);
    expect(find.text('Aysel'), findsOneWidget);
    final before = api.gets('/v1/appointments').length;

    unawaited(showClientEditSheet(tester.element(find.byType(HomeScreen)),
        Client.fromJson(client('c1', 'Aysel')), onGone: () async {}));
    await settle(tester, 6);
    await tester.enterText(find.byType(TextField).at(0), 'Aysel Hüseynova');
    await tester.enterText(find.byType(TextField).at(1), '50 222-14-09');
    await settle(tester, 2);
    // What the server now answers for the appointment.
    a['client'] = {
      'id': 'c1',
      'name': 'Aysel Hüseynova',
      'phoneNumber': '+994502221409',
    };
    await tapText(tester, 'Saxla');

    expect(api.gets('/v1/appointments').length, greaterThan(before));
    expect(find.text('Aysel Hüseynova'), findsOneWidget);
    await tapText(tester, 'Aysel Hüseynova');
    expect(find.text('+994 50 222-14-09'), findsOneWidget);
    await drain(tester);
  });

  testWidgets('AC4: a phone used by another client → err_client_phone_exists',
      (tester) async {
    final api = ClientsApi([leyla], takenPhone: '+994502221409');
    await pumpDetail(tester, api);
    await tester.tap(find.byTooltip('Redaktə et'));
    await settle(tester, 6);
    await tester.enterText(find.byType(TextField).at(1), '50 222-14-09');
    await settle(tester, 2);
    await tapText(tester, 'Saxla');
    expect(find.text('Bu nömrə ilə başqa müştəri var'), findsOneWidget);
    expect(saveEnabled(tester), isFalse);
    expect(api.bodies('PATCH'), [
      {'phoneNumber': '+994502221409'}
    ]);
    await drain(tester);
  });

  group('TECH-75: the number is checked before the save', () {
    const taken = 'Bu nömrə ilə başqa müştəri var: Aysel';
    final phone = find.byType(TextField).at(1);
    Map<String, Object?> aysel() => client('c9', 'Aysel', phone: '+994501234567');

    Future<ClientsApi> open(WidgetTester tester, [ClientsApi? api]) async {
      final a = api ?? ClientsApi([leyla, aysel()]);
      await pumpDetail(tester, a);
      await tester.tap(find.byTooltip('Redaktə et'));
      await settle(tester, 6);
      return a;
    }

    int asked(ClientsApi a) => a.fake.count('/v1/clients');

    testWidgets('AC30: taken → the name, «Saxla» off, no choice', (tester) async {
      final api = await open(tester);
      await tester.enterText(phone, '501234567');
      await tester.pump();
      expect(saveEnabled(tester), isTrue);
      await settle(tester, 6);
      expect(find.text(taken), findsOneWidget);
      expect(saveEnabled(tester), isFalse);
      expect(find.text('Bu müştərini seç'), findsNothing);
      expect(asked(api), 1);
      await tester.enterText(phone, '50 123-45-6');
      await tester.pump();
      expect(find.text(taken), findsNothing);
      await drain(tester);
    });

    testWidgets('AC31: her own number, erased and typed again', (tester) async {
      final api = await open(tester);
      await tester.enterText(phone, '');
      await tester.enterText(phone, '559876543');
      await tester.enterText(find.byType(TextField).first, 'Leyla M.');
      await settle(tester, 6);
      expect(asked(api), 0);
      expect(find.textContaining('başqa müştəri'), findsNothing);
      await tapText(tester, 'Saxla');
      expect(api.bodies('PATCH'), [
        {'name': 'Leyla M.'}
      ]);
      await drain(tester);
    });

    for (final isTaken in [true, false]) {
      testWidgets('rule 28: «Saxla» in the pause waits for one check; '
          'taken: $isTaken', (tester) async {
        final api = await open(
            tester, ClientsApi([leyla, if (isTaken) aysel()]));
        await tester.enterText(phone, '501234567');
        await tester.pump();
        await tester.tap(find.text('Saxla'));
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        await settle(tester, 6);
        expect(asked(api), greaterThanOrEqualTo(1));
        expect(api.bodies('PATCH'), hasLength(isTaken ? 0 : 1));
        expect(find.text(taken), isTaken ? findsOneWidget : findsNothing);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        await drain(tester);
      });
    }

    testWidgets('AC32: the check failed, 409 → without a name', (tester) async {
      final api = await open(
          tester, ClientsApi([leyla], takenPhone: '+994501234567', fail: true));
      await tester.enterText(phone, '501234567');
      await settle(tester, 6);
      expect(asked(api), 1);
      expect(saveEnabled(tester), isTrue);
      await tapText(tester, 'Saxla');
      expect(find.text('Bu nömrə ilə başqa müştəri var'), findsOneWidget);
      await drain(tester);
    });
  });

  testWidgets('edit sends only changed fields; empty phone → null; short name blocks',
      (tester) async {
    final api = ClientsApi([leyla]);
    await pumpDetail(tester, api);
    await tester.tap(find.byTooltip('Redaktə et'));
    await settle(tester, 6);
    await tester.enterText(find.byType(TextField).at(0), 'L');
    await settle(tester, 2);
    expect(saveEnabled(tester), isFalse);
    expect(find.text('Ad 2–60 simvoldan ibarət olmalıdır'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'Leyla M.');
    await tester.enterText(find.byType(TextField).at(1), '');
    await settle(tester, 2);
    expect(find.text('Ad 2–60 simvoldan ibarət olmalıdır'), findsNothing);
    await tapText(tester, 'Saxla');
    expect(api.bodies('PATCH'), [
      {'name': 'Leyla M.', 'phoneNumber': null}
    ]);
    expect(find.text('Müştərini redaktə et'), findsNothing);
    await drain(tester);
  });

  testWidgets('client name: digits, brackets and emoji are allowed (Tural, 22.12)',
      (tester) async {
    final api = ClientsApi([leyla]);
    await pumpDetail(tester, api);
    await tester.tap(find.byTooltip('Redaktə et'));
    await settle(tester, 6);
    await tester.enterText(find.byType(TextField).at(0), 'Leyla (salon) 2 🌸');
    await settle(tester, 2);
    expect(find.text('Ad 2–60 simvoldan ibarət olmalıdır'), findsNothing);
    await tapText(tester, 'Saxla');
    expect(api.bodies('PATCH'), [
      {'name': 'Leyla (salon) 2 🌸'}
    ]);
    await drain(tester);
  });

  testWidgets('VALIDATION_ERROR on name → the text under the name, no generic error',
      (tester) async {
    final api = ClientsApi([leyla],
        patchReply: (
          400,
          {
            ...err('VALIDATION_ERROR'),
            'details': {
              'fields': [
                {'field': 'name', 'code': 'format'}
              ]
            }
          }
        ));
    await pumpDetail(tester, api);
    await tester.tap(find.byTooltip('Redaktə et'));
    await settle(tester, 6);
    await tester.enterText(find.byType(TextField).at(0), 'Leyla\u200b M.');
    await settle(tester, 2);
    await tapText(tester, 'Saxla');
    expect(find.text('Adda görünməyən simvol var. Silib yenidən yazın'), findsOneWidget);
    expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsNothing);
    await drain(tester);
  });

  testWidgets('rule 3: a history row opens the appointment detail', (tester) async {
    final h = [
      appt(id: 'h1', startsAt: '2026-11-26T08:00:00Z', endsAt: '2026-11-26T08:45:00Z',
          clientName: 'Leyla Məmmədova', status: 'completed'),
    ];
    await pumpDetail(tester, ClientsApi([leyla], history: h));
    await tapText(tester, 'Manikür · 30$_nb₼');
    expect(find.byType(AppointmentDetailSheet), findsOneWidget);
    await drain(tester);
  });

  for (final lost in [false, true]) {
    testWidgets('TECH-175: a card from the history, '
        '${lost ? 'AC44: saved, the answer lost: the client is read again' : 'AC32: closed, then 500: the message'}',
        (tester) async {
      final l = lookupAppLocalizations(const Locale('az'));
      final api = ClientsApi([leyla], history: [
        appt(id: 'h1', startsAt: '2026-11-26T08:00:00Z', endsAt: '2026-11-26T08:45:00Z',
            clientName: 'Leyla Məmmədova'),
      ]);
      await pumpDetail(tester, api);
      await tapText(tester, 'Manikür · 30$_nb₼');
      final hold = api.fake.write = Completer();
      await tester.tap(find.descendant(
          of: find.byType(AppointmentDetailSheet),
          matching: find.text(l.appt_no_show)));
      await settle(tester, 3);
      final read = api.gets('/v1/clients/c1').length;
      if (!lost) {
        Navigator.of(tester.element(find.byType(AppointmentDetailSheet))).pop();
        await settle(tester, 6);
        expect(find.byType(AppointmentDetailSheet), findsNothing);
      } else {
        api.history.first['status'] = 'no_show';
      }
      hold.complete((500, err('INTERNAL')));
      await settle(tester, 6);
      expect(
          find.descendant(
              of: find.byType(SnackBar), matching: find.text(l.error_generic)),
          lost ? findsNothing : findsOneWidget);
      if (lost) {
        expect(find.text(l.error_generic), findsNothing);
        expect(find.text(l.appt_back_to_scheduled), findsOneWidget);
        expect(api.gets('/v1/clients/c1').length, greaterThan(read));
      }
      expect(tester.takeException(), isNull);
      await drain(tester);
    });
  }

  testWidgets('AC5: bottom nav shows «Müştərilər» as the 4th item', (tester) async {
    // Calendar and Home read the encrypted cache: give Hive a real folder.
    Hive.init(Directory.systemTemp.createTempSync('sheasy_hive').path);
    addTearDown(Hive.close);
    await pumpAuth(tester, ClientsApi([leyla]).fake,
        home: const MainShell(), size: const Size(390, 844));
    final x = [
      for (final k in ['home', 'calendar', 'clients', 'settings'])
        tester.getCenter(find.byKey(ValueKey('nav_tab_$k'))).dx
    ];
    expect(x, orderedEquals([...x]..sort()));
    await tester.tap(find.byKey(const ValueKey('nav_tab_clients')));
    await settle(tester, 6);
    expect(find.descendant(of: find.byKey(const ValueKey('nav_tab_clients')),
        matching: find.text('Müştərilər')), findsOneWidget);
    await drain(tester);
  });

  group('criterion 5: «Müştərini redaktə et» asks before losing changes', () {
    Future<void> openEditor(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Redaktə et'));
      await settle(tester, 6);
      expect(find.text('Müştərini redaktə et'), findsOneWidget);
    }

    for (final (how, close) in sheetCloseWays) {
      testWidgets('changed + $how → the dialog; «Geri» keeps the input, '
          '«Saxlama» closes', (tester) async {
        final api = ClientsApi([leyla]);
        await pumpDetail(tester, api);
        await openEditor(tester);
        await tester.enterText(find.byType(TextField).at(0), 'Leyla M.');
        await settle(tester, 2);
        await close(tester);
        await settle(tester, 6);
        expect(find.text('Dəyişikliklər saxlanılmasın?'), findsOneWidget);
        await tapText(tester, 'Geri');
        expect(find.text('Leyla M.'), findsOneWidget);

        await close(tester);
        await settle(tester, 6);
        await tapText(tester, 'Saxlama');
        expect(find.text('Müştərini redaktə et'), findsNothing);
        expect(api.bodies('PATCH'), isEmpty);
        await drain(tester);
      });
    }

    testWidgets('changed + a swipe down → stays open with the input',
        (tester) async {
      await pumpDetail(tester, ClientsApi([leyla]));
      await openEditor(tester);
      await tester.enterText(find.byType(TextField).at(0), 'Leyla M.');
      await settle(tester, 2);
      await swipeDown(tester, find.text('Müştərini redaktə et'));
      await settle(tester, 6);
      expect(find.text('Leyla M.'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('unchanged: ✕, a tap outside and Back close at once',
        (tester) async {
      await pumpDetail(tester, ClientsApi([leyla]));
      for (final (how, close) in sheetCloseWays) {
        await openEditor(tester);
        await close(tester);
        await settle(tester, 6);
        expect(find.text('Dəyişikliklər saxlanılmasın?'), findsNothing,
            reason: how);
        expect(find.text('Müştərini redaktə et'), findsNothing, reason: how);
      }
      await drain(tester);
    });
  });

  testWidgets('M-1: no note → «Şərh» / «Şərh yoxdur»; the form field is «Şərh»',
      (tester) async {
    await pumpDetail(tester, ClientsApi([client('c1', 'Aysel')]));
    expect(find.text('Şərh'), findsOneWidget);
    expect(find.text('Şərh yoxdur'), findsOneWidget);
    await tester.tap(find.byTooltip('Redaktə et'));
    await settle(tester, 6);
    expect(find.byWidgetPredicate(
        (w) => w is LabeledTextField && w.label == 'Şərh'), findsOneWidget);
    await drain(tester);
  });

  group('CLIENT-02', () {
    final l = lookupAppLocalizations(const Locale('az'));
    final dialog = find.byType(ConfirmDialog);
    final sil = find.descendant(of: dialog, matching: find.text('Sil'));
    // `TextButton.icon` is a subclass.
    Finder deleteButton(String text) => find.ancestor(
        of: find.text(text), matching: find.byWidgetPredicate((w) => w is TextButton));
    List<RequestOptions> deletes(ClientsApi api) =>
        [for (final r in api.fake.requests) if (r.method == 'DELETE') r];

    Future<void> ask(WidgetTester tester) async {
      await tester.ensureVisible(find.text('Müştərini sil'));
      await tapText(tester, 'Müştərini sil');
      expect(dialog, findsOneWidget);
    }

    /// The list with Leyla and Aysel, Leyla's card open over it.
    Future<void> openFromList(WidgetTester tester, ClientsApi api,
        {SecureCache? cache,
        String? search,
        List<Override> overrides = const []}) async {
      await pumpAuth(tester, api.fake,
          size: const Size(390, 1200),
          home: const Scaffold(body: ClientsScreen()),
          overrides: [
            secureCacheProvider.overrideWithValue(cache ?? _NoCache()),
            ...overrides,
          ]);
      if (search != null) {
        await tester.enterText(find.byType(TextField), search);
        await settle(tester, 6);
      }
      await tapText(tester, 'Leyla Məmmədova');
      expect(find.byType(ClientDetailScreen), findsOneWidget);
    }

    ClientsApi two() => ClientsApi([leyla, client('c2', 'Aysel Hüseynova')]);

    testWidgets('M1: the button is under the notes and under the history',
        (tester) async {
      final semantics = tester.ensureSemantics();
      for (final history in [
        <Map<String, Object?>>[],
        [
          appt(id: 'h1', startsAt: '2026-11-26T08:00:00Z',
              endsAt: '2026-11-26T08:45:00Z', status: 'completed')
        ],
      ]) {
        await pumpDetail(tester, ClientsApi([leyla], history: history));
        final button = deleteButton('Müştərini sil');
        final box = tester.getRect(button);
        expect(box.height, greaterThanOrEqualTo(44));
        expect(box.left, 20);
        final above = history.isEmpty
            ? 'Gel-lak: açıq çalarlar'
            : 'Manikür · 30$_nb₼';
        expect(box.top, greaterThan(tester.getRect(find.text(above)).bottom));
        expect(
            tester.getSemantics(button),
            matchesSemantics(
                label: 'Müştərini sil',
                isButton: true,
                isFocusable: true,
                hasEnabledState: true,
                isEnabled: true,
                hasTapAction: true,
                hasFocusAction: true));
        await drain(tester);
      }
      semantics.dispose();
    });

    testWidgets('M1: a failed history leaves the button', (tester) async {
      await pumpDetail(tester, ClientsApi([leyla])..historyFail = true);
      expect(find.text('Müştərini sil'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('M1: no button while the card loads and when it failed',
        (tester) async {
      final gate = Completer<void>();
      await pumpAuth(tester, FakeBackend((o) async {
        await gate.future;
        return (500, err('INTERNAL'));
      }), home: const ClientDetailScreen(clientId: 'c1'));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Müştərini sil'), findsNothing);
      gate.complete();
      await settle(tester, 4);
      expect(find.text(l.retry), findsOneWidget);
      expect(find.text('Müştərini sil'), findsNothing);
      await drain(tester);
    });

    testWidgets('M2: the question; «Geri», a tap outside and Back send nothing',
        (tester) async {
      final api = ClientsApi([leyla]);
      await pumpDetail(tester, api);
      for (final close in <Future<void> Function()>[
        () => tester.tap(find.text('Geri')),
        () => tester.tapAt(const Offset(5, 5)),
        () => tester.binding.handlePopRoute(),
      ]) {
        await ask(tester);
        expect(find.text('Müştəri silinsin?'), findsOneWidget);
        expect(find.text(l.client_delete_body), findsOneWidget);
        expectConfirmDialog(tester);
        await close();
        await settle(tester, 6);
        expect(dialog, findsNothing);
        expect(find.text('Leyla Məmmədova'), findsOneWidget);
      }
      expect(deletes(api), isEmpty);
      await drain(tester);
    });

    testWidgets('two quick taps on «Müştərini sil» ask once', (tester) async {
      await pumpDetail(tester, ClientsApi([leyla]));
      await tester.tap(find.text('Müştərini sil'));
      await tester.tap(find.text('Müştərini sil'), warnIfMissed: false);
      await settle(tester, 6);
      expect(dialog, findsOneWidget);
      await drain(tester);
    });

    testWidgets('M3: two taps in one frame → one DELETE without a body; '
        'nothing closes the dialog before the answer', (tester) async {
      final api = two();
      await openFromList(tester, api);
      await ask(tester);
      api.fake.write = Completer();
      await tester.tap(sil);
      await tester.tap(sil);
      await settle(tester, 4);
      expect(deletes(api).single.path, '/v1/clients/c1');
      expect(deletes(api).single.data, isNull);
      expect(
          find.descendant(
              of: dialog, matching: find.byType(CircularProgressIndicator)),
          findsOneWidget);
      expect(
          tester
              .widget<FilledButton>(find.widgetWithText(FilledButton, 'Geri'))
              .onPressed,
          isNull);
      await tester.binding.handlePopRoute();
      await tester.tapAt(const Offset(5, 5));
      await settle(tester, 6);
      expect(dialog, findsOneWidget);
      api.fake.write!.complete(null);
      await settle(tester, 8);
      expect(dialog, findsNothing);
      expect(deletes(api), hasLength(1));
      await drain(tester);
    });

    for (final (how, reply) in [
      ('M4: 204', null),
      ('M5: 404', (404, err('NOT_FOUND'))),
    ]) {
      testWidgets('$how → the list without the client, the search is kept',
          (tester) async {
        final api = two();
        await openFromList(tester, api, search: 'e');
        if (reply != null) {
          api.deleteReplies.add(reply);
          api.clients.removeAt(0); // deleted on another phone
        }
        await ask(tester);
        final before = api.fake.requests.length;
        await tester.tap(sil);
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          expect(find.text(l.error_generic), findsNothing);
          expect(find.text(l.cal_error_title), findsNothing);
        }
        expect(dialog, findsNothing);
        expect(find.byType(ClientDetailScreen), findsNothing);
        expect(find.text('Leyla Məmmədova'), findsNothing);
        expect(find.text('Aysel Hüseynova'), findsOneWidget);
        expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'e');
        final after = api.fake.requests.sublist(before);
        expect([for (final r in after) '${r.method} ${r.path}'],
            isNot(contains('GET /v1/clients/c1')));
        expect(after.last.uri.queryParameters['query'], 'e');
        await drain(tester);
      });
    }

    testWidgets('the client leaves the list before the reload answers',
        (tester) async {
      final api = two();
      final gate = Completer<void>();
      var held = false;
      final fake = FakeBackend((o) async {
        if (held && o.method == 'GET') await gate.future;
        return api.fake.handler(o);
      });
      await pumpAuth(tester, fake,
          size: const Size(390, 1200),
          home: const Scaffold(body: ClientsScreen()),
          overrides: [secureCacheProvider.overrideWithValue(_NoCache())]);
      await tapText(tester, 'Leyla Məmmədova');
      await ask(tester);
      held = true;
      await tester.tap(sil);
      await settle(tester, 8);
      expect(find.byType(ClientDetailScreen), findsNothing);
      expect(find.text('Leyla Məmmədova'), findsNothing);
      expect(find.text('Aysel Hüseynova'), findsOneWidget);
      gate.complete();
      await drain(tester);
    });

    testWidgets('M6: a future appointment → why, the card reloads, then it works',
        (tester) async {
      final api = two();
      await openFromList(tester, api);
      expect(find.text('—'), findsOneWidget);
      await ask(tester);
      // Booked meanwhile on another phone.
      api.clients.first['nextAppointmentAt'] = '2026-12-31T08:00:00Z';
      api.deleteReplies.add((409, err('CLIENT_HAS_APPOINTMENTS')));
      final cards = api.gets('/v1/clients/c1').length;
      await tester.tap(sil);
      await settle(tester, 6);
      expect(
          find.descendant(
              of: dialog, matching: find.text(l.err_client_has_appointments)),
          findsOneWidget);
      expect(api.gets('/v1/clients/c1').length, cards + 1);
      expect(find.text('31 dekabr, 12:00'), findsOneWidget);
      await tester.tap(sil);
      await settle(tester, 8);
      expect(dialog, findsNothing);
      expect(find.byType(ClientDetailScreen), findsNothing);
      await drain(tester);
    });

    testWidgets('M6: the reload of the card fails after 409: the next «Sil» '
        'still closes both', (tester) async {
      final api = two();
      await openFromList(tester, api);
      await ask(tester);
      api.deleteReplies.addAll([
        (409, err('CLIENT_HAS_APPOINTMENTS')),
        (404, err('NOT_FOUND')),
      ]);
      api.cardReply = (500, err('INTERNAL'));
      await tester.tap(sil);
      await settle(tester, 6);
      await tester.tap(sil);
      await settle(tester, 8);
      expect(dialog, findsNothing);
      expect(find.byType(ClientDetailScreen), findsNothing);
      await drain(tester);
    });

    for (final (name, reply, text) in [
      ('no network', null, l.err_network),
      ('429', (429, err('RATE_LIMITED')), l.err_rate_limited),
      ('500', (500, err('INTERNAL')), l.error_generic),
      // Not our server: a proxy answers 404 without a code.
      ('404 of a proxy', (404, 'x'), l.error_generic),
    ]) {
      testWidgets('M6, M7: $name → its text in the dialog, the cache stays; '
          'the repeat gets 404 and is a success', (tester) async {
        final cache = _MemoryCache()..data['2026-01-05'] = '["Leyla"]';
        final api = two()..deleteReplies.addAll([reply, (404, err('NOT_FOUND'))]);
        await openFromList(tester, api, cache: cache);
        await ask(tester);
        await tester.tap(sil);
        await settle(tester, 6);
        expect(find.descendant(of: dialog, matching: find.text(text)), findsOneWidget);
        expect(cache.data, isNotEmpty);
        // The first request was done, only its answer got lost.
        api.clients.removeAt(0);
        await tester.tap(sil);
        await settle(tester, 8);
        expect(deletes(api), hasLength(2));
        expect(dialog, findsNothing);
        expect(find.byType(ClientDetailScreen), findsNothing);
        expect(find.text('Leyla Məmmədova'), findsNothing);
        expect(cache.data, isEmpty);
        await drain(tester);
      });
    }

    testWidgets('no network, then «Geri»: the client is still there', (tester) async {
      final api = two()..deleteReplies.add(null);
      await openFromList(tester, api);
      await ask(tester);
      await tester.tap(sil);
      await settle(tester, 6);
      await tapText(tester, 'Geri');
      expect(find.byType(ClientDetailScreen), findsOneWidget);
      await tester.tap(find.byTooltip(l.a11y_back));
      await settle(tester, 6);
      expect(find.text('Leyla Məmmədova'), findsOneWidget);
      expect(deletes(api), hasLength(1));
      await drain(tester);
    });

    testWidgets('a phone cache that cannot be cleared does not stop it',
        (tester) async {
      final api = two();
      await openFromList(tester, api, cache: _NoCache());
      await ask(tester);
      await tester.tap(sil);
      await settle(tester, 8);
      expect(find.byType(ClientDetailScreen), findsNothing);
      await drain(tester);
    });

    testWidgets('Home under the card reloads and shows «Silinmiş müştəri»',
        (tester) async {
      final a = appt(
          id: 'a1',
          startsAt: '2026-06-05T07:00:00Z',
          endsAt: '2026-06-05T08:00:00Z',
          clientName: 'Leyla Məmmədova');
      final cache = _MemoryCache();
      final api = ClientsApi([leyla], history: [a]);
      await pumpAuth(tester, api.fake,
          size: const Size(390, 1200),
          home: Scaffold(body: HomeScreen(clock: DateTime.utc(2026, 6, 5, 9))),
          overrides: [secureCacheProvider.overrideWithValue(cache)]);
      expect(find.text('Leyla Məmmədova'), findsOneWidget);
      expect(cache.data.values.join(), contains('Leyla'));
      unawaited(Navigator.of(tester.element(find.byType(HomeScreen))).push(
          MaterialPageRoute<void>(
              builder: (_) => const ClientDetailScreen(clientId: 'c1'))));
      await settle(tester, 6);
      await ask(tester);
      await tester.tap(sil);
      await settle(tester, 8);
      expect(find.text('Leyla Məmmədova'), findsNothing);
      expect(find.text('Silinmiş müştəri'), findsOneWidget);
      expect(cache.data.values.join(), isNot(contains('Leyla')));
      expect(cache.data.values.join(), isNot(contains('+994')));
      await drain(tester);
    });

    group('TECH-96: the client is already deleted', () {
      final message = find.text(l.client_already_deleted);
      final card = find.byType(ClientDetailScreen);
      final name = find.text('Leyla Məmmədova');
      _MemoryCache leylaCache() => _MemoryCache()..data['2026-01-05'] = '["Leyla"]';

      /// As the app: every answer sets [offlineProvider].
      List<Override> network(ClientsApi api) => [
            apiClientProvider.overrideWith((ref) => buildApiDio(
                  store: ref.watch(sessionStoreProvider),
                  onSessionExpired: () async {},
                  onOffline: (v) => ref.read(offlineProvider.notifier).state = v,
                  adapter: api.fake,
                  debug: false,
                )),
          ];
      List<RequestOptions> cards(ClientsApi api) => api.gets('/v1/clients/c1');

      void expectGone(_MemoryCache cache) {
        expect(card, findsNothing);
        expect(dialog, findsNothing);
        expect(find.byType(ClientEditSheet), findsNothing);
        expect(find.byType(ClientsScreen), findsOneWidget);
        expect(name, findsNothing);
        expect(find.text('Aysel Hüseynova'), findsOneWidget);
        expect(message, findsOneWidget);
        expect(cache.data.values.join(), isNot(contains('Leyla')));
      }

      void expectUntouched(_MemoryCache cache) {
        expect(card, findsOneWidget);
        expect(message, findsNothing);
        expect(cache.data['2026-01-05'], '["Leyla"]');
      }

      Future<void> expectInList(WidgetTester tester) async {
        await tester.tap(find.byTooltip(l.a11y_back));
        await settle(tester, 6);
        expect(name, findsOneWidget);
      }

      /// «Sil» fails with [reply] (null = the answer got lost), «Geri».
      Future<void> failDelete(WidgetTester tester, ClientsApi api,
          (int, Object)? reply) async {
        api.deleteReplies.add(reply);
        await ask(tester);
        await tester.tap(sil);
        await settle(tester, 6);
        await tester.tap(find.text('Geri'));
      }

      testWidgets('AC1: the answer to «Sil» got lost, «Geri» → gone, on Home and '
          'in the Calendar too', (tester) async {
        initBakuTime();
        final day = bakuToday();
        final a = appt(
            id: 'a1',
            startsAt: bakuToUtcIso(day, 1380),
            endsAt: bakuToUtcIso(day, 1410),
            clientName: 'Leyla Məmmədova');
        final cache = _MemoryCache();
        final api = ClientsApi([leyla, client('c2', 'Aysel Hüseynova')], history: [a]);
        await pumpAuth(tester, api.fake,
            size: const Size(390, 1400),
            home: const MainShell(),
            overrides: [
              secureCacheProvider.overrideWithValue(cache),
              ...network(api),
            ]);
        Finder on(Type screen, String text) => find.descendant(
            of: find.byType(screen, skipOffstage: false),
            matching: find.text(text, skipOffstage: false));
        for (final screen in [HomeScreen, CalendarScreen]) {
          expect(on(screen, 'Leyla Məmmədova'), findsWidgets);
        }
        expect(cache.data.values.join(), contains('Leyla'));
        await tester.tap(find.byKey(const ValueKey('nav_tab_clients')));
        await settle(tester, 6);
        await tester.tap(name.hitTestable());
        await settle(tester, 6);
        final before = cards(api).length;
        api.clients.removeAt(0);
        a['client'] = null;
        await failDelete(tester, api, null);
        await settle(tester, 8);
        expectGone(cache);
        expect(cards(api).length, before + 1);
        for (final screen in [HomeScreen, CalendarScreen]) {
          expect(on(screen, 'Leyla Məmmədova'), findsNothing);
          expect(on(screen, 'Silinmiş müştəri'), findsWidgets);
        }
        await drain(tester);
      });

      testWidgets('AC2: still no network → nothing changes; back → gone',
          (tester) async {
        final cache = leylaCache();
        final api = two();
        await openFromList(tester, api, cache: cache, overrides: network(api));
        api.offline = true;
        await failDelete(tester, api, null);
        await settle(tester, 6);
        expectUntouched(cache);
        expect(name, findsOneWidget);
        expect(find.text(l.retry), findsNothing);
        final before = cards(api).length;
        api
          ..offline = false
          ..clients.removeAt(0);
        // As the check of MainShell every 10 s: any answer.
        ProviderScope.containerOf(tester.element(card))
            .read(apiClientProvider)
            .get<Object>('/v1/clients')
            .ignore();
        await settle(tester, 8);
        expectGone(cache);
        expect(cards(api).length, before + 1);
        await drain(tester);
      });

      for (final historyOnly in [false, true]) {
        testWidgets('AC3: deleted on another phone, a tap on the row → gone, '
            'no error on the way (history only: $historyOnly)', (tester) async {
          final cache = leylaCache();
          final api = two();
          await pumpAuth(tester, api.fake,
              size: const Size(390, 1200),
              home: const Scaffold(body: ClientsScreen()),
              overrides: [secureCacheProvider.overrideWithValue(cache)]);
          final c = api.clients.removeAt(0);
          if (historyOnly) api.cardReply = (200, c);
          final gate = cache.gate = Completer();
          await tester.tap(name);
          for (var i = 0; i < 40; i++) {
            await tester.pump(const Duration(milliseconds: 20));
            expect(find.text(l.error_generic), findsNothing);
            expect(find.text(l.cal_error_title), findsNothing);
            expect(find.text(l.retry), findsNothing);
          }
          expect(card, findsOneWidget);
          gate.complete();
          await settle(tester, 6);
          expectGone(cache);
          await drain(tester);
        });
      }

      testWidgets('AC4: «Saxla» in the edit sheet → the sheet and the card close',
          (tester) async {
        final cache = leylaCache();
        final api = two();
        await openFromList(tester, api, cache: cache);
        await tester.tap(find.byTooltip(l.edit));
        await settle(tester, 6);
        await tester.enterText(find.byType(TextField).at(0), 'Leyla M.');
        await tester.pump();
        api.clients.removeAt(0);
        await tester.tap(find.text('Saxla'));
        for (var i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 50));
          expect(find.text(l.error_generic), findsNothing);
          expect(find.text(l.cal_error_title), findsNothing);
        }
        expectGone(cache);
        await drain(tester);
      });

      testWidgets('rule 2: the history says so under an edit sheet with changes',
          (tester) async {
        final cache = leylaCache();
        final api = two()..historyFail = true;
        await openFromList(tester, api, cache: cache);
        await tester.tap(find.byTooltip(l.edit));
        await settle(tester, 6);
        await tester.enterText(find.byType(TextField).at(0), 'Leyla M.');
        await tester.pump();
        api.clients.removeAt(0);
        ProviderScope.containerOf(tester.element(card))
            .invalidate(clientHistoryProvider('c1'));
        await settle(tester, 8);
        expectGone(cache);
        await drain(tester);
      });

      testWidgets('AC5: 404 without the code → the error and «retry»', (tester) async {
        final cache = leylaCache();
        final api = two()..cardReply = (404, 'x');
        await openFromList(tester, api, cache: cache);
        expect(find.text(l.cal_error_title), findsOneWidget);
        expect(find.text(l.retry), findsOneWidget);
        expectUntouched(cache);
        await expectInList(tester);
        await drain(tester);
      });

      testWidgets('AC5: the same from the history', (tester) async {
        final cache = leylaCache();
        final api = two()
          ..historyFail = true
          ..historyError = (404, 'x');
        await openFromList(tester, api, cache: cache);
        expect(find.text(l.cal_error_title), findsOneWidget);
        expect(find.text(l.retry), findsOneWidget);
        expectUntouched(cache);
        await expectInList(tester);
        await drain(tester);
      });

      testWidgets('AC5: the same from «Saxla»', (tester) async {
        final cache = leylaCache();
        final api = ClientsApi([leyla, client('c2', 'Aysel Hüseynova')],
            patchReply: (404, 'x'));
        await openFromList(tester, api, cache: cache);
        await tester.tap(find.byTooltip(l.edit));
        await settle(tester, 6);
        await tester.enterText(find.byType(TextField).at(0), 'Leyla M.');
        await tester.pump();
        await tapText(tester, 'Saxla');
        expect(find.byType(ClientEditSheet), findsOneWidget);
        expect(find.text(l.error_generic), findsOneWidget);
        expect(saveEnabled(tester), isTrue);
        expectUntouched(cache);
        await tester.enterText(find.byType(TextField).at(0), 'Leyla Məmmədova');
        await tester.pump();
        await tester.tap(find.byTooltip(l.close));
        await settle(tester, 6);
        await expectInList(tester);
        await drain(tester);
      });

      for (final (code, reply, more) in [
        ('409', (409, err('CLIENT_HAS_APPOINTMENTS')), 1),
        ('429', (429, err('RATE_LIMITED')), 0),
        // AC7; one request, also when the check itself fails.
        ('500', (500, err('INTERNAL')), 1),
        ('500, check 500', (500, err('INTERNAL')), 1),
      ]) {
        testWidgets('AC6, AC7: $code, «Geri» → card requests: $more, all stays',
            (tester) async {
          final cache = leylaCache();
          final api = two();
          await openFromList(tester, api, cache: cache, overrides: network(api));
          final before = cards(api).length;
          if (code.endsWith('check 500')) api.cardReply = (500, err('INTERNAL'));
          await failDelete(tester, api, reply);
          await settle(tester, 6);
          expect(cards(api).length, before + more);
          expect(find.text(l.retry), findsNothing);
          expect(name, findsOneWidget);
          expectUntouched(cache);
          await expectInList(tester);
          await drain(tester);
        });
      }

      testWidgets('AC7: no network, then the check gets an answer: one request',
          (tester) async {
        final cache = leylaCache();
        final api = two();
        await openFromList(tester, api, cache: cache, overrides: network(api));
        for (final offline in [true, false]) {
          api.offline = offline;
          final before = cards(api).length;
          await failDelete(tester, api, null);
          await settle(tester, 6);
          expect(cards(api).length, before + 1);
          expectUntouched(cache);
        }
        // Settled: the next return of the network does not ask again.
        final before = cards(api).length;
        final c = ProviderScope.containerOf(tester.element(card));
        c.read(offlineProvider.notifier).state = true;
        await tester.pump();
        c.read(offlineProvider.notifier).state = false;
        await settle(tester, 4);
        expect(cards(api).length, before);
        await drain(tester);
      });

      for (final (last, more) in [
        ((409, err('CLIENT_HAS_APPOINTMENTS')), 1),
        ((429, err('RATE_LIMITED')), 1),
      ]) {
        testWidgets('rule 4: a lost answer, then ${last.$1}, «Geri»: $more',
            (tester) async {
          final api = two()..deleteReplies.add(null);
          await openFromList(tester, api);
          final before = cards(api).length;
          await ask(tester);
          await tester.tap(sil);
          await settle(tester, 6);
          api.deleteReplies.add(last);
          await tester.tap(sil);
          await settle(tester, 6);
          await tapText(tester, 'Geri');
          expect(cards(api).length, before + more);
          await drain(tester);
        });
      }

      testWidgets('409, and the card reloading under the question says that the '
          'client is gone → both close', (tester) async {
        final cache = leylaCache();
        final api = two()
          ..deleteReplies.add((409, err('CLIENT_HAS_APPOINTMENTS')));
        await openFromList(tester, api, cache: cache);
        await ask(tester);
        api.clients.removeAt(0);
        await tester.tap(sil);
        await settle(tester, 8);
        expectGone(cache);
        // The card and the history both said it: one message.
        await settle(tester, 45);
        expect(message, findsNothing);
        await drain(tester);
      });

      testWidgets('rule 5: the check is quiet; closed before its answer → the '
          'list without the client', (tester) async {
        final cache = leylaCache();
        final api = two();
        await openFromList(tester, api, cache: cache);
        final gate = api.cardGate = Completer();
        api.clients.removeAt(0);
        await failDelete(tester, api, null);
        await settle(tester, 6);
        expect(dialog, findsNothing);
        expect(name, findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        await expectInList(tester);
        gate.complete();
        await settle(tester, 6);
        expectGone(cache);
        await drain(tester);
      });

      for (final next in [false, true]) {
        testWidgets('TECH-130: signed out before the check says «gone», the next '
            'account is in: $next: no message', (tester) async {
          final api = two();
          await openFromList(tester, api);
          final gate = api.cardGate = Completer();
          api.clients.removeAt(0);
          await failDelete(tester, api, null);
          await settle(tester, 6);
          final store = ProviderScope.containerOf(tester.element(card))
              .read(sessionStoreProvider);
          await store.clearSession();
          openSignIn(tester.element(card));
          await settle(tester, 6);
          if (next) {
            await store.startSession(const AuthTokensResponse(
                accessToken: 'b',
                refreshToken: 'b',
                tokenType: 'Bearer',
                expiresInSeconds: 900,
                refreshExpiresInSeconds: 9000));
          }
          gate.complete();
          await settle(tester, 6);
          expect(find.byType(SignInScreen), findsOneWidget);
          expect(find.byType(SnackBar), findsNothing);
          expect(tester.takeException(), isNull);
          await drain(tester);
        });
      }

      for (final lang in ['az', 'ru', 'en']) {
        testWidgets('AC8, rule 8: 320×568, text ×2, $lang', (tester) async {
          useTextScale(tester, 2);
          final semantics = tester.ensureSemantics();
          final l = lookupAppLocalizations(Locale(lang));
          final api = two();
          await pumpAuth(tester, api.fake,
              locale: Locale(lang),
              size: const Size(320, 568),
              home: const Scaffold(body: ClientsScreen()),
              overrides: [secureCacheProvider.overrideWithValue(_NoCache())]);
          await loadInter(tester);
          api.clients.removeAt(0);
          await tester.tap(name);
          await settle(tester, 12);
          final text = find.text(l.client_already_deleted);
          expectNotCut(tester, find.byType(SnackBar));
          final box = tester.getRect(text);
          expect(box.left, greaterThanOrEqualTo(0));
          expect(box.right, lessThanOrEqualTo(320));
          expect(box.bottom, lessThanOrEqualTo(568));
          expect(tester.getSemantics(text),
              containsSemantics(label: l.client_already_deleted, isLiveRegion: true));
          expect(tester.takeException(), isNull);
          semantics.dispose();
          await drain(tester);
        });
      }
    });

    for (final lang in ['az', 'ru', 'en']) {
      for (final dark in [true, false]) {
        testWidgets('M12: 320×568, text ×2, $lang, dark: $dark', (tester) async {
          useTextScale(tester, 2);
          final l = lookupAppLocalizations(Locale(lang));
          final api = ClientsApi([client('c1', 'Leyla')])
            ..deleteReplies.add((409, err('CLIENT_HAS_APPOINTMENTS')));
          await pumpAuth(tester, api.fake,
              dark: dark,
              locale: Locale(lang),
              size: const Size(320, 568),
              home: const ClientDetailScreen(clientId: 'c1'),
              overrides: [secureCacheProvider.overrideWithValue(_NoCache())]);
          await loadInter(tester);
          final button = deleteButton(l.client_delete);
          await tester.ensureVisible(button);
          await settle(tester, 2);
          expectNotCut(tester, button);
          expect(tester.getRect(button).right, lessThanOrEqualTo(300));
          expect(tester.getSize(find.byIcon(LucideIcons.trash2)).height, 20);
          await tester.tap(button);
          await settle(tester, 6);
          expectNotCut(tester, dialog);
          final yes = find.descendant(of: dialog, matching: find.text(l.delete));
          await tester.ensureVisible(yes);
          await settle(tester, 2);
          await tester.tap(yes);
          await settle(tester, 6);
          final error = find.text(l.err_client_has_appointments);
          expectNotCut(tester, dialog);
          expect(tester.getRect(error).top, inInclusiveRange(0, 540),
              reason: 'the error is on screen');
          for (final f in [error, find.text(l.back)]) {
            await tester.ensureVisible(f);
            await settle(tester, 2);
            expect(tester.getRect(f).bottom, lessThanOrEqualTo(568));
          }
          expect(tester.takeException(), isNull);
          await drain(tester);
        });
      }
    }
  });

  // M-6: a phone that cannot call says so (false or an exception).
  for (final (name, launch) in <(String, Future<bool> Function())>[
    ('false', () async => false),
    ('throws', () async => throw PlatformException(code: 'no_dialer')),
    ('true', () async => true),
  ]) {
    testWidgets('M-6: «Zəng et», launcher $name', (tester) async {
      final launched = <Uri>[];
      await pumpDetail(tester, ClientsApi([client('c1', 'Aysel', phone: '+994501234567')]),
          launch: (u) {
        launched.add(u);
        return launch();
      });
      await tapText(tester, 'Zəng et');
      expect(launched.single.toString(), 'tel:+994501234567');
      expect(find.text('Xəta baş verdi. Yenidən cəhd edin'),
          name == 'true' ? findsNothing : findsOneWidget);
      await drain(tester);
    });
  }

  // TECH-69: the server counts code points (notes) and UTF-16 units (query).
  testWidgets('TECH-69: client note of flags is cut at 1000 code points',
      (tester) async {
    final api = ClientsApi([leyla]);
    await pumpDetail(tester, api);
    await tester.tap(find.byTooltip('Redaktə et'));
    await settle(tester, 6);
    await tester.enterText(find.byType(TextField).last, '🇦🇿' * 501);
    await settle(tester, 2);
    expect(find.text('1000/1000'), findsOneWidget);
    await tapText(tester, 'Saxla');
    expect((api.bodies('PATCH').single as Map)['notes'], '🇦🇿' * 500);
    await drain(tester);
  });

  for (final (name, typed, sent) in [
    ('31 emoji', '😀' * 31, '😀' * 30),
    ('a pair on the edge', 'a${'😀' * 30}', 'a${'😀' * 29}'),
  ]) {
    testWidgets('TECH-69: search of $name fits 60 UTF-16 units', (tester) async {
      final api = ClientsApi([leyla]);
      await pumpClients(tester, api);
      await tester.enterText(find.byType(TextField), typed);
      await tester.pump(const Duration(milliseconds: 350));
      await settle(tester, 4);
      expect(api.gets('/v1/clients').last.queryParameters['query'], sent);
      await drain(tester);
    });
  }

  for (final dark in [true, false]) {
    testWidgets('TECH-77: history status pills, dark: $dark', (tester) async {
      await pumpDetail(
          tester,
          dark: dark,
          ClientsApi([leyla], history: [
            for (final s in statusLabels.keys)
              appt(id: s, startsAt: '2026-11-26T12:00:00Z', endsAt: '2026-11-26T13:00:00Z', status: s),
          ]));
      expectStatusPills(tester, dark: dark);
      await drain(tester);
    });
  }
}
