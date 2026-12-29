// TECH-69 (D-200): a booking switch or buffer that was not saved says so, and
// the screen shows what the server holds.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/features/online_booking/domain/online_booking_providers.dart';
import 'package:sheasy/features/online_booking/presentation/widgets/buffer_picker.dart';

import '../../core/api/fake_backend.dart';
import '../auth/auth_harness.dart';
import 'online_booking_harness.dart';

const _generic = 'Xəta baş verdi. Yenidən cəhd edin';

void main() {
  late MeResponse server;

  /// The screen; [patch] answers the save.
  Future<ProviderContainer> open(
      WidgetTester t, Future<(int, Object)> Function(Map body) patch) async {
    server = readyMe;
    final c = await pumpBookingScreen(
        t,
        FakeBackend((o) async => switch ('${o.method} ${o.path}') {
              'GET /v1/me' => (200, meJson(server)),
              'PATCH /v1/me/profile' => await patch(o.data as Map),
              _ => (404, err('NOT_FOUND')),
            }));
    await settle(t);
    return c;
  }

  Future<void> toggle(WidgetTester t) async {
    await t.tap(find.byType(Switch));
    await settle(t);
  }

  Future<void> pickBuffer(WidgetTester t) async {
    await t.tap(find.text('10 dəq'));
    await settle(t);
  }

  void expectState(WidgetTester t, ProviderContainer c, String text,
      {bool? enabled}) {
    expect(find.widgetWithText(SnackBar, text), findsOneWidget);
    expect(t.widget<Switch>(find.byType(Switch)).value,
        enabled ?? readyMe.profile.bookingEnabled);
    expect(t.widget<BufferPicker>(find.byType(BufferPicker)).value,
        readyMe.profile.bufferMinutes);
    expect(c.read(profileNotifierProvider).isLoading, isFalse);
  }

  Future<(int, Object)> offline(Map _) => throw DioException.connectionError(
      requestOptions: RequestOptions(), reason: 'offline');

  for (final (what, action) in [('switch', toggle), ('buffer', pickBuffer)]) {
    for (final (failure, patch, text) in [
      ('500', (Map _) async => (500, err('INTERNAL') as Object), _generic),
      ('no connection', offline, 'İnternet bağlantısı yoxdur'),
      (
        '429',
        (Map _) async => (429, err('RATE_LIMITED') as Object),
        'Çox sayda sorğu. Sonra yenidən cəhd edin'
      ),
      // 200 with a body that is no profile: a parse error, not an ApiError.
      ('a broken answer', (Map _) async => (200, <String, Object>{} as Object), _generic),
    ]) {
      testWidgets('$what, $failure → the error, the saved value', (t) async {
        final c = await open(t, patch);
        await action(t);
        expectState(t, c, text);
        await drain(t);
      });
    }
  }

  testWidgets('saved, but the answer was lost → the error and the new value',
      (t) async {
    final c = await open(t, (body) {
      server = server.copyWith(
          profile: server.profile
              .copyWith(bookingEnabled: body['bookingEnabled'] as bool));
      return offline(body);
    });
    await toggle(t);
    expectState(t, c, 'İnternet bağlantısı yoxdur', enabled: false);
    await drain(t);
  });

  testWidgets('a second failure replaces the first message', (t) async {
    await open(t, (_) async => (500, err('INTERNAL')));
    await toggle(t);
    await toggle(t);
    expect(find.byType(SnackBar), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await settle(t);
    expect(find.byType(SnackBar), findsNothing);
    await drain(t);
  });

  testWidgets('left before the answer → the error is still shown', (t) async {
    await open(t, (_) async {
      await Future<void>.delayed(const Duration(seconds: 1));
      return (500, err('INTERNAL'));
    });
    await t.tap(find.byType(Switch));
    await t.pump();
    final nav = t.state<NavigatorState>(find.byType(Navigator));
    nav.pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const Scaffold()));
    await settle(t, 20);
    expect(find.widgetWithText(SnackBar, _generic), findsOneWidget);
    await drain(t);
  });
}
