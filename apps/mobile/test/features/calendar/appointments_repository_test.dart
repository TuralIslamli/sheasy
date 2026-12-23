import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:sheasy/core/api/api_client.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/storage/session_store.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/data/appointments_repository.dart';

import '../../core/api/fake_backend.dart';

void main() {
  test('TECH-55: days before the current month grid leave the disk cache', () async {
    initBakuTime();
    FlutterSecureStorage.setMockInitialValues({});
    final dir = await Directory.systemTemp.createTemp('hive');
    Hive.init(dir.path);
    addTearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });
    AppointmentsRepository launch() => AppointmentsRepository(
        buildApiDio(
            store: SessionStore(),
            onSessionExpired: () async {},
            adapter: FakeBackend((_) async => (200, {'items': <Object>[]}))),
        SecureCache());
    final today = bakuToday();
    DateTime day(int offset) =>
        DateTime(today.year, today.month, today.day + offset);

    var repo = launch();
    await repo.list(day(-60), day(-50)); // a past month
    await repo.list(day(-3), day(3)); // the current week
    // Past days opened today stays for going back offline (TECH-64 M-2).
    expect(await repo.cached(day(-60), day(-50)), isNotNull);

    repo = launch(); // the next start of the app
    await repo.list(day(-7), today); // Home, today

    expect(await repo.cached(day(-60), day(-50)), isNull);
    expect(await repo.cached(day(-3), day(3)), isNotNull);
    expect(await repo.cached(day(-7), today), isNotNull);
  });
}
