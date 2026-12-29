// TECH-182, QA: the answer to a status change is lost while marks «seen» are on
// their way, in every order; from the card, Home and «Hamısı».
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/home/presentation/unclosed_screen.dart';
import 'package:sheasy/features/settings/presentation/session_exit.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../core/api/fake_backend.dart';
import 'calendar/appointments_harness.dart';

final _sheet = find.byType(AppointmentDetailSheet);
final _az = lookupAppLocalizations(const Locale('az'));

Future<void> _settle(WidgetTester t, [int n = 12]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _tap(WidgetTester t, Finder f, [int frames = 12]) async {
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
  await _settle(t, frames);
}

Finder _inSheet(String text) =>
    find.descendant(of: _sheet, matching: find.text(text));

/// Today, ended or running: «online 0», … not seen yet, and [old] of yesterday
/// that nobody closed.
AppointmentsApi _server(int online, {int old = 0}) => AppointmentsApi([
      for (var i = 0; i < online; i++)
        appt(
            id: 'o$i',
            startsAt: '2026-12-23T0$i:30:00Z',
            endsAt: '2026-12-23T07:30:00Z',
            clientName: 'Onlayn $i',
            source: 'online',
            unseen: true),
      for (var i = 0; i < old; i++)
        appt(
            id: 'd$i',
            startsAt: '2026-12-22T0$i:00:00Z',
            endsAt: '2026-12-22T0$i:45:00Z',
            clientName: 'Dünən $i'),
    ]);

/// Reads of the week on the screen of «Təqvim».
int _weeks(AppointmentsApi api) => api.fake.requests
    .where((r) =>
        r.method == 'GET' &&
        r.uri.queryParameters['from'] == '2026-12-21' &&
        r.uri.queryParameters['to'] == '2026-12-27' &&
        r.uri.queryParameters['status'] == null)
    .length;

Future<void> _start(WidgetTester t, AppointmentsApi api,
    {bool calendar = true}) async {
  await pumpScreen(t,
      api: api,
      home: const MainShell(),
      scaffold: false,
      size: const Size(390, 1800));
  if (calendar) await _tap(t, find.byKey(const ValueKey('nav_tab_calendar')));
}

/// Opens the card of a new booking; its mark waits for the returned one.
Future<Completer<void>> _openNew(
    WidgetTester t, AppointmentsApi api, int i) async {
  final mark = api.holdSeen = Completer();
  await _tap(t, find.textContaining('Onlayn $i').hitTestable().first);
  expect(_sheet, findsOneWidget);
  expect(
      api.fake.requests.where((r) => r.uri.path.endsWith('/o$i/seen')),
      hasLength(1));
  return mark;
}

void main() {
  setUpAll(initBakuTime);

  void expectSaved(WidgetTester t, String status) {
    expect(_inSheet(status), findsWidgets);
    expect(find.text(_az.err_network), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(t.takeException(), isNull);
  }

  for (final order in [
    'before the tap',
    'after the list',
    'in one frame with the list, after it',
  ]) {
    testWidgets('the mark is answered $order: no error', (t) async {
      final api = _server(1)..loseAnswer = true;
      await _start(t, api);
      final mark = await _openNew(t, api, 0);
      if (order == 'before the tap') {
        mark.complete();
        await _settle(t);
      }
      final before = _weeks(api);
      final lists = api.hold = Completer();
      await _tap(t, _inSheet(_az.appt_no_show));
      api.hold = null;
      lists.complete();
      if (order.contains('one frame')) mark.complete();
      await _settle(t);
      expectSaved(t, _az.cal_status_no_show);
      if (!order.contains('one frame')) {
        // One of the action, one after it as every saved change.
        expect(_weeks(api), before + 2);
      }
      if (!mark.isCompleted) mark.complete();
      await _settle(t);
      expectSaved(t, _az.cal_status_no_show);
      expect(_weeks(api), lessThanOrEqualTo(before + 4));
      expect(api.statusBodies(), hasLength(1));
      expect(api.items.single['unseen'], isFalse);
    });
  }

  // TECH-183 (finding 182-1): the mark invalidates the list, and the list read
  // again comes before the frame that rebuilds the provider.
  for (final saved in [true, false]) {
    testWidgets('the mark is answered in one frame with the list, just before '
        'it: ${saved ? 'no error' : 'not saved: the error, the old status'}',
        (t) async {
      final api = _server(1);
      await _start(t, api);
      final mark = await _openNew(t, api, 0);
      saved ? api.loseAnswer = true : api.writeOffline = true;
      final before = _weeks(api);
      final lists = api.hold = Completer();
      await _tap(t, _inSheet(_az.appt_no_show));
      api.hold = null;
      mark.complete();
      lists.complete();
      await _settle(t);
      if (saved) {
        expect(api.items.single['status'], 'no_show');
        expectSaved(t, _az.cal_status_no_show);
      } else {
        expect(_inSheet(_az.err_network), findsOneWidget);
        expect(_inSheet(_az.cal_status_scheduled), findsOneWidget);
      }
      expect(_weeks(api), lessThanOrEqualTo(before + 4));
    });

    for (final (all, undo) in [
      (false, false),
      (false, true),
      (true, false),
      (true, true),
    ]) {
      testWidgets('${all ? '«Hamısı»' : 'Home'}, '
          '${undo ? '«Geri al»' : '«Tamamlandı»'}, the mark is answered in one '
          'frame with the list, just before it: '
          '${saved ? 'no error' : 'not saved: the error'}', (t) async {
        final api = _server(1, old: 5);
        await _start(t, api, calendar: false);
        final mark = await _openNew(t, api, 0);
        Navigator.of(t.element(_sheet)).pop();
        await _settle(t);
        if (all) await _tap(t, find.text(_az.home_unclosed_all(5)));
        final complete =
            find.widgetWithText(FilledButton, _az.appt_complete).hitTestable();
        if (undo) await _tap(t, complete.first, 25);
        saved ? api.loseAnswer = true : api.writeOffline = true;
        final lists = api.hold = Completer();
        await _tap(t, undo ? find.text(_az.undo) : complete.first);
        api.hold = null;
        mark.complete();
        lists.complete();
        var seen = false; // in any frame
        for (var i = 0; i < 20; i++) {
          await t.pump(const Duration(milliseconds: 16));
          seen |= find.text(_az.err_network).evaluate().isNotEmpty;
        }
        expect(seen, !saved);
        // Saved: the new status; not saved: the one before.
        expect(api.items.last['status'],
            saved == undo ? 'scheduled' : 'completed');
        expect(t.takeException(), isNull);
        await _settle(t);
      });
    }
  }

  for (final (code, from, text) in [
    (409, 'cancelled', _az.err_appt_status_changed),
    (409, 'scheduled', _az.err_appt_not_started),
    (422, null, _az.error_generic),
    (500, null, _az.error_generic),
  ]) {
    testWidgets('refused with $code, from: $from, the mark is answered before '
        'the list: the reason and the status of the server', (t) async {
      final api = _server(1);
      await _start(t, api);
      final mark = await _openNew(t, api, 0);
      api.fake.write = Completer()
        ..complete((
          code,
          {
            ...err(code == 409 ? 'INVALID_STATUS_TRANSITION' : 'INTERNAL'),
            if (from != null) 'details': {'from': from, 'to': 'no_show'},
          }
        ));
      if (from == 'cancelled') api.items.single['status'] = 'cancelled';
      final lists = api.hold = Completer();
      await _tap(t, _inSheet(_az.appt_no_show));
      mark.complete();
      await _settle(t);
      api.hold = null;
      lists.complete();
      await _settle(t);
      expect(_inSheet(text), findsOneWidget);
      expect(_inSheet(_az.err_network), findsNothing);
      expect(
          _inSheet(from == 'cancelled'
              ? _az.cal_status_cancelled
              : _az.cal_status_scheduled),
          findsWidgets);
      // The button and the status «no show» have one text.
      expect(_inSheet(_az.cal_status_no_show),
          from == 'cancelled' ? findsNothing : findsOneWidget);
      expect(api.statusBodies(), hasLength(1));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('two changes in a row, both answers lost, a mark during each: '
      'no error', (t) async {
    final api = _server(2)..loseAnswer = true;
    await _start(t, api);
    final first = await _openNew(t, api, 0);
    Navigator.of(t.element(_sheet)).pop();
    await _settle(t);
    final second = await _openNew(t, api, 1);
    for (final (action, status, mark) in [
      (_az.appt_no_show, _az.cal_status_no_show, first),
      (_az.appt_back_to_scheduled, _az.cal_status_scheduled, second),
    ]) {
      final lists = api.hold = Completer();
      await _tap(t, _inSheet(action));
      mark.complete();
      await _settle(t);
      api.hold = null;
      lists.complete();
      await _settle(t);
      expectSaved(t, status);
    }
    expect([for (final b in api.statusBodies()) (b as Map)['status']],
        ['no_show', 'scheduled']);
  });

  testWidgets('marks of three bookings answered one after another, each while '
      'the list is read: it ends, one request for the status', (t) async {
    final api = _server(4)..loseAnswer = true;
    await _start(t, api);
    final marks = <Completer<void>>[];
    for (var i = 0; i < 4; i++) {
      if (i > 0) {
        Navigator.of(t.element(_sheet)).pop();
        await _settle(t);
      }
      marks.add(await _openNew(t, api, i));
    }
    final before = _weeks(api);
    api.hold = Completer();
    await _tap(t, _inSheet(_az.appt_no_show));
    for (final mark in marks) {
      mark.complete();
      await _settle(t);
      final lists = api.hold!;
      api.hold = Completer();
      lists.complete();
      await _settle(t);
    }
    final last = api.hold!;
    api.hold = null;
    last.complete();
    await _settle(t);
    // At most three of the action, one of each mark, one after it.
    expect(_weeks(api) - before, lessThanOrEqualTo(8));
    final count = api.getCount;
    await _settle(t, 40);
    expect(api.getCount, count, reason: 'nothing spins');
    expect(_inSheet(_az.cal_status_no_show), findsWidgets);
    expect(api.statusBodies(), hasLength(1));
    // The card takes the next press.
    api.loseAnswer = false;
    await _tap(t, _inSheet(_az.appt_back_to_scheduled));
    expect(api.items[3]['status'], 'scheduled');
    expectSaved(t, _az.cal_status_scheduled);
  });

  for (final saved in [true, false]) {
    testWidgets('the card is closed before the mark and the list come: '
        '${saved ? 'nothing is said' : 'the error at the bottom'}', (t) async {
      final api = _server(1);
      await _start(t, api);
      final mark = await _openNew(t, api, 0);
      saved ? api.loseAnswer = true : api.writeOffline = true;
      final lists = api.hold = Completer();
      await _tap(t, _inSheet(_az.appt_no_show));
      Navigator.of(t.element(_sheet)).pop();
      await _settle(t);
      mark.complete();
      await _settle(t);
      api.hold = null;
      lists.complete();
      await _settle(t);
      expect(_sheet, findsNothing);
      expect(find.byType(SnackBar), saved ? findsNothing : findsOneWidget);
      expect(find.text(_az.err_network), saved ? findsNothing : findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pump(const Duration(seconds: 5));
      await _settle(t);
    });
  }

  for (final saved in [true, false]) {
    testWidgets('«Hamısı», «Tamamlandı», ${saved ? 'saved' : 'not saved'}, the '
        'mark is answered before the list', (t) async {
      final api = _server(1, old: 5);
      await _start(t, api, calendar: false);
      final mark = await _openNew(t, api, 0);
      Navigator.of(t.element(_sheet)).pop();
      await _settle(t);
      await _tap(t, find.text(_az.home_unclosed_all(5)));
      final all = find.byType(UnclosedScreen);
      Finder inAll(Finder f) => find.descendant(of: all, matching: f);
      saved ? api.loseAnswer = true : api.writeOffline = true;
      final lists = api.hold = Completer();
      // A new list comes only later: the wrong error would be seen meanwhile.
      await _tap(t, inAll(find.byType(FilledButton)).first);
      final again = api.hold = Completer();
      mark.complete();
      await _settle(t);
      lists.complete();
      await _settle(t);
      if (saved) expect(find.text(_az.err_network), findsNothing);
      api.hold = null;
      again.complete();
      await _settle(t);
      expect(inAll(find.textContaining('Dünən 4')),
          saved ? findsNothing : findsOneWidget);
      expect(inAll(find.text(_az.err_network)),
          saved ? findsNothing : findsOneWidget);
      expect(api.statusBodies(), hasLength(1));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('Home: signed out while the list is read again: no request, no '
      'message', (t) async {
    final api = _server(1, old: 2)..loseAnswer = true;
    await _start(t, api, calendar: false);
    final mark = await _openNew(t, api, 0);
    Navigator.of(t.element(_sheet)).pop();
    await _settle(t);
    final c = ProviderScope.containerOf(t.element(find.byType(MainShell)));
    final lists = api.hold = Completer();
    await _tap(t, find.widgetWithText(FilledButton, _az.appt_complete).first);
    final again = api.hold = Completer();
    mark.complete();
    await _settle(t);
    lists.complete();
    await _settle(t);
    await c.read(sessionStoreProvider).clearSession();
    openSignIn(t.element(find.byType(HomeScreen)));
    await t.pump();
    final count = api.fake.requests.length;
    again.complete();
    await _settle(t);
    // Sign-in asks only for the public legal texts.
    expect([for (final r in api.fake.requests.skip(count)) r.uri.path],
        everyElement('/v1/public/legal'));
    expect(
        find.descendant(
            of: find.byType(HomeScreen, skipOffstage: false),
            matching: find.text(_az.err_network, skipOffstage: false),
            skipOffstage: false),
        findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(t.takeException(), isNull);
  });
}
