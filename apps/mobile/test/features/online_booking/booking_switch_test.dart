// TECH-102: «Online qeyd» keeps its place when booking is switched off; the
// switch row is visible in all four states and says what the client sees.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/l10n/app_localizations.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/features/online_booking/domain/online_booking_providers.dart';
import 'package:sheasy/features/online_booking/presentation/online_booking_screen.dart';
import 'package:sheasy/features/online_booking/presentation/widgets/buffer_picker.dart';
import 'package:sheasy/features/online_booking/presentation/widgets/share_link_card.dart';

import '../../core/api/fake_backend.dart';
import '../../core/widgets/visual_check.dart';
import '../auth/auth_harness.dart';
import 'online_booking_harness.dart';

const _title = 'Online qeyd qəbulu';
const _off = 'Söndürülüb. Linki açan müştəri «Usta hazırda online qeyd qəbul '
    'etmir» yazısını görür';
const _wait = 'Siyahını tamamlayanda qeyd qəbulu başlayacaq';
const _offMissing =
    'Söndürülüb. Qeyd qəbul etmək üçün siyahını tamamlayın və qəbulu aktiv edin';
const _checklist = 'Online qeyd üçün tamamlayın';
const _oldStep = 'Online qeydi aktiv edin';
const _services = 'Ən azı 1 xidmət əlavə edin';
const _hours = 'İş saatlarını təyin edin';
const _phoneStep = 'Telefon nömrənizi yazın';
const _schedule = 'İş qrafiki';
const _url = 'https://sheasy.az/ali-m';

/// What the server holds; readiness is computed like `ProfileService.missing`.
class _Server {
  _Server({this.steps = const [], this.enabled = true, this.url = _url});

  List<String> steps;
  bool enabled;
  final String url;
  int buffer = 0;
  String? phone = '+994501234567';

  /// Replaces the answer of the next PATCH.
  Future<(int, Object)> Function(Map<String, Object?> body)? patch;

  /// Holds the answers of GET /v1/me; they say what was true when asked.
  Completer<void>? reread;

  MeResponse get me => readyMe.copyWith(
        profile: readyMe.profile.copyWith(
            bookingEnabled: enabled,
            bufferMinutes: buffer,
            contactPhone: phone,
            publicUrl: url),
        bookingReadiness: BookingReadiness(
            ready: steps.isEmpty && enabled,
            missing: [...steps, if (!enabled) 'booking_disabled']),
      );

  late final fake = FakeBackend((o) async {
    switch ('${o.method} ${o.uri.path}') {
      case 'GET /v1/me':
        final now = meJson(me);
        await reread?.future;
        return (200, now);
      case 'PATCH /v1/me/profile':
        final body = Map<String, Object?>.from(o.data as Map);
        final p = patch;
        patch = null;
        if (p != null) return p(body);
        apply(body);
        return (200, meJson(me));
      case 'GET /v1/services':
        return (200, {'items': <Object>[]});
    }
    return (404, err('NOT_FOUND'));
  });

  void apply(Map<String, Object?> body) {
    enabled = body['bookingEnabled'] as bool? ?? enabled;
    buffer = body['bufferMinutes'] as int? ?? buffer;
    if (body['contactPhone'] case final String p) {
      phone = p;
      steps = [...steps]..remove('contact_phone');
    }
  }

  List<Map> get patches => [
        for (final r in fake.requests)
          if (r.method == 'PATCH') r.data as Map
      ];
}

Future<_Server> _open(WidgetTester t, _Server s,
    {Size size = const Size(390, 1600),
    Locale locale = const Locale('az'),
    bool dark = true}) async {
  await pumpAuth(t, s.fake,
      home: const OnlineBookingScreen(),
      size: size,
      locale: locale,
      dark: dark);
  await settle(t);
  return s;
}

Finder get _switch => find.byType(Switch);
bool _on(WidgetTester t) => t.widget<Switch>(_switch).value;

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.tap(f);
  await settle(t);
}

/// The link part of the screen, top to bottom.
List<Finder> get _linkPart => [
      find.byType(ShareLinkCard),
      find.byKey(const Key('slug_edit_btn')),
      find.text('Kopyala'),
      find.text('+994 50 123-45-67'),
      _switch,
      find.byType(BufferPicker),
      find.text(_schedule),
    ];

