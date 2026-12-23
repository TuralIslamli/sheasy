import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/primary_button.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/calendar/presentation/widgets/price_sheet.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/home/presentation/widgets/today_summary_card.dart';

import '../../core/api/fake_backend.dart';
import 'appointments_harness.dart';

/// FB-13a: the price on completion and on a completed appointment.
void main() {
  setUpAll(initBakuTime);

  // Thursday 5 Jun 2026, 13:00 Baku.
  final clock = DateTime.utc(2026, 6, 5, 9);
  // Not Home's range: the calendar's week.
  final range = DateRange(DateTime(2026, 6, 1), DateTime(2026, 6, 7));

  Map<String, Object?> item({String status = 'scheduled'}) => appt(
        id: 'a1',
        startsAt: '2026-06-05T06:00:00Z',
        endsAt: '2026-06-05T07:00:00Z',
        priceAmount: '20.00',
        status: status,
      );

  Widget host({Widget? under}) => Consumer(
        builder: (context, ref, _) {
          final list = ref.watch(appointmentsProvider(range)).valueOrNull;
          return Stack(children: [
            if (under != null) under,
            if (list != null)
              Align(
                alignment: Alignment.topLeft,
                child: ElevatedButton(
                  key: const ValueKey('open'),
                  onPressed: () => showAppointmentDetail(context,
                      appointment: list.first, range: range, clock: clock),
                  child: const Text('open'),
                ),
              ),
          ]);
        },
      );

  /// The detail card of one appointment, then the price sheet: «Tamamlandı»
  /// for a scheduled one, the price row for a completed one.
  Future<AppointmentsApi> open(
    WidgetTester tester, {
    bool complete = true,
    bool sheet = true,
    String? status,
    Widget? under,
    Size size = const Size(390, 844),
  }) async {
    final api = AppointmentsApi([
      item(status: status ?? (complete ? 'scheduled' : 'completed')),
    ]);
    await pumpScreen(tester, api: api, size: size, home: host(under: under));
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pumpAndSettle();
    if (sheet) {
      // Within the card: Home under it has its own «Tamamlandı».
      final action = find.descendant(
          of: find.byType(AppointmentDetailSheet),
          matching: find.text(complete ? 'Tamamlandı' : 'Qiymət'));
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();
    }
    return api;
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
  }

  bool enabled(WidgetTester tester) =>
      tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed != null;

  Future<void> submit(WidgetTester tester) async {
    await tester.tap(find.byType(PrimaryButton));
    await tester.pumpAndSettle();
  }

  List<Object?> patches(AppointmentsApi api) => [
        for (final r in api.fake.requests)
          if (r.method == 'PATCH') r.data,
      ];

  testWidgets('completion: the sheet, the price on the button is always sent',
      (tester) async {
    final api = await open(tester);
    expect(api.statusBodies(), isEmpty);
    expect(find.text('Qeydi tamamla'), findsOneWidget);
    expect(
        find.text('Könül Rəhimova · Manikür · 5 iyun, 10:00'),
        findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '20');
    expect(find.text('Dəyişiklik yalnız bu qeydə aiddir'), findsOneWidget);

    await type(tester, '25');
    expect(find.text('Tamamla · 25\u00a0₼'), findsOneWidget);
    await type(tester, '20,00');
    await submit(tester);

    expect(api.statusBodies(), [
      {'status': 'completed', 'priceAmount': '20.00'},
    ]);
    expect(find.byType(PriceSheet), findsNothing);
  });

  // QA batch 7, defect D1: the button names an amount the server is never told.
  testWidgets('D1: lost answer, the first price typed back: the button and the server agree',
      (tester) async {
    final api = await open(tester);
    await type(tester, '25');
    // The server saved 25, the answer is lost.
    api.items.single
      ..['status'] = 'completed'
      ..['priceAmount'] = '25.00';
    api.writeOffline = true;
    await submit(tester);
    api.writeOffline = false;
    await type(tester, '20');
    expect(find.text('Tamamla · 20\u00a0₼'), findsOneWidget);
    await submit(tester);
    expect(api.items.single['priceAmount'], '20.00');
  });

  testWidgets('D1: the price was changed on another phone before «Tamamla · 20 ₼»',
      (tester) async {
    final api = await open(tester);
    api.items.single['priceAmount'] = '50.00';
    expect(find.text('Tamamla · 20\u00a0₼'), findsOneWidget);
    await submit(tester);
    expect(api.items.single['priceAmount'], '20.00');
  });

  testWidgets('completion: «22,5» is sent as 22.50', (tester) async {
    final api = await open(tester);
    await type(tester, '22,5');
    await submit(tester);
    expect(api.statusBodies(), [
      {'status': 'completed', 'priceAmount': '22.50'},
    ]);
  });

  testWidgets('empty or above 10000: the button is off', (tester) async {
    final api = await open(tester);
    await type(tester, '');
    expect(find.text('Qiymət daxil edin'), findsOneWidget);
    expect(find.text('Tamamla'), findsOneWidget);
    expect(enabled(tester), isFalse);

    await type(tester, '10001');
    expect(find.text('0 – 10 000 ₼'), findsOneWidget);
    expect(find.text('Tamamla'), findsOneWidget);
    expect(enabled(tester), isFalse);
    expect(api.statusBodies(), isEmpty);
  });

  testWidgets('two quick taps send one request', (tester) async {
    final api = await open(tester);
    final held = api.fake.write = Completer();
    await tester.tap(find.byType(PrimaryButton));
    await tester.tap(find.byType(PrimaryButton));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    held.complete(null);
    await tester.pumpAndSettle();
    expect(api.statusBodies(), hasLength(1));
  });

  testWidgets('no network: the sheet stays open with the value',
      (tester) async {
    final api = await open(tester);
    await type(tester, '25');
    api.writeOffline = true;
    await submit(tester);
    expect(find.byType(PriceSheet), findsOneWidget);
    expect(find.text('İnternet bağlantısı yoxdur'), findsOneWidget);
    expect(find.text('25'), findsOneWidget);
  });

  testWidgets('a lost answer: the list is asked again, the typed price stays',
      (tester) async {
    final api = await open(tester);
    await type(tester, '25');
    // The server completed it; the answer never arrived.
    api.items.single['status'] = 'completed';
    api.writeOffline = true;
    final lists = api.getCount;
    await submit(tester);
    expect(api.getCount, greaterThan(lists));
    expect(find.byType(PriceSheet), findsOneWidget);
    expect(find.text('25'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(AppointmentDetailSheet),
            matching: find.text('Gəlmədi')),
        findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(AppointmentDetailSheet),
            matching: find.byIcon(LucideIcons.pencil)),
        findsOneWidget); // the price row of a completed appointment
  });

  testWidgets('gone from the range under the price sheet: no empty card is left',
      (tester) async {
    final api = await open(tester);
    api.items.clear();
    ProviderScope.containerOf(tester.element(find.byType(PriceSheet)))
        .invalidate(appointmentsProvider(range));
    // The request runs on zero-length timers: pumpAndSettle alone returns first.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    // The card waits under the price sheet instead of closing it.
    expect(find.byType(PriceSheet), findsOneWidget);
    await tester.tap(find.byTooltip('Bağla'));
    await tester.pumpAndSettle();
    expect(find.byType(PriceSheet), findsNothing);
    expect(find.byType(AppointmentDetailSheet), findsNothing);
  });

  testWidgets('system Back with a changed price asks first', (tester) async {
    await open(tester);
    await type(tester, '30');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Dəyişikliklər saxlanılmasın?'), findsOneWidget);
    expect(find.byType(PriceSheet), findsOneWidget);
  });

  testWidgets('the price row is at least 44 high', (tester) async {
    await open(tester, complete: false, sheet: false);
    final row = find.ancestor(
        of: find.byIcon(LucideIcons.pencil), matching: find.byType(InkWell));
    expect(tester.getSize(row).height, greaterThanOrEqualTo(44));
  });

  testWidgets('400 on priceAmount: the range error at the field',
      (tester) async {
    final api = await open(tester);
    api.fake.write = Completer()
      ..complete((
        400,
        {
          ...err('VALIDATION_ERROR'),
          'details': {
            'fields': [
              {'field': 'priceAmount', 'code': 'max'}
            ]
          },
        }
      ));
    await submit(tester);
    expect(find.byType(PriceSheet), findsOneWidget);
    expect(find.text('0 – 10 000 ₼'), findsOneWidget);
    expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsNothing);
  });

  testWidgets('409: the sheet closes, the list reloads, the status text',
      (tester) async {
    final api = await open(tester);
    api.statusError = true;
    final lists = api.getCount;
    await submit(tester);
    expect(find.byType(PriceSheet), findsNothing);
    expect(api.getCount, greaterThan(lists));
    expect(find.text('Qeydin statusu artıq dəyişib. Yeni statusa baxın'), findsOneWidget);
  });

  for (final (name, complete, code, from, text) in [
    ('A-17', true, 'INVALID_STATUS_TRANSITION', 'scheduled',
        'Qeydin vaxtı hələ çatmayıb'),
    ('A-18', false, 'APPOINTMENT_NOT_EDITABLE', null,
        'Qeydin statusu dəyişib. Onu redaktə etmək olmaz'),
  ]) {
    testWidgets('TECH-73 $name: 409 $code → its text in the card',
        (tester) async {
      final api = await open(tester, complete: complete);
      if (!complete) await type(tester, '30');
      api.fake.write = Completer()
        ..complete((
          409,
          {
            ...err(code),
            if (from != null) 'details': {'from': from, 'to': 'completed'},
          }
        ));
      final lists = api.getCount;
      await submit(tester);
      expect(patches(api), hasLength(complete ? 0 : 1));
      expect(find.byType(PriceSheet), findsNothing);
      expect(api.getCount, greaterThan(lists));
      expect(find.text(text), findsOneWidget);
      expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsNothing);
    });
  }

  testWidgets('completed: «Saxla» waits for a change, one PATCH of the price',
      (tester) async {
    final api = await open(tester, complete: false);
    expect(find.text('Qiyməti dəyiş'), findsOneWidget);
    expect(enabled(tester), isFalse);
    await type(tester, '20,00');
    expect(enabled(tester), isFalse);
    await type(tester, '30');
    expect(find.text('Saxla'), findsOneWidget);
    await submit(tester);
    expect(patches(api), [
      {'priceAmount': '30.00'},
    ]);
    expect(api.statusBodies(), isEmpty);
    expect(find.byType(PriceSheet), findsNothing);
    // The card stays open with the new price.
    expect(
        find.descendant(
            of: find.byType(AppointmentDetailSheet),
            matching: find.text('30\u00a0₼')),
        findsOneWidget);
  });

  testWidgets('rule 24: completed in the calendar, Home and clients reload',
      (tester) async {
    final api = await open(tester,
        under: Consumer(builder: (context, ref, _) {
          ref.watch(clientsListProvider);
          return HomeScreen(clock: clock);
        }));
    String sum() => tester
        .widget<Text>(find.descendant(
            of: find.byType(TodaySummaryCard, skipOffstage: false),
            matching: find.textContaining('₼', skipOffstage: false),
            skipOffstage: false))
        .data!;
    int clientLoads() => api.fake.requests
        .where((r) => r.uri.path == '/v1/clients')
        .length;
    expect(sum(), '0\u00a0₼');
    final before = clientLoads();

    await type(tester, '25');
    await submit(tester);

    expect(sum(), '25\u00a0₼');
    expect(clientLoads(), greaterThan(before));
    // The card under the closed price sheet shows the new price.
    expect(
        find.descendant(
            of: find.byType(AppointmentDetailSheet),
            matching: find.text('25\u00a0₼')),
        findsOneWidget);
  });

  testWidgets('the price row is a button on a completed appointment only',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, complete: false, sheet: false);
    final row = find.bySemanticsLabel('Qiymət: 20\u00a0₼. Qiyməti dəyiş');
    expect(row, findsOneWidget);
    expect(tester.getSemantics(row), matchesSemantics(
        label: 'Qiymət: 20\u00a0₼. Qiyməti dəyiş',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true));
    expect(find.byIcon(LucideIcons.pencil), findsOneWidget);
    semantics.dispose();
  });

  for (final status in ['scheduled', 'no_show', 'cancelled']) {
    testWidgets('$status: the price row does nothing', (tester) async {
      await open(tester, sheet: false, status: status);
      expect(find.bySemanticsLabel(RegExp('Qiyməti dəyiş')), findsNothing);
      await tester.tap(find.text('Qiymət'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(PriceSheet), findsNothing);
    });
  }

  testWidgets('closing: unchanged at once, a changed price asks first',
      (tester) async {
    await open(tester, complete: false);
    await tester.tap(find.byTooltip('Bağla'));
    await tester.pumpAndSettle();
    expect(find.byType(PriceSheet), findsNothing);

    await tester.tap(find.text('Qiymət'));
    await tester.pumpAndSettle();
    await type(tester, '30');
    await tester.tap(find.byTooltip('Bağla'));
    await tester.pumpAndSettle();
    expect(find.text('Dəyişikliklər saxlanılmasın?'), findsOneWidget);
    await tester.tap(find.text('Geri'));
    await tester.pumpAndSettle();
    expect(find.byType(PriceSheet), findsOneWidget);
    // The barrier asks too.
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saxlama'));
    await tester.pumpAndSettle();
    expect(find.byType(PriceSheet), findsNothing);
    expect(find.byType(AppointmentDetailSheet), findsOneWidget);
  });

  testWidgets('while saving the sheet cannot be left', (tester) async {
    final api = await open(tester);
    final held = api.fake.write = Completer();
    await tester.tap(find.byType(PrimaryButton));
    await tester.pump();
    await tester.tapAt(const Offset(5, 5));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PriceSheet), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
    held.complete(null);
    await tester.pumpAndSettle();
    expect(find.byType(PriceSheet), findsNothing);
  });

  for (final complete in [true, false]) {
    testWidgets('320 wide, text ×2, complete: $complete: no overflow',
        (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final api = await open(tester,
          complete: complete, sheet: false, size: const Size(320, 568));
      expect(tester.takeException(), isNull); // the card with the price row
      final action = find.text(complete ? 'Tamamlandı' : 'Qiymət');
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      await tester.tap(action);
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpAndSettle();
      await type(tester, '10000');
      expect(tester.takeException(), isNull);
      // No network with the keyboard up: the field lets go of it first.
      final held = api.fake.write = Completer();
      api.writeOffline = true;
      await tester.tap(find.byType(PrimaryButton));
      await tester.pump();
      expect(
          tester
              .widget<EditableText>(find.byType(EditableText))
              .focusNode
              .hasFocus,
          isFalse);
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pump(const Duration(seconds: 1));
      held.complete(null);
      await tester.pumpAndSettle();
      expect(find.text('İnternet bağlantısı yoxdur'), findsOneWidget);
      expect(tester.takeException(), isNull);
      for (final f in [find.byType(PrimaryButton), find.byType(IconButton)]) {
        expect(tester.getSize(f).height, greaterThanOrEqualTo(44));
      }
    });
  }
}
