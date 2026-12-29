import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/providers/launcher_provider.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../test_me.dart';
import 'appointments_harness.dart';

const _reminderAz =
    'Salam, Aysel! Qeydinizi xatırladıram: 5 dekabr, şənbə, saat 14:30, Manikür. Görüşənədək! Aynur';

Appointment _appt({
  String? phone = '+994501234567',
  AppointmentStatus status = AppointmentStatus.scheduled,
  int duration = 45,
}) =>
    Appointment(
      id: 'a1',
      clientId: 'c1',
      clientName: 'Aysel',
      clientPhone: phone,
      serviceId: null,
      serviceName: 'Manikür',
      durationMinutes: duration,
      priceAmount: '30.00',
      currency: 'AZN',
      startsAt: DateTime.utc(2026, 12, 5, 10, 30),
      endsAt: DateTime.utc(2026, 12, 5, 11, 15),
      status: status,
      source: AppointmentSource.manual,
      bookedName: null,
      notes: null,
    );

class _Spy {
  final tel = <Uri>[];
  final ext = <(Uri, LaunchMode)>[];
  bool ok = true;

  List<Override> get overrides => [
        telLauncherProvider.overrideWithValue((u) async {
          tel.add(u);
          return ok;
        }),
        externalLauncherProvider.overrideWithValue((u, m) async {
          ext.add((u, m));
          return ok;
        }),
        // Master «Aynur» (the harness default is another name).
        meProvider.overrideWith((ref) async => onboardedMe.copyWith(
            profile: onboardedMe.profile.copyWith(displayName: 'Aynur'))),
      ];
}

/// A tap before the appointment starts: the reminder, not the greeting
/// (TECH-135 item 6).
Future<void> _tapBefore(WidgetTester t, Finder f) =>
    withClock(Clock.fixed(DateTime.utc(2026, 12, 1)), () => t.tap(f));