void _expectStepsView(WidgetTester t) {
  expect(find.text(_checklist), findsOneWidget);
  expect(find.byType(ShareLinkCard), findsNothing);
  expect(find.byType(BufferPicker), findsNothing);
  expect(find.text(_schedule), findsNothing);
  expect(find.text(_oldStep), findsNothing);
  expect(_switch, findsOneWidget);
}

void main() {
  testWidgets('AC1: no steps, on — link, phone, switch without a caption, '
      'buffer, schedule', (t) async {
    await _open(t, _Server());
    for (final f in _linkPart) {
      expect(f, findsOneWidget);
    }
    expect(find.text('Paylaş'), findsOneWidget);
    expect(find.text(_title), findsOneWidget);
    expect(_on(t), isTrue);
    for (final text in [_off, _wait, _offMissing, _checklist, _oldStep]) {
      expect(find.text(text), findsNothing);
    }
    await drain(t);
  });

  testWidgets('AC2: switched off — everything stays where it was, the caption '
      'says what the client sees', (t) async {
    final s = await _open(t, _Server());
    final before = [for (final f in _linkPart) t.getTopLeft(f).dy];
    expect(before, [...before]..sort());

    await _tap(t, _switch);
    expect(s.patches.single, {'bookingEnabled': false});
    expect(_on(t), isFalse);
    expect(find.text(_off), findsOneWidget);
    expect(find.text('Paylaş'), findsOneWidget);
    expect(find.text(_checklist), findsNothing);
    final after = [for (final f in _linkPart) t.getTopLeft(f).dy];
    expect(after, [...after]..sort());
    // Down to the switch nothing moved.
    expect(after.take(4), before.take(4));
    await drain(t);
  });

  testWidgets('AC3: off — copy, the pencil and the buffer work', (t) async {
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    });
    final s = await _open(t, _Server(enabled: false));
    await _tap(t, find.text('Kopyala'));
    expect(copied, _url);
    await _tap(t, find.text('10 dəq'));
    expect(s.patches.single, {'bufferMinutes': 10});
    expect(t.widget<BufferPicker>(find.byType(BufferPicker)).value, 10);
    expect(_on(t), isFalse);
    await _tap(t, find.byKey(const Key('slug_edit_btn')));
    expect(find.text('Linki dəyiş'), findsOneWidget);
    await drain(t);
  });

  testWidgets('AC4: two steps, on — the list and the switch only', (t) async {
    await _open(t, _Server(steps: ['services', 'working_hours']));
    _expectStepsView(t);
    expect(find.text(_services), findsOneWidget);
    expect(find.text(_hours), findsOneWidget);
    expect(find.text(_wait), findsOneWidget);
    expect(_on(t), isTrue);
    expect(t.getTopLeft(find.text(_hours)).dy,
        lessThan(t.getTopLeft(find.text(_title)).dy));
    await drain(t);
  });

  testWidgets('AC5: one step, off — turning on keeps the step', (t) async {
    final s = await _open(t, _Server(steps: ['services'], enabled: false));
    _expectStepsView(t);
    expect(find.text(_services), findsOneWidget);
    expect(find.text(_offMissing), findsOneWidget);
    expect(_on(t), isFalse);

    await _tap(t, _switch);
    expect(s.patches.single, {'bookingEnabled': true});
    expect(find.text(_wait), findsOneWidget);
    expect(find.text(_offMissing), findsNothing);
    _expectStepsView(t);
    await drain(t);
  });

  testWidgets('AC6: the last step done while off — stays off', (t) async {
    final s = await _open(
        t,
        _Server(steps: ['contact_phone'], enabled: false)..phone = null,
        size: const Size(390, 844));
    await _tap(t, find.text(_phoneStep));
    await t.enterText(find.byType(TextField).at(1), '501234567');
    await t.pump();
    await _tap(t, find.text('Saxla'));
    await settle(t);

    expect(find.byType(ShareLinkCard), findsOneWidget);
    expect(find.text(_off), findsOneWidget);
    expect(_on(t), isFalse);
    expect(s.enabled, isFalse);
    expect(s.patches.where((p) => p.containsKey('bookingEnabled')), isEmpty);
    await drain(t);
  });

  for (final (lang, old) in [
    ('az', _oldStep),
    ('ru', 'Включите онлайн-запись'),
    ('en', 'Turn on online booking'),
  ]) {
    for (final enabled in [true, false]) {
      for (final steps in [<String>[], ['services']]) {
        testWidgets('AC7: no «turn on» step ($lang, on: $enabled, $steps)',
            (t) async {
          await _open(t, _Server(steps: steps, enabled: enabled),
              locale: Locale(lang));
          expect(find.text(old), findsNothing);
          expect(find.text('booking_disabled'), findsNothing);
          await drain(t);
        });
      }
    }
  }

  for (final (what, text) in [('title', _title), ('caption', _off)]) {
    testWidgets('AC8: a tap on the $what toggles', (t) async {
      final s = await _open(t, _Server(enabled: false));
      await _tap(t, find.text(text));
      expect(s.patches.single, {'bookingEnabled': true});
      expect(_on(t), isTrue);
      await drain(t);
    });
  }

  testWidgets('AC9: two taps in one frame, then one before the answer: one '
      'PATCH, the switch looks the same', (t) async {
    final gate = Completer<void>();
    final s = await _open(t, _Server());
    s.patch = (body) async {
      await gate.future;
      s.apply(body);
      return (200, meJson(s.me));
    };
    await t.tap(find.text(_title));
    await t.tap(find.text(_title));
    await t.pump(const Duration(milliseconds: 100));
    await t.tap(_switch);
    await t.pump(const Duration(milliseconds: 100));
    expect(s.patches, hasLength(1));
    expect(_on(t), isTrue);
    expect(t.widget<Switch>(_switch).onChanged, isNotNull);
    gate.complete();
    await settle(t);
    expect(_on(t), isFalse);
    expect(s.patches, hasLength(1));
    await drain(t);
  });

  // One change at a time (rule 8; TECH-114, line 16 for the break).
  for (final (what, button, key) in [
    ('switch', _title, 'bookingEnabled'),
    ('break', '10 dəq', 'bufferMinutes'),
  ]) {
    Future<void> pull(WidgetTester t) async {
      await t.fling(find.byType(ListView), const Offset(0, 400), 1000);
      await settle(t);
    }

    testWidgets('$what: a re-read that answers during its request does not let '
        'a second one out', (t) async {
      final gate = Completer<void>();
      final s = await _open(t, _Server(), size: const Size(390, 844));
      s.patch = (body) async {
        await gate.future;
        s.apply(body);
        return (200, meJson(s.me));
      };
      await _tap(t, find.text(button));
      final before = s.fake.requests.length;
      await pull(t);
      expect(s.fake.requests.length, before + 1);
      await _tap(t, find.text(_title));
      await _tap(t, find.text('15 dəq'));
      expect(s.patches.single.keys, [key]);
      gate.complete();
      await settle(t);
      await _tap(t, find.text(button));
      expect(s.patches, hasLength(2));
      await drain(t);
    });

    testWidgets('$what: a tap during a re-read is not taken: the older answer '
        'would put it back', (t) async {
      final s = await _open(t, _Server(), size: const Size(390, 844));
      s.reread = Completer();
      await pull(t);
      await _tap(t, find.text(button));
      expect(s.patches, isEmpty);
      s.reread!.complete();
      await settle(t);
      await _tap(t, find.text(button));
      expect(s.patches.single.keys, [key]);
      await drain(t);
    });
  }

  // AC9б (TECH-124): a slow request is seen, a fast one is not.
  group('a profile request in flight', () {
    ProfileNotifier notifier(WidgetTester t) => ProviderScope.containerOf(
            t.element(find.byType(OnlineBookingScreen)))
        .read(profileNotifierProvider.notifier);
    const ms = Duration(milliseconds: 1);

    /// How strongly the switch row and the break block are painted now.
    List<double> opacity(WidgetTester t) => [
          for (final f in [_switch, find.byType(BufferPicker)])
            t
                .widget<FadeTransition>(find.descendant(
                    of: find.ancestor(
                        of: f, matching: find.byType(AnimatedOpacity)),
                    matching: find.byType(FadeTransition)))
                .opacity
                .value
        ];

    void expectEnabled(WidgetTester t, bool enabled) {
      expect(
          t.getSemantics(
              find.ancestor(of: _switch, matching: find.byType(MergeSemantics))),
          containsSemantics(
              hasToggledState: true,
              isEnabled: enabled,
              hasTapAction: enabled));
      expect(
          t.getSemantics(find.text('10 dəq')),
          containsSemantics(
              label: '10 dəq',
              isButton: true,
              isEnabled: enabled,
              hasTapAction: enabled));
    }

    for (final what in ['save', 're-read']) {
      Future<(_Server, Completer<void>)> start(WidgetTester t) async {
        final gate = Completer<void>();
        final s = await _open(t, _Server());
        if (what == 'save') {
          s.patch = (body) async {
            await gate.future;
            s.apply(body);
            return (200, meJson(s.me));
          };
          await t.tap(_switch);
        } else {
          s.reread = gate;
          unawaited(notifier(t).refresh());
        }
        await t.pump();
        return (s, gate);
      }

      testWidgets('$what: half pale after 300 ms, disabled, then back',
          (t) async {
        final handle = t.ensureSemantics();
        final (_, gate) = await start(t);
        await t.pump(ms * 290);
        expect(opacity(t), [1, 1]);
        expectEnabled(t, true);
        await t.pump(ms * 20);
        expectEnabled(t, false);
        await t.pump(ms * 75);
        expect(opacity(t), everyElement(inExclusiveRange(0.5, 1)));
        await t.pump(ms * 75);
        expect(opacity(t), [0.5, 0.5]);
        gate.complete();
        await settle(t);
        expect(opacity(t), [1, 1]);
        expectEnabled(t, true);
        handle.dispose();
        await drain(t);
      });

      testWidgets('$what: answered in 200 ms — nothing blinks', (t) async {
        final (_, gate) = await start(t);
        for (var i = 0; i < 40; i++) {
          if (i == 10) gate.complete();
          await t.pump(ms * 20);
          expect(opacity(t), [1, 1], reason: '${i * 20} ms');
        }
        await drain(t);
      });

      testWidgets('$what: a tap before 300 ms sends nothing', (t) async {
        final (s, gate) = await start(t);
        await t.pump(ms * 100);
        final before = s.patches.length;
        await t.tap(find.text(_title));
        await t.tap(find.text('10 dəq'));
        await t.pump(ms * 100);
        expect(s.patches, hasLength(before));
        gate.complete();
        await settle(t);
        expect(s.patches, hasLength(before));
        await drain(t);
      });
    }

    testWidgets('a re-read answered first does not end the paleness of a save',
        (t) async {
      final gate = Completer<void>();
      final s = await _open(t, _Server());
      s.patch = (body) async {
        await gate.future;
        s.apply(body);
        return (200, meJson(s.me));
      };
      await _tap(t, _switch);
      expect(opacity(t), [0.5, 0.5]);
      unawaited(notifier(t).refresh());
      await settle(t);
      expect(opacity(t), [0.5, 0.5]);
      gate.complete();
      await settle(t);
      expect(opacity(t), [1, 1]);
      await drain(t);
    });

    testWidgets('steps left: the switch row pales too', (t) async {
      final s = await _open(t, _Server(steps: ['services']));
      s.reread = Completer();
      unawaited(notifier(t).refresh());
      await settle(t);
      expect(t.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity, 0.5);
      s.reread!.complete();
      await drain(t);
    });
  });

  Future<(int, Object)> offline(Map _) => throw DioException.connectionError(
      requestOptions: RequestOptions(), reason: 'offline');

  for (final (failure, patch, message) in [
    (
      '500',
      (Map _) async => (500, err('INTERNAL') as Object),
      'Xəta baş verdi. Yenidən cəhd edin'
    ),
    (
      '429',
      (Map _) async => (429, err('RATE_LIMITED') as Object),
      'Çox sayda sorğu. Sonra yenidən cəhd edin'
    ),
    ('offline', offline, 'İnternet bağlantısı yoxdur'),
  ]) {
    testWidgets('AC10: $failure — message, nothing moves; the next tap saves',
        (t) async {
      final s = await _open(t, _Server());
      s.patch = patch;
      await _tap(t, find.text(_title));
      expect(find.widgetWithText(SnackBar, message), findsOneWidget);
      expect(_on(t), isTrue);
      expect(find.text(_off), findsNothing);
      expect(find.byType(ShareLinkCard), findsOneWidget);

      await _tap(t, find.text(_title));
      expect(_on(t), isFalse);
      expect(find.text(_off), findsOneWidget);
      await drain(t);
    });
  }

  testWidgets('AC11: saved, the answer lost — the screen shows the server',
      (t) async {
    final s = await _open(t, _Server(steps: ['services']));
    s.patch = (body) {
      s.apply(body);
      return offline(body);
    };
    await _tap(t, _switch);
    expect(_on(t), isFalse);
    expect(find.text(_offMissing), findsOneWidget);
    await drain(t);
  });

  // AC14: a 30-character address is the longest the server allows.
  const long = 'https://sheasy.az/mmmmmmmmmm-mmmmmmmmmmmmmmmmmmm';
  for (final lang in ['az', 'ru', 'en']) {
    for (final width in [320.0, 393.0]) {
      for (final scale in [1.0, 2.0]) {
        for (final dark in [false, true]) {
          testWidgets('AC14: nothing cut ($lang, $width, ×$scale, dark: $dark)',
              (t) async {
            useTextScale(t, scale);
            for (final enabled in [true, false]) {
              for (final steps in [
                <String>[],
                ['display_name', 'services']
              ]) {
                await t.pumpWidget(const SizedBox());
                await _open(
                    t, _Server(steps: steps, enabled: enabled, url: long),
                    size: Size(width, 2400), locale: Locale(lang), dark: dark);
                await loadInter(t);
                expect(t.takeException(), isNull);
                final screen = find.byType(ListView);
                if (steps.isNotEmpty) {
                  expectNotCut(t, screen);
                  continue;
                }
                final card = find.byType(ShareLinkCard);
                final link = find.text(long);
                expect(t.widget<Text>(link).overflow, isNull);
                expect(t.widget<Text>(link).maxLines, isNull);
                expectNotCut(t, card);
                final l = lookupAppLocalizations(Locale(lang));
                for (final label in [l.ob_copy, l.ob_share]) {
                  final text = find.text(label);
                  expectOneLineInside(t, text,
                      find.ancestor(of: text, matching: find.byType(InkWell)));
                }
                expectNotCut(
                    t,
                    find
                        .ancestor(of: _switch, matching: find.byType(InkWell))
                        .first);
                Finder button(int i) => find
                    .descendant(of: card, matching: find.byType(InkWell))
                    .at(i);
                expect(find.descendant(of: card, matching: find.byType(InkWell)),
                    findsNWidgets(2));
                final copy = t.getRect(button(0));
                final share = t.getRect(button(1));
                if (scale == 1) {
                  expect(share.top, copy.top);
                  expect(share.left, copy.right + 8);
                  expect(copy.height, 56);
                } else {
                  expect(share.top, copy.bottom + 8);
                  expect(share.width, copy.width);
                  expect(copy.width, t.getSize(card).width - 34);
                  expect(copy.height, greaterThanOrEqualTo(56));
                }
              }
            }
            await drain(t);
          });
        }
      }
    }
  }

  testWidgets('AC15: the row is one node with the switch state, title and '
      'caption; 56 high at least', (t) async {
    final handle = t.ensureSemantics();
    await _open(t, _Server(enabled: false), size: const Size(390, 844));
    final row =
        find.ancestor(of: _switch, matching: find.byType(MergeSemantics));
    expect(
        t.getSemantics(row),
        matchesSemantics(
          label: '$_title\n$_off',
          hasToggledState: true,
          isToggled: false,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ));
    expect(t.getSize(row).height, greaterThanOrEqualTo(56));
    expect(t.getSize(row).width, 350);

    await _tap(t, row);
    expect(t.getSemantics(row).label, _title);
    expect(t.getSize(row).height, 56);
    handle.dispose();
    await drain(t);
  });
}
