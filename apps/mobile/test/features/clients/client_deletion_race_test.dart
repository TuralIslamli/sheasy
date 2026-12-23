import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:sheasy/core/api/api_models.dart' as api;
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/data/appointments_repository.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/clients/data/clients_repository.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';

import '../calendar/appointments_harness.dart' show appt;
import 'clients_test.dart' show client;

/// QA, CLIENT-02: an answer that was asked for before the deletion and arrives
/// after it must not bring the deleted client back on the screen.

class _NoCache extends SecureCache {
  @override
  Future<Box<T>> open<T>(String name) async => throw HiveError('no cache');
}

/// Page 1 waits for [late].
class _Clients extends ClientsRepository {
  _Clients() : super(Dio());
  final all = [for (var i = 0; i < 25; i++) client('c$i', 'Client $i')];
  final late = Completer<void>();

  @override
  Future<api.ClientPage> list({String? query, int page = 0}) async {
    final rows = all.skip(page * 20).take(20).map(api.Client.fromJson).toList();
    final total = all.length;
    if (page == 1) await late.future;
    return api.ClientPage(items: rows, page: page, size: 20, totalItems: total);
  }
}

/// The second answer (the reload in flight) waits for [late].
class _Appointments extends AppointmentsRepository {
  _Appointments() : super(Dio(), _NoCache());
  bool deleted = false;
  final late = Completer<void>();
  var _n = 0;

  @override
  Future<List<Appointment>> list(DateTime from, DateTime to) async {
    final json = appt(id: 'a1', startsAt: '2026-06-05T07:00:00Z', endsAt: '2026-06-05T08:00:00Z');
    final row = Appointment.fromApi(
        api.Appointment.fromJson(deleted ? {...json, 'client': null} : json));
    if (++_n == 2) await late.future;
    return [row];
  }
}

void main() {
  setUpAll(initBakuTime);

  test('a late page of the list does not bring the deleted client back', () async {
    final repo = _Clients();
    final c = ProviderContainer(
        overrides: [clientsRepositoryProvider.overrideWithValue(repo)]);
    addTearDown(c.dispose);
    c.listen(clientsListProvider, (_, __) {});
    await c.read(clientsListProvider.future);
    final more = c.read(clientsListProvider.notifier).loadMore();
    // As ClientDetailScreen._delete.
    repo.all.removeWhere((x) => x['id'] == 'c5');
    c.read(clientsListProvider.notifier).remove('c5');
    c.invalidate(clientsListProvider);
    await c.read(clientsListProvider.future);
    repo.late.complete();
    await more;
    final ids = [for (final x in c.read(clientsListProvider).requireValue.items) x.id];
    expect(ids, isNot(contains('c5')));
    expect(ids.toSet().length, ids.length, reason: 'no row twice');
  }, skip: 'CLIENT-02 QA defect 1: remove the skip with the fix');

  test('a late reload of the appointments does not bring the name back', () async {
    final repo = _Appointments();
    final c = ProviderContainer(
        overrides: [appointmentsRepositoryProvider.overrideWithValue(repo)]);
    addTearDown(c.dispose);
    final p = appointmentsProvider(
        DateRange(DateTime(2026, 6, 5), DateTime(2026, 6, 5)));
    c.listen(p, (_, __) {});
    await c.read(p.future);
    final reload = c.read(p.notifier).refresh(); // the app was resumed
    repo.deleted = true;
    c.invalidate(p);
    await c.read(p.future);
    expect(c.read(p).requireValue.single.clientName, isNull);
    repo.late.complete();
    await reload;
    expect(c.read(p).requireValue.single.clientName, isNull);
  }, skip: 'CLIENT-02 QA defect 2: remove the skip with the fix');
}
