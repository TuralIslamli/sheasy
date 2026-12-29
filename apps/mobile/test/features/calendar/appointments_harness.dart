import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/api/fake_backend.dart';
import '../../test_me.dart';

/// Hive is not initialised in widget tests; make the cache inert so the
/// repository's read-through immediately misses and the live request runs.
class _NoCache extends SecureCache {
  @override
  Future<Box<T>> open<T>(String name) async => throw HiveError('no cache');
  @override
  Future<void> wipe() async {}
}

/// A single OpenAPI `Appointment` with sensible defaults; override as needed.
/// [clientName] null: the client was deleted (CLIENT-02).
Map<String, Object?> appt({
  required String id,
  required String startsAt,
  required String endsAt,
  String? clientName = 'Könül Rəhimova',
  String? phone = '+994502221409',
  String serviceName = 'Manikür',
  int durationMinutes = 45,
  String priceAmount = '30.00',
  String status = 'scheduled',
  String source = 'manual',
  bool unseen = false,
  String? bookedName,
  String? notes,
}) =>
    {
      'id': id,
      'client': clientName == null
          ? null
          : {'id': 'c-$id', 'name': clientName, 'phoneNumber': phone},
      'serviceId': null,
      'serviceName': serviceName,
      'durationMinutes': durationMinutes,
      'priceAmount': priceAmount,
      'currency': 'AZN',
      'startsAt': startsAt,
      'endsAt': endsAt,
      'status': status,
      'source': source,
      'unseen': unseen,
      'bookedName': bookedName,
      'notes': notes,
      'createdAt': startsAt,
      'updatedAt': startsAt,
    };

final closedWeek = <Object>[
  for (var wd = 1; wd <= 7; wd++)
    {
      'weekday': wd,
      'isWorking': false,
      'start': null,
      'end': null,
      'breaks': <Object>[]
    }
];

/// In-memory appointments backend. [statusError] makes the status endpoint
/// answer `409 INVALID_STATUS_TRANSITION` once.
class AppointmentsApi {
  AppointmentsApi(this.items,
      {this.statusError = false,
      this.daysOff = const [],
      this.specialDays = const [],
      List<Object>? week})
      : week = week ?? closedWeek;

  final List<Map<String, Object?>> items;

  /// `GET /v1/me/days-off` items (UI-31 calendar marks).
  final List<Map<String, Object?>> daysOff;
  /// `GET /v1/me/special-days` items and `GET /v1/me/working-hours` days
  /// (FB-10), all closed by default; null → 404.
  final List<Map<String, Object?>> specialDays;
  List<Object>? week;
  bool statusError;

  /// List requests fail with a connection error (no network).
  bool offline = false;

  /// Writes fail with a connection error.
  bool writeOffline = false;

  /// The status is saved, but its answer is lost.
  bool loseAnswer = false;

  /// When set, list requests answer only after it completes (still in flight).
  Completer<void>? hold;

  /// When set, writes answer only after it completes.
  Completer<void>? holdWrites;

  /// When set, `/seen` answers only after it completes.
  Completer<void>? holdSeen;

  late final fake = FakeBackend((o) async {
    final segs = o.uri.pathSegments;
    if (writeOffline && o.method != 'GET') {
      throw DioException.connectionError(requestOptions: o, reason: 'offline');
    }
    if (o.method != 'GET') await holdWrites?.future;
    if (o.uri.path == '/v1/me/days-off') return (200, {'items': daysOff});
    if (o.uri.path == '/v1/me/special-days') return (200, {'items': specialDays});
    if (o.uri.path == '/v1/me/working-hours' && week != null) {
      return (200, {'days': week!});
    }
    if (o.uri.path == '/v1/services') return (200, {'items': <Object>[]});
    if (o.method == 'GET' && segs.length == 2) {
      await hold?.future;
      if (offline) {
        throw DioException.connectionError(requestOptions: o, reason: 'offline');
      }
      // /v1/appointments?from&to(&status)
      final status = o.uri.queryParameters['status'];
      return (
        200,
        {
          'items': [
            for (final a in items)
              if (status == null || a['status'] == status) a
          ]
        }
      );
    }
    if (o.method == 'GET' && segs.length == 3) {
      final a = items.firstWhere((x) => x['id'] == segs.last,
          orElse: () => <String, Object?>{});
      return a.isEmpty ? (404, err('NOT_FOUND')) : (200, a);
    }
    if (o.method == 'POST' && segs.length == 4 && segs.last == 'status') {
      final id = segs[2];
      if (statusError) {
        return (
          409,
          {...err('INVALID_STATUS_TRANSITION'), 'details': {'from': 'x', 'to': 'y'}}
        );
      }
      final a = items.firstWhere((x) => x['id'] == id);
      a['status'] = (o.data as Map)['status'];
      final price = (o.data as Map)['priceAmount'];
      if (price != null) a['priceAmount'] = price;
      if (loseAnswer) {
        throw DioException.connectionError(requestOptions: o, reason: 'lost');
      }
      return (200, a);
    }
    if (o.method == 'POST' && segs.length == 4 && segs.last == 'seen') {
      await holdSeen?.future;
      items.firstWhere((x) => x['id'] == segs[2])['unseen'] = false;
      return (204, '');
    }
    if (o.method == 'PATCH' && segs.length == 3) {
      final a = items.firstWhere((x) => x['id'] == segs.last);
      a['priceAmount'] = (o.data as Map)['priceAmount'];
      return (200, a);
    }
    return (404, err('NOT_FOUND'));
  });

  int get getCount =>
      fake.requests.where((r) => r.uri.pathSegments.length == 2).length;

  RequestOptions? get lastListRequest {
    for (final r in fake.requests.reversed) {
      if (r.uri.pathSegments.length == 2) return r;
    }
    return null;
  }

  List<Object?> statusBodies() => [
        for (final r in fake.requests)
          if (r.method == 'POST' && r.uri.pathSegments.last == 'status') r.data,
      ];
}

Future<void> pumpScreen(
  WidgetTester tester, {
  required AppointmentsApi api,
  required Widget home,
  bool dark = true,
  Locale locale = const Locale('az'),
  Size size = const Size(390, 844),
  List<Override> overrides = const [],
  // false: [home] brings its own Scaffold and is the root, as in the app.
  bool scaffold = true,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({'sheasy_dark': dark});
  // The auth interceptor reads the access token from secure storage.
  FlutterSecureStorage.setMockInitialValues({'sheasy_access_token': 'acc'});

  await tester.pumpWidget(ProviderScope(
    overrides: [
      apiClientProvider.overrideWith((ref) => buildApiDio(
            store: ref.watch(sessionStoreProvider),
            onSessionExpired: () async {},
            adapter: api.fake,
            debug: false,
          )),
      meProvider.overrideWith((ref) async => onboardedMe),
      secureCacheProvider.overrideWithValue(_NoCache()),
      ...overrides,
    ],
    child: MaterialApp(
      locale: locale,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: const [Locale('az'), Locale('ru'), Locale('en')],
      home: scaffold ? Scaffold(body: home) : home,
    ),
  ));
  await tester.pumpAndSettle();
}
