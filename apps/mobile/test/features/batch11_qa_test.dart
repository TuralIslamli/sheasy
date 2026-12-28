// QA of batch 11: what the tests of the tasks leave open (TECH-140, TECH-143,
// TECH-149, TECH-150).
import 'dart:async';

import 'package:dio/dio.dart' show DioException;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/widgets/info_line.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/features/appointment_form/presentation/client_picker.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/status_tabs.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/features/clients/presentation/clients_screen.dart';
import 'package:sheasy/features/onboarding/domain/profile_format.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../core/api/fake_backend.dart';
import '../core/widgets/visual_check.dart';
import 'appointment_form/appointment_form_test.dart' as form;
import 'auth/auth_harness.dart';
import 'calendar/appointments_harness.dart' show AppointmentsApi, pumpScreen;
import 'clients/clients_test.dart' show client;

/// Clients of the server; an answer is what it had when it was asked.
class _Api {
  _Api([int count = 3])
      : all = [for (var i = 0; i < count; i++) client('c$i', 'Client $i')];

  List<Map<String, Object?>> all;
  final asked = <(int, String?)>[];
  Completer<void>? gate;
  bool broken = false;
  bool offline = false;

  late final fake = FakeBackend((o) async {
    final page = int.parse(o.uri.queryParameters['page'] ?? '0');
    final q = o.uri.queryParameters['query'];
    asked.add((page, q));
    final found = [
      for (final c in all)
        if (q == null || '${c['name']}'.contains(q)) c
    ];
    final (fail, lost) = (broken, offline);
    await gate?.future;
    if (lost) {
      throw DioException.connectionError(requestOptions: o, reason: 'x');
    }
    if (fail) return (500, err('INTERNAL'));
    return (
      200,
      {
        'items': found.skip(page * 20).take(20).toList(),
        'page': page,
        'size': 20,
        'totalItems': found.length,
      }
    );
  });
}

Future<ProviderContainer> _open(WidgetTester t, _Api api,
    {Locale locale = const Locale('az'),
    Size size = const Size(390, 844),
    bool dark = true}) async {
  final c = await pumpAuth(t, api.fake,
      locale: locale,
      size: size,
      dark: dark,
      home: const Scaffold(body: ClientsScreen()));
  c.read(mainTabIndexProvider.notifier).state = clientsTabIndex;
  await settle(t, 6);
  api.asked.clear();
  return c;
}

Future<void> _pull(WidgetTester t) async {
  await t.drag(find.byType(CustomScrollView), const Offset(0, 500),
      warnIfMissed: false);
  await settle(t, 8);
}

Future<void> _resume(WidgetTester t) async {
  t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await settle(t, 3);
}

(int, Object) _page(int rows, int total, [String name = 'Ay']) => (
      200,
      {
        ...form.clientPage([
          for (var i = 0; i < rows; i++) {'id': '$name$i', 'name': '$name $i'}
        ]),
        'totalItems': total,
      }
    );

/// The client field alone; returns what the master has chosen.
Future<ClientChoice? Function()> _picker(
    WidgetTester t, FutureOr<(int, Object)> Function(String q) search,
    {Size size = const Size(390, 2400),
    Locale locale = const Locale('az'),
    bool dark = true}) async {
  ClientChoice? value;
  await pumpAuth(
      t,
      FakeBackend((o) async => o.uri.path == '/v1/clients'
          ? await search(o.uri.queryParameters['query'] ?? '')
          : (404, err('NOT_FOUND'))),
      size: size,
      locale: locale,
      dark: dark,
      home: Scaffold(
          body: SingleChildScrollView(
              child: StatefulBuilder(
                  builder: (_, set) => ClientPicker(
                      value: value,
                      onChanged: (v) => set(() => value = v))))));
  return () => value;
}

Future<void> _type(WidgetTester t, String s, [int frames = 6]) async {
  await t.enterText(find.byType(TextField).first, s);
  await settle(t, frames);
}

