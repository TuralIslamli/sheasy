// TECH-183, QA: every way to read the list again when it is invalidated in the
// same frame, just before the answer. Riverpod drops a state set in between.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';

import 'calendar/appointments_harness.dart';

final _day = DateTime(2026, 12, 23);
final _list = appointmentsProvider(DateRange(_day, _day));

/// No frame: the provider is not rebuilt by itself.
Future<void> _answers(WidgetTester t) async {
  for (var i = 0; i < 20; i++) {
    await t.idle();
  }
}

Future<void> _frames(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

/// A scheduled appointment, loaded and shown by [sub] alone.
Future<(AppointmentsApi, ProviderContainer, ProviderSubscription<Object?>)>
    _start(WidgetTester t) async {
  final api = AppointmentsApi([
    appt(
        id: 'a',
        startsAt: '2026-12-23T04:00:00Z',
        endsAt: '2026-12-23T05:00:00Z')
  ]);
  await pumpScreen(t, api: api, home: const SizedBox());
  final c = ProviderScope.containerOf(t.element(find.byType(Scaffold)));
  final sub = c.listen(_list, (_, __) {});
  await _frames(t);
  expect(api.getCount, 1);
  return (api, c, sub);
}

void main() {
  setUpAll(initBakuTime);

  for (final how in ['pull', 'price']) {
    testWidgets('$how: the list is kept at once, one more read', (t) async {
      final (api, c, _) = await _start(t);
      api.items.single['status'] = 'no_show'; // on another phone
      final hold = api.hold = Completer();
      if (how == 'pull') {
        unawaited(c.read(_list.notifier).refresh());
      } else {
        api.writeOffline = true;
        Object? error;
        unawaited(c
            .read(_list.notifier)
            .savePrice('a', complete: true)
            .catchError((Object e) => error = e));
        await _frames(t);
        expect(error, isNotNull);
      }
      await _frames(t);
      expect(api.getCount, 2);
      // The read of the rebuild waits: what is shown is the answer above.
      final again = api.hold = Completer();
      c.invalidate(_list);
      hold.complete();
      await _answers(t);
      expect(c.read(_list).valueOrNull?.single.status, AppointmentStatus.noShow);
      expect(c.read(_list).hasError, isFalse);
      again.complete();
      await _frames(t);
      expect(c.read(_list).valueOrNull?.single.status, AppointmentStatus.noShow);
      expect(c.read(_list).isLoading, isFalse);
      expect(api.getCount, 3);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('the minute refresh: its answer may be dropped, the rebuild '
      'brings it, no error and no empty list between', (t) async {
    final (api, c, _) = await _start(t);
    api.items.single['status'] = 'no_show';
    final hold = api.hold = Completer();
    unawaited(c.read(_list.notifier).refreshQuietly());
    await _frames(t);
    api.hold = null;
    c.invalidate(_list);
    hold.complete();
    await _answers(t);
    for (var i = 0; i < 12; i++) {
      expect(c.read(_list).valueOrNull, hasLength(1));
      expect(c.read(_list).hasError, isFalse);
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(c.read(_list).valueOrNull?.single.status, AppointmentStatus.noShow);
    expect(api.getCount, 3);
  });

  for (final end in ['no', 'sign-out', 'the account is deleted']) {
    testWidgets('the screen closes in the same frame, end of the session: $end: '
        'at most one more read', (t) async {
      final (api, c, sub) = await _start(t);
      api.loseAnswer = true;
      final hold = api.hold = Completer();
      unawaited(c
          .read(_list.notifier)
          .changeStatus('a', AppointmentStatus.noShow));
      await _frames(t);
      expect(api.getCount, 2);
      api.hold = null;
      if (end != 'no') {
        await c
            .read(sessionProvider.notifier)
            .signOutLocally(forgetEmail: end != 'sign-out');
      }
      c.invalidate(_list);
      sub.close();
      hold.complete();
      await _answers(t);
      await _frames(t);
      await t.pump(const Duration(minutes: 2));
      await _frames(t);
      expect(api.getCount, end == 'no' ? inInclusiveRange(2, 3) : 2);
      expect(api.statusBodies(), hasLength(1));
      expect(t.takeException(), isNull);
    });
  }
}
