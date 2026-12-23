import 'package:dio/dio.dart' show DioException, RequestOptions;
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sheasy/core/widgets/labeled_text_field.dart';
import 'package:sheasy/l10n/app_localizations.dart';
import 'package:hive/hive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/features/clients/presentation/client_detail_screen.dart';
import 'package:sheasy/features/clients/presentation/client_edit_sheet.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/core/api/api_models.dart' show Client;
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

  /// Answer for every PATCH instead of the in-memory update.
  final (int, Object)? patchReply;

  late final fake = FakeBackend((o) async {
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
      final c = clients.firstWhere((x) => x['id'] == segs[2]);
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
    expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsOneWidget);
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
      expect(find.text(offline ? l.err_network : l.error_generic), findsOneWidget);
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
    expect(find.text('Çox sayda sorğu. Sonra yenidən cəhd edin'), findsOneWidget);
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
    expect(find.bySemanticsLabel(l.error_generic), findsOneWidget);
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
        Client.fromJson(client('c1', 'Aysel'))));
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
    expect(find.textContaining('+994502221409'), findsOneWidget);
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
