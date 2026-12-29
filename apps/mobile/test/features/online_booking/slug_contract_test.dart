// The slug sheet against the server contract (`MeController`, OpenAPI):
// `GET …/slug-availability?slug=`, its answers and its failures.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/api/mock/mock_adapter.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/online_booking/data/online_booking_repository.dart';
import 'package:sheasy/features/online_booking/presentation/online_booking_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/api/fake_backend.dart';
import '../auth/auth_harness.dart';
import 'online_booking_harness.dart';

const _path = '/v1/me/profile/slug-availability';
const _invalidText = '3–30 simvol: latın hərfləri, rəqəmlər və «-». '
    '«-» əvvəldə, sonda və ya iki dəfə yanaşı ola bilməz';

Map<String, Object?> _answer(String slug, {String? reason}) =>
    {'slug': slug, 'available': reason == null, 'reason': reason};

void main() {
  Dio dio(HttpClientAdapter a) =>
      Dio(BaseOptions(baseUrl: 'https://api.test'))..httpClientAdapter = a;

  test('the check asks GET …/slug-availability?slug=', () async {
    final fake = FakeBackend((_) async => (200, _answer('yeni-link')));
    final r = await OnlineBookingRepository(dio(fake)).checkSlugAvailability('yeni-link');
    expect(fake.requests.single.method, 'GET');
    expect(fake.requests.single.uri.path, _path);
    expect(fake.requests.single.uri.queryParameters, {'slug': 'yeni-link'});
    expect((r.available, r.reason), (true, null));
  });

  test('the change is PUT …/slug with {slug}', () async {
    final fake = FakeBackend((_) async => (200, meJson(readyMe)));
    await OnlineBookingRepository(dio(fake)).updateSlug('yeni-link');
    expect(fake.requests.single.method, 'PUT');
    expect(fake.requests.single.uri.path, '/v1/me/profile/slug');
    expect(fake.requests.single.data, {'slug': 'yeni-link'});
  });

  test('the mock answers 400 without `slug`, like the server', () async {
    final d = dio(MockAdapter());
    await expectLater(
        d.get<Object>(_path, queryParameters: {'value': 'yeni-link'}),
        throwsA(isA<DioException>()
            .having((e) => e.response?.statusCode, 'status', 400)
            .having((e) => (e.response?.data as Map)['code'], 'code', 'VALIDATION_ERROR')));
    final r = await OnlineBookingRepository(d).checkSlugAvailability('taken');
    expect((r.available, r.reason), (false, 'taken'));
  });

  test('the mock PUT answers like `SlugService.change`', () async {
    final d = dio(MockAdapter());
    final before = (await d.get<Map<String, dynamic>>('/v1/me')).data!;
    final current = (before['profile'] as Map)['slug'] as String;
    addTearDown(() => d.put<Object>('/v1/me/profile/slug', data: {'slug': current}));
    for (final (slug, status, code) in [
      ('al', 400, 'SLUG_INVALID'),
      ('ali--m', 400, 'SLUG_INVALID'),
      ('admin', 400, 'SLUG_RESERVED'),
      ('taken', 409, 'SLUG_TAKEN'),
    ]) {
      await expectLater(
          d.put<Object>('/v1/me/profile/slug', data: {'slug': slug}),
          throwsA(isA<DioException>()
              .having((e) => e.response?.statusCode, 'status', status)
              .having((e) => (e.response?.data as Map)['code'], 'code', code)),
          reason: slug);
    }
    final r = await d.put<Map<String, dynamic>>('/v1/me/profile/slug',
        data: {'slug': 'Yeni-Link'});
    expect(MeResponse.fromJson(r.data!).profile.slug, 'yeni-link');
  });

  /// The sheet with an available current slug; [check] answers for the others.
  Future<FakeBackend> open(
      WidgetTester t, Future<(int, Object)> Function(String slug) check) async {
    final inner = bookingBackend(meInitial: readyMe);
    final fake = FakeBackend((o) {
      final slug = o.uri.queryParameters['slug'];
      return o.uri.path == _path && slug != null && slug != readyMe.profile.slug
          ? check(slug)
          : inner.handler(o);
    });
    await pumpBookingScreen(t, fake);
    await t.tap(find.byKey(const Key('slug_edit_btn')));
    await settle(t);
    return fake;
  }

  Future<void> type(WidgetTester t, String v) async {
    await t.enterText(find.byType(TextField), v);
    await settle(t);
  }

  bool canSave(WidgetTester t) =>
      t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Saxla')).onPressed !=
      null;

  for (final (reason, text) in [
    ('invalid', _invalidText),
    ('reserved', 'Bu link istifadə edilə bilməz'),
    ('taken', 'Bu link artıq tutulub'),
  ]) {
    testWidgets('reason $reason → its text, no save', (t) async {
      await open(t, (s) async => (200, _answer(s, reason: reason)));
      await type(t, 'basqa');
      expect(find.text(text), findsOneWidget);
      expect(canSave(t), isFalse);
      await drain(t);
    });
  }

  for (final slug in ['al', '-ali', 'ali-', 'ali--m', '-', 'a' * 31]) {
    testWidgets('«$slug» → the format text at once, no request', (t) async {
      final fake = await open(t, (s) async => (200, _answer(s)));
      final before = fake.requests.length;
      await t.enterText(find.byType(TextField), slug);
      await t.pump();
      expect(find.text(_invalidText), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await settle(t);
      expect(fake.requests, hasLength(before));
      expect(canSave(t), isFalse);
      await drain(t);
    });
  }

  for (final slug in ['ali', '1-a', 'a-b-c', 'a' * 30]) {
    testWidgets('«$slug» is asked and can be saved', (t) async {
      final fake = await open(t, (s) async => (200, _answer(s)));
      await type(t, slug);
      expect(fake.requests.last.uri.queryParameters, {'slug': slug});
      expect(canSave(t), isTrue);
      await drain(t);
    });
  }

  testWidgets('a wrong format drops the check that was waiting', (t) async {
    final fake = await open(t, (s) async => (200, _answer(s)));
    final before = fake.requests.length;
    await t.enterText(find.byType(TextField), 'ali');
    await t.pump(const Duration(milliseconds: 100));
    await type(t, 'ali-');
    expect(fake.requests, hasLength(before));
    expect(find.text(_invalidText), findsOneWidget);
    await drain(t);
  });

  const generic = 'Xəta baş verdi. Yenidən cəhd edin';
  for (final (what, reply, text) in <(String, (int, Object)?, String)>[
    ('no answer', null, 'İnternet bağlantısı yoxdur'),
    ('400', (400, err('VALIDATION_ERROR')), generic),
    ('429', (429, err('RATE_LIMITED')), 'Çox sayda sorğu. Sonra yenidən cəhd edin'),
    ('500', (500, err('INTERNAL')), generic),
    ('no «available»', (200, <String, Object>{}), generic),
    ('an unknown reason', (200, _answer('x', reason: 'new_rule')), generic),
  ]) {
    testWidgets('the check fails ($what) → the error, no save; the next edit '
        'checks again', (t) async {
      await open(t, (s) async {
        if (s == 'yeni-link') return (200, _answer(s));
        if (reply == null) {
          throw DioException.connectionError(
              requestOptions: RequestOptions(), reason: 'offline');
        }
        return reply;
      });
      await type(t, 'basqa');
      expect(find.text(text), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(canSave(t), isFalse);
      await type(t, 'yeni-link');
      expect(find.text(text), findsNothing);
      expect(canSave(t), isTrue);
      await drain(t);
    });
  }

  testWidgets('back online → a check that failed runs again by itself, once; '
      'a finished one does not (TECH-76)', (t) async {
    var offline = true;
    final fake = await open(t, (s) async {
      if (offline) {
        throw DioException.connectionError(
            requestOptions: RequestOptions(), reason: 'offline');
      }
      return (200, _answer(s));
    });
    final flag = ProviderScope.containerOf(t.element(find.byType(TextField)))
        .read(offlineProvider.notifier);
    int asked() => fake.requests
        .where((r) => r.uri.queryParameters['slug'] == 'yeni-link')
        .length;
    Future<void> comeBack() async {
      flag.state = true;
      await t.pump();
      flag.state = false;
      await settle(t);
    }

    await type(t, 'yeni-link');
    expect(find.text('İnternet bağlantısı yoxdur'), findsOneWidget);
    expect((asked(), canSave(t)), (1, false));

    offline = false;
    await comeBack();
    expect(find.text('İnternet bağlantısı yoxdur'), findsNothing);
    expect((asked(), canSave(t)), (2, true));

    await comeBack();
    expect(asked(), 2);
    await drain(t);
  });

  testWidgets('a late answer about the old text does not unlock the new one',
      (t) async {
    final first = Completer<(int, Object)>();
    await open(t, (s) async =>
        s == 'birinci' ? await first.future : (200, _answer(s, reason: 'taken')));
    await type(t, 'birinci');
    await type(t, 'ikinci');
    expect(canSave(t), isFalse);
    first.complete((200, _answer('birinci')));
    await settle(t);
    expect(canSave(t), isFalse);
    expect(find.text('Bu link artıq tutulub'), findsOneWidget);
    await drain(t);
  });

  for (final (code, status, text) in [
    ('SLUG_INVALID', 400, _invalidText),
    ('SLUG_RESERVED', 400, 'Bu link istifadə edilə bilməz'),
    ('SLUG_TAKEN', 409, 'Bu link artıq tutulub'),
    ('SLUG_CHANGE_LIMIT', 429, 'Linki 30 gündə 3 dəfədən çox dəyişmək olmaz'),
    ('RATE_LIMITED', 429, 'Çox sayda sorğu. Sonra yenidən cəhd edin'),
    ('VALIDATION_ERROR', 400, generic),
  ]) {
    testWidgets('save: $code → its text, the sheet stays', (t) async {
      final fake = await open(t, (s) async => (200, _answer(s)));
      await type(t, 'yeni-link');
      fake.write = Completer()..complete((status, err(code)));
      await t.tap(find.widgetWithText(FilledButton, 'Saxla'));
      await settle(t);
      expect(find.text(text), findsOneWidget);
      expect(find.text('yeni-link'), findsOneWidget);
      await drain(t);
    });
  }

  testWidgets('TECH-73 C-1, C-2, C-3: the limit hint', (t) async {
    const limit = 'Linki 30 gündə 3 dəfədən çox dəyişmək olmaz';
    final fake = await open(t,
        (s) async => (200, _answer(s, reason: s == 'basqa' ? 'taken' : null)));
    Color? color() => t.widget<Text>(find.text(limit)).style!.color;
    final secondary = t.element(find.byType(TextField)).tokens.textSecondary;
    expect(find.text(limit), findsOneWidget);
    expect(color(), secondary);

    await type(t, 'basqa');
    expect(find.text('Bu link artıq tutulub'), findsOneWidget);
    expect(color(), secondary);

    await type(t, 'yeni-link');
    fake.write = Completer()..complete((429, err('SLUG_CHANGE_LIMIT')));
    await t.tap(find.widgetWithText(FilledButton, 'Saxla'));
    await settle(t);
    expect(find.text(limit), findsOneWidget);
    expect(color(), t.element(find.byType(TextField)).tokens.statusError);

    // TECH-175 item 5 replaces C-3 after a refusal: it stays, still red.
    await type(t, 'yeni-link-2');
    expect(find.text(limit), findsOneWidget);
    expect(color(), t.element(find.byType(TextField)).tokens.statusError);
    await drain(t);
  });

  for (final (width, lang, lines) in [
    (375.0, 'az', 2),
    (375.0, 'ru', 2),
    (375.0, 'en', 2),
    (320.0, 'az', 3),
    (320.0, 'ru', 3),
    (320.0, 'en', 2),
  ]) {
    testWidgets('the format text, $width pt, $lang: whole, $lines lines',
        (t) async {
      await pumpAuth(t, bookingBackend(meInitial: readyMe),
          home: const OnlineBookingScreen(),
          size: Size(width, 640),
          locale: Locale(lang));
      // The bundled Inter, not the square test font.
      await t.runAsync(() => GoogleFonts.pendingFonts());
      await settle(t);
      await t.ensureVisible(find.byKey(const Key('slug_edit_btn')));
      await t.tap(find.byKey(const Key('slug_edit_btn')));
      await settle(t);
      await type(t, 'ali--m');
      final text = find.text(
          lookupAppLocalizations(Locale(lang)).slug_invalid);
      final p = t.renderObject<RenderParagraph>(
          find.descendant(of: text, matching: find.byType(RichText)));
      expect(p.didExceedMaxLines, isFalse);
      expect(p.size.height / 18, lines);
      expect(t.takeException(), isNull);
      await drain(t);
    });
  }

  for (final lang in ['az', 'ru', 'en']) {
    testWidgets('TECH-73 L-1: 320×568 with the keyboard, $lang: the hint and '
        '«Saxla» are reachable', (t) async {
      await pumpAuth(t, bookingBackend(meInitial: readyMe),
          home: const OnlineBookingScreen(),
          size: const Size(320, 568),
          locale: Locale(lang));
      await t.runAsync(() => GoogleFonts.pendingFonts());
      await settle(t);
      await t.ensureVisible(find.byKey(const Key('slug_edit_btn')));
      await t.tap(find.byKey(const Key('slug_edit_btn')));
      await settle(t);
      t.view.viewInsets = const FakeViewPadding(bottom: 253);
      await type(t, 'ali--m');
      expect(t.takeException(), isNull);
      final l = lookupAppLocalizations(Locale(lang));
      for (final f in [
        find.text(l.err_slug_limit),
        find.widgetWithText(FilledButton, l.save),
      ]) {
        await t.ensureVisible(f);
        await settle(t);
        expect(f.hitTestable(), findsOneWidget);
      }
      await drain(t);
    });
  }
}