void main() {
  final field = find.byType(TextField);
  final notice = find.byType(StaleNotice);
  final error = find.byType(StateMessage);
  final none = find.text('Heç nə tapılmadı');
  final noClients = find.text('Hələ müştəri yoxdur');

  group('TECH-140', () {
    test('AC60: any full number pasted at any cursor or selection replaces any '
        'number in the field, also one that shares digits with it', () {
      const numbers = ['501234567', '994501234', '559998877', '501234599'];
      for (final old in [...numbers, '501', '9945012345', '']) {
        final text = formatPhoneDigits(old);
        for (final n in numbers) {
          for (final paste in [n, '0$n', '994$n', '+994 ${formatPhoneDigits(n)}']) {
            for (var from = 0; from <= text.length; from++) {
              for (var to = from; to <= text.length; to++) {
                final said = <bool>[];
                final v = AzPhoneInputFormatter(
                        onInsert: ({required refused}) => said.add(refused))
                    .formatEditUpdate(
                        TextEditingValue(
                            text: text,
                            selection: TextSelection(
                                baseOffset: from, extentOffset: to)),
                        TextEditingValue(
                            text: text.replaceRange(from, to, paste),
                            selection: TextSelection.collapsed(
                                offset: from + paste.length)));
                final why = '«$paste» at $from–$to of «$text»';
                expect(v.text, formatPhoneDigits(n), reason: why);
                expect(v.selection.baseOffset, v.text.length, reason: why);
                expect(said, [false], reason: why);
              }
            }
          }
        }
      }
    });

    test('AC47: «567» pasted after a 99 number typed by hand is refused', () {
      final said = <bool>[];
      final f = AzPhoneInputFormatter(
          onInsert: ({required refused}) => said.add(refused));
      TextEditingValue end(String s) => TextEditingValue(
          text: s, selection: TextSelection.collapsed(offset: s.length));
      for (final keys in ['994501234', '0994501234']) {
        var v = end('');
        for (final k in keys.split('')) {
          v = f.formatEditUpdate(v, end(v.text + k));
        }
        expect(v, end('99 450-12-34'));
        expect(f.formatEditUpdate(v, end('99 450-12-34567')), v);
        // The refused paste does not make the number a pasted one.
        expect(f.formatEditUpdate(v, end('99 450-12-345')).text,
            keys.startsWith('0') ? v.text : '99 450-12-345');
      }
      expect(said, [true, true]);
    });
  });

  group('TECH-143, clients', () {
    testWidgets('AC2: a pull when the search found nothing', (t) async {
      final api = _Api();
      await _open(t, api);
      await _type(t, 'Zz');
      api
        ..asked.clear()
        ..all = [client('z', 'Zz')];
      await _pull(t);
      expect(api.asked, [(0, 'Zz')]);
      expect(find.byType(ClientsScreen), findsOneWidget);
      expect(none, findsNothing);
      await drain(t);
    });

    for (final offline in [true, false]) {
      testWidgets('AC6: a failed quiet read says nothing (offline: $offline)',
          (t) async {
        final api = _Api(30);
        await _open(t, api);
        api
          ..offline = offline
          ..broken = !offline;
        await _resume(t);
        await settle(t);
        expect(api.asked, [(0, null)]);
        expect(find.text('Client 0'), findsOneWidget);
        expect(notice, findsNothing);
        expect(error, findsNothing);
        expect(find.byType(FieldError), findsNothing);
        expect(find.byType(SnackBar), findsNothing);
        expect(find.text('Yenidən cəhd et'), findsNothing);
        await drain(t);
      });
    }

    testWidgets('AC9: one request for each return', (t) async {
      final api = _Api();
      await _open(t, api);
      for (var i = 1; i <= 3; i++) {
        t.binding
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
          ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
          ..handleAppLifecycleStateChanged(AppLifecycleState.paused)
          ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
          ..handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        await _resume(t);
        expect(api.asked, hasLength(i));
      }
      await drain(t);
    });

    testWidgets('AC24: a pull while the notice is there: it and the rows stay '
        'until the answer, its button is off', (t) async {
      final api = _Api();
      await _open(t, api);
      api.broken = true;
      await _pull(t);
      api
        ..asked.clear()
        ..gate = Completer<void>();
      await _pull(t);
      expect(api.asked, [(0, null)]);
      expect(notice, findsOneWidget);
      expect(t.widget<StaleNotice>(notice).onRetry, isNull);
      expect(find.text('Client 0'), findsOneWidget);
      api.gate!.complete();
      await settle(t);
      expect(t.widget<StaleNotice>(notice).onRetry, isNotNull);
      await drain(t);
    });

    for (final lang in ['az', 'ru', 'en']) {
      for (final dark in [true, false]) {
        testWidgets('AC19, AC28: $lang, dark: $dark, 320, ×2, in a search, no '
            'network: the notice, its retry and the end of the list are whole',
            (t) async {
          useTextScale(t, 2);
          final l = lookupAppLocalizations(Locale(lang));
          final api = _Api(45);
          final c = await _open(t, api,
              locale: Locale(lang), size: const Size(320, 6000), dark: dark);
          await loadInter(t);
          // The end of the list is in sight, so page 1 is asked for at once:
          // the network goes before that.
          api.gate = Completer<void>();
          await _type(t, 'Client');
          final first = api.gate!;
          api
            ..gate = null
            ..offline = true;
          first.complete();
          await settle(t);
          c.invalidate(clientsListProvider);
          await settle(t);

          void look() {
            expect(notice, findsOneWidget);
            expect(find.text(l.home_data_stale), findsOneWidget);
            expect(find.text(l.cal_retry), findsAtLeastNWidgets(1));
            final atEnd = find.byType(FieldError);
            expect(atEnd, findsOneWidget);
            expect(
                find.descendant(of: atEnd, matching: find.text(l.err_network)),
                findsOneWidget);
            for (final f in [notice, atEnd]) {
              expectNotCut(t, f);
              final r = t.getRect(f);
              expect(r.left, greaterThanOrEqualTo(0));
              expect(r.right, lessThanOrEqualTo(320));
            }
            expect(t.widget<TextField>(field).controller!.text, 'Client');
            expect(t.takeException(), isNull);
          }

          look();
          api.gate = Completer<void>();
          await t.tap(find.text(l.cal_retry).first);
          await settle(t, 2);
          expect(t.widget<StaleNotice>(notice).onRetry, isNull);
          look();
          api.gate!.complete();
          await settle(t);
          await drain(t);
        });
      }
    }
  });

  group('TECH-143, the hint in the client field', () {
    String hint(int n) =>
        'İlk $n müştəri göstərilir. Adı və ya nömrəni dəqiqləşdirin';

    testWidgets('AC10, AC11, AC13: 20 of 21 → the hint; 20 of 20 → none; gone '
        'when the next answer shows everybody', (t) async {
      await _picker(
          t,
          (q) => switch (q) {
                'Ay' => _page(20, 21),
                'Ays' => _page(1, 1),
                _ => _page(20, 20),
              });
      await _type(t, 'Ay');
      expect(find.text(hint(20)), findsOneWidget);
      expect(t.getTopLeft(find.text(hint(20))).dy,
          greaterThan(t.getBottomLeft(find.text('Ay 19')).dy));
      await _type(t, 'Ays');
      expect(find.byType(InfoLine), findsNothing);
      await _type(t, 'Ay');
      expect(find.byType(InfoLine), findsOneWidget);
      await _type(t, 'A');
      expect(find.text('Ay 19'), findsOneWidget);
      expect(find.byType(InfoLine), findsNothing);
      await drain(t);
    });

    testWidgets('AC14: the answer to «a» comes after the one to «ay»', (t) async {
      final late = Completer<(int, Object)>();
      await _picker(t, (q) => q == 'a' ? late.future : _page(1, 1, 'Aysel'));
      await _type(t, 'a');
      await _type(t, 'ay');
      expect(find.text('Aysel 0'), findsOneWidget);
      late.complete(_page(20, 50));
      await settle(t);
      expect(find.text('Aysel 0'), findsOneWidget);
      expect(find.text('Ay 0'), findsNothing);
      expect(find.byType(InfoLine), findsNothing);
      await drain(t);
    });

    testWidgets('AC17: a tap on the hint chooses nobody; it is not a button',
        (t) async {
      final semantics = t.ensureSemantics();
      final value = await _picker(t, (_) => _page(2, 25));
      await _type(t, 'Ay');
      expect(t.getSemantics(find.text(hint(2))),
          containsSemantics(isButton: false, hasTapAction: false));
      await t.tap(find.text(hint(2)));
      await settle(t);
      expect(value(), isA<ClientQuery>());
      expect(find.text(hint(2)), findsOneWidget);
      semantics.dispose();
      await drain(t);
    });

    for (final lang in ['az', 'ru', 'en']) {
      for (final dark in [true, false]) {
        testWidgets('AC15, AC16: $lang, dark: $dark, 320, ×2: whole', (t) async {
          useTextScale(t, 2);
          await _picker(t, (_) => _page(20, 21),
              size: const Size(320, 6000), locale: Locale(lang), dark: dark);
          await loadInter(t);
          await _type(t, 'Ay');
          final line = find.byType(InfoLine);
          expect(
              t.widget<InfoLine>(line).text,
              switch (lang) {
                'az' => hint(20),
                'ru' => 'Показаны первые 20. Уточните имя или номер',
                _ => 'Showing the first 20. Refine the name or number',
              });
          expectNotCut(t, line);
          expect(t.getRect(line).left, greaterThanOrEqualTo(0));
          expect(t.getRect(line).right, lessThanOrEqualTo(320));
          expect(t.takeException(), isNull);
          await drain(t);
        });
      }
    }
  });

  group('TECH-150', () {
    testWidgets('AC1, AC4: cleared by ✕: no frame says «no clients yet»; it '
        'fails → the error, whose retry brings the list', (t) async {
      final api = _Api();
      await _open(t, api);
      await _type(t, 'Zz');
      expect(none, findsOneWidget);
      api
        ..gate = Completer<void>()
        ..broken = true;
      await t.tap(find.byIcon(LucideIcons.x));
      for (var i = 0; i < 60; i++) {
        await t.pump(const Duration(milliseconds: 16));
        expect(noClients, findsNothing);
        expect(none, findsOneWidget);
        expect(field, findsOneWidget);
      }
      api.gate!.complete();
      api.gate = null;
      await settle(t);
      expect(error, findsOneWidget);
      expect(noClients, findsNothing);
      expect(field, findsOneWidget);
      api.broken = false;
      await t.tap(find.text('Yenidən cəhd et'));
      for (var i = 0; i < 60; i++) {
        await t.pump(const Duration(milliseconds: 16));
        expect(noClients, findsNothing);
      }
      expect(find.text('Client 0'), findsOneWidget);
      expect(error, findsNothing);
      await drain(t);
    });

    testWidgets('AC2: the answer after the clearing has no rows: «no clients '
        'yet» without the field', (t) async {
      final api = _Api();
      await _open(t, api);
      await _type(t, 'Zz');
      api.all = [];
      await _type(t, '');
      await settle(t);
      expect(noClients, findsOneWidget);
      expect(none, findsNothing);
      expect(field, findsNothing);
      await drain(t);
    });
  });

  for (final lang in ['az', 'ru', 'en']) {
    for (final (width, scale) in [(393.0, 1.5), (393.0, 2.0), (320.0, 2.0)]) {
      testWidgets('TECH-149 AC3: $lang, $width, ×$scale: the size is the same '
          'with each segment selected', (t) async {
        useTextScale(t, scale);
        await pumpScreen(t,
            api: AppointmentsApi([]),
            home: CalendarScreen(clock: DateTime(2026, 4, 23, 10)),
            locale: Locale(lang),
            size: Size(width, 844));
        await loadInter(t);
        await t.pumpAndSettle();
        final l = lookupAppLocalizations(Locale(lang));
        final labels = [
          for (final s in [
            l.cal_filter_all,
            l.cal_status_completed,
            l.cal_status_scheduled
          ])
            find.descendant(of: find.byType(StatusTabs), matching: find.text(s))
        ];
        final sizes = <double>{};
        for (final label in [...labels, labels.first]) {
          await t.tap(label);
          await t.pumpAndSettle();
          sizes.add(expectOneLabelSize(t, labels,
              (f) => find.ancestor(of: f, matching: find.byType(AnimatedContainer))));
          expectNotCut(t, find.byType(StatusTabs));
        }
        expect(sizes, hasLength(1));
        // The figures of the criterion.
        if (scale == 1.5 && lang == 'en') expect(sizes.single, 1);
        if (scale == 2 && lang == 'az') {
          expect(sizes.single * 24, inExclusiveRange(12, 24));
        }
      });
    }
  }
}