void main() {
  setUpAll(initBakuTime);

  final range = DateRange(DateTime(2026, 11, 30), DateTime(2026, 12, 6));

  Future<void> pumpCard(WidgetTester tester, _Spy spy, Appointment a,
      {Locale locale = const Locale('az'),
      bool dark = true,
      List<Override> extra = const [],
      VoidCallback? onTap}) async {
    await pumpScreen(tester,
        api: AppointmentsApi([]),
        locale: locale,
        dark: dark,
        overrides: [...spy.overrides, ...extra],
        home: Center(child: AppointmentCard(appointment: a, onTap: onTap ?? () {})));
  }

  final call = find.byKey(const ValueKey('contact_call'));
  final message = find.byKey(const ValueKey('contact_message'));

  group('card', () {
    for (final dark in [true, false]) {
      testWidgets('AC1: phone → both buttons, hit area >= 44x44 (dark: $dark)',
          (tester) async {
        await pumpCard(tester, _Spy(), _appt(), dark: dark);
        expect(find.byTooltip('Zəng et'), findsOneWidget);
        expect(find.byTooltip('Mesaj'), findsOneWidget);
        for (final f in [call, message]) {
          final s = tester.getSize(f);
          expect(s.width, greaterThanOrEqualTo(44));
          expect(s.height, greaterThanOrEqualTo(44));
        }
      });
    }

    testWidgets('320 pt screen, text scale 1.3: no overflow next to the buttons',
        (tester) async {
      await pumpScreen(tester,
          api: AppointmentsApi([]),
          size: const Size(320, 640),
          overrides: _Spy().overrides,
          home: Builder(
              builder: (c) => MediaQuery(
                  data: MediaQuery.of(c)
                      .copyWith(textScaler: const TextScaler.linear(1.3)),
                  child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Center(
                          child: AppointmentCard(
                              appointment: _appt(duration: 90), onTap: () {}))))));
      expect(tester.takeException(), isNull);
      expect(call, findsOneWidget);
      expect(message, findsOneWidget);
    });

    testWidgets('AC2: no phone → no buttons on the card', (tester) async {
      await pumpCard(tester, _Spy(), _appt(phone: null));
      expect(call, findsNothing);
      expect(message, findsNothing);
      await pumpCard(tester, _Spy(), _appt(phone: ''));
      expect(call, findsNothing);
    });

    testWidgets('AC3: «Zəng et» → tel:+994501234567', (tester) async {
      final spy = _Spy();
      await pumpCard(tester, spy, _appt());
      await tester.tap(call);
      await tester.pump();
      expect(spy.tel.map((u) => u.toString()), ['tel:+994501234567']);
      expect(spy.ext, isEmpty);
    });

    testWidgets('AC4: «Mesaj» on scheduled → wa.me with the AZ reminder, external app',
        (tester) async {
      final spy = _Spy();
      await pumpCard(tester, spy, _appt());
      await _tapBefore(tester, message);
      await tester.pump();
      expect(spy.ext, hasLength(1));
      expect(spy.ext.single.$1.toString(),
          'https://wa.me/994501234567?text=${Uri.encodeComponent(_reminderAz)}');
      expect(spy.ext.single.$2, LaunchMode.externalApplication);
      expect(spy.tel, isEmpty);
    });

    testWidgets('AC5: RU and EN use the RU / EN template and date', (tester) async {
      var spy = _Spy();
      await pumpCard(tester, spy, _appt(), locale: const Locale('ru'));
      await _tapBefore(tester, message);
      await tester.pump();
      var text = spy.ext.single.$1.queryParameters['text']!;
      expect(text, contains('Здравствуйте, Aysel!'));
      expect(text, contains('5 декабря, суббота'));
      expect(text, contains('в 14:30'));

      spy = _Spy();
      await pumpCard(tester, spy, _appt(), locale: const Locale('en'));
      await _tapBefore(tester, message);
      await tester.pump();
      text = spy.ext.single.$1.queryParameters['text']!;
      expect(text, startsWith('Hi Aysel!'));
      expect(text, contains('5 December, Saturday at 14:30'));
    });

    testWidgets('AC6: displayName null → no signature', (tester) async {
      final spy = _Spy();
      await pumpCard(tester, spy, _appt(), extra: [
        meProvider.overrideWith((ref) async => onboardedMe.copyWith(
            profile: onboardedMe.profile.copyWith(displayName: null))),
      ]);
      await _tapBefore(tester, message);
      await tester.pump();
      expect(spy.ext.single.$1.queryParameters['text'],
          _reminderAz.substring(0, _reminderAz.length - ' Aynur'.length));
    });

    for (final st in [
      AppointmentStatus.completed,
      AppointmentStatus.noShow,
      AppointmentStatus.cancelled,
    ]) {
      testWidgets('AC7: «Mesaj» on ${st.name} → wa.me without text, both buttons shown',
          (tester) async {
        final spy = _Spy();
        await pumpCard(tester, spy, _appt(status: st));
        expect(call, findsOneWidget);
        await _tapBefore(tester, message);
        await tester.pump();
        expect(spy.ext.single.$1.toString(), 'https://wa.me/994501234567');
        expect(spy.ext.single.$2, LaunchMode.externalApplication);
      });
    }

    testWidgets('AC8: a button does not open the detail, the card body does',
        (tester) async {
      var opened = 0;
      await pumpCard(tester, _Spy(), _appt(), onTap: () => opened++);
      await tester.tap(call);
      await _tapBefore(tester, message);
      await tester.pump();
      expect(opened, 0);
      await tester.tap(find.text('Manikür'));
      expect(opened, 1);
    });

    testWidgets('launch failure → toast error_generic', (tester) async {
      final spy = _Spy()..ok = false;
      await pumpCard(tester, spy, _appt());
      await _tapBefore(tester, message);
      await tester.pump();
      expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsOneWidget);
    });
  });

  group('detail sheet', () {
    Widget host(String id) => Consumer(builder: (context, ref, _) {
          ref.watch(appointmentsProvider(range));
          return ElevatedButton(
            key: const ValueKey('open'),
            onPressed: () => showAppointmentDetail(context,
                appointment: _appt(), range: range, clock: DateTime.utc(2026, 12, 1)),
            child: const Text('open'),
          );
        });

    Future<_Spy> open(WidgetTester tester, {String? phone = '+994501234567'}) async {
      final spy = _Spy();
      await pumpScreen(tester,
          api: AppointmentsApi([
            appt(
                id: 'a1',
                startsAt: '2026-12-05T10:30:00Z',
                endsAt: '2026-12-05T11:15:00Z',
                clientName: 'Aysel',
                phone: phone),
          ]),
          overrides: spy.overrides,
          home: host('a1'));
      await tester.tap(find.byKey(const ValueKey('open')));
      await tester.pumpAndSettle();
      return spy;
    }

    testWidgets('AC9: «Zəng et» and «Mesaj» side by side, same size, same rules',
        (tester) async {
      final spy = await open(tester);
      expect(call, findsOneWidget);
      expect(message, findsOneWidget);
      expect(tester.getSize(call), tester.getSize(message));
      expect(tester.getTopLeft(call).dy, tester.getTopLeft(message).dy);
      expect(tester.getSize(call).height, greaterThanOrEqualTo(44));

      await tester.tap(call);
      await tester.pump();
      expect(spy.tel.single.toString(), 'tel:+994501234567');
      await _tapBefore(tester, message);
      await tester.pump();
      expect(spy.ext.single.$1.toString(),
          'https://wa.me/994501234567?text=${Uri.encodeComponent(_reminderAz)}');
      expect(spy.ext.single.$2, LaunchMode.externalApplication);
    });

    testWidgets('ACC-D1: launch failure → error visible in the sheet, gone after '
        'a successful retry', (tester) async {
      final spy = await open(tester);
      final error = find.text('Xəta baş verdi. Yenidən cəhd edin');
      for (final button in [call, message]) {
        spy.ok = false;
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(error.hitTestable(), findsOneWidget);
        spy.ok = true;
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(error, findsNothing);
      }
    });

    testWidgets('AC2: no phone → neither button in the detail', (tester) async {
      await open(tester, phone: null);
      expect(find.text('Aysel'), findsWidgets);
      expect(call, findsNothing);
      expect(message, findsNothing);
    });
  });
}
