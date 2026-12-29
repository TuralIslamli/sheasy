// TECH-168: a screen that did not load shows the shared error card at the top.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/features/clients/presentation/client_detail_screen.dart';
import 'package:sheasy/features/onboarding/presentation/hours_step.dart';
import 'package:sheasy/features/online_booking/presentation/online_booking_screen.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';
import 'package:sheasy/features/settings/presentation/account_email_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../core/api/fake_backend.dart';
import '../core/widgets/visual_check.dart';
import '../test_me.dart';
import 'auth/auth_harness.dart';
import 'clients/clients_test.dart' show client;
import 'online_booking/online_booking_harness.dart' show meJson;

const _me = '/v1/me', _client = '/v1/clients/c1';

/// The screen, the request it needs, the gap from its header to the card and
/// what it shows when loaded.
final _screens = <String, (Widget, String, double, Finder)>{
  'client card': (
    const ClientDetailScreen(clientId: 'c1'),
    _client,
    AppSpace.s2,
    find.text('Leyla')
  ),
  'online booking': (
    const OnlineBookingScreen(),
    _me,
    AppSpace.screenX,
    find.byType(Switch)
  ),
  'profile': (
    const ProfileEditScreen(),
    _me,
    AppSpace.screenX,
    find.byType(TextField)
  ),
  'account e-mail': (
    const AccountEmailScreen(),
    _me,
    AppSpace.screenX,
    find.text(onboardedMe.email)
  ),
};

/// [how] fails the first GET of the screen; null: everything is there.
class _Api {
  _Api(this.how);
  String? how;

  late final fake = FakeBackend((o) async {
    switch (how) {
      case '500':
        return (500, err('INTERNAL'));
      case '429':
        return (429, err('RATE_LIMITED'));
      case 'offline':
        throw DioException.connectionError(requestOptions: o, reason: 'x');
    }
    return switch (o.uri.path) {
      _me => (200, meJson(onboardedMe)),
      _client => (200, client('c1', 'Leyla')),
      '$_client/appointments' => (
          200,
          {'items': <Object>[], 'page': 0, 'size': 100, 'totalItems': 0}
        ),
      _ => (200, {'items': <Object>[]}),
    };
  });
}

Future<void> _open(WidgetTester t, _Api api, Widget home,
    {String lang = 'az',
    double width = 393,
    double height = 852,
    double scale = 1,
    bool dark = false}) async {
  useTextScale(t, scale);
  await pumpAuth(t, api.fake,
      home: home,
      dark: dark,
      locale: Locale(lang),
      size: Size(width, height),
      overrides: [
        // The real one: the screens of the account load it.
        meProvider.overrideWith((ref) => apiCall(() async {
              final r = await ref
                  .watch(apiClientProvider)
                  .get<Map<String, dynamic>>(_me);
              return MeResponse.fromJson(r.data!);
            })),
      ]);
  await loadInter(t);
  await settle(t);
}

/// Every line of [text] has its middle in the middle of [box]; returns how many.
int _centredLines(WidgetTester t, Finder text, Rect box) {
  final p = t.renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)));
  final s = p.text.toPlainText();
  final lines = <int, Rect>{};
  for (var i = 0; i < s.length; i++) {
    if (s[i] == ' ') continue;
    final b = p
        .getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + 1))
        .single
        .toRect()
        .shift(p.localToGlobal(Offset.zero));
    lines.update(b.top.round(), (r) => r.expandToInclude(b), ifAbsent: () => b);
  }
  for (final r in lines.values) {
    expect(r.center.dx, closeTo(box.center.dx, 1), reason: '«$s» $r');
  }
  return lines.length;
}

void _expectCard(WidgetTester t, String title, String retry, double top,
    double width, {required bool dark}) {
  final card = t.getRect(find.byType(StateMessage));
  final header = find.byType(AppBar);
  final from = header.evaluate().isEmpty ? 56.0 : t.getRect(header).bottom;
  expect(card.top, from + top);
  expect((card.left, card.right), (20, width - 20));

  final text = t.getRect(find.text(title));
  expect(text.left, greaterThanOrEqualTo(44));
  expect(text.right, lessThanOrEqualTo(width - 44));
  _centredLines(t, find.text(title), card);

  final icon = find.descendant(
      of: find.byType(StateMessage), matching: find.byIcon(LucideIcons.wifiOff));
  expectIconCircle(t, icon, dark ? AppTokens.dark.statusError : AppTokens.light.statusError,
      dark ? AppTokens.dark.statusErrorSubtle : AppTokens.light.statusErrorSubtle,
      dark: dark, size: 64, iconSize: 28);
  final circle = t.getRect(
      find.ancestor(of: icon, matching: find.byType(Container)).first);
  expect(circle.top - card.top, 33); // with the border
  expect(text.top - circle.bottom, closeTo(16, .01));

  final button = t.getRect(find.bySubtype<FilledButton>());
  expect(find.ancestor(of: find.text(retry), matching: find.bySubtype<FilledButton>()),
      findsOneWidget);
  expect((button.left, button.right), (card.left + 25, card.right - 25));
  expect(button.height, greaterThanOrEqualTo(56));
  expect(button.top - text.bottom, closeTo(20, .01));
  expect(card.bottom - button.bottom, closeTo(33, .01));
  expect(find.bySubtype<TextButton>(), findsNothing);
  expectNotCut(t, find.byType(StateMessage));
  expect(t.takeException(), isNull);
}

void main() {
  setUpAll(initBakuTime);

  for (final MapEntry(key: name, value: (home, path, top, loaded))
      in _screens.entries) {
    for (final how in ['500', '429', 'offline']) {
      // «Onlayn qeyd» names only the missing network.
      String title(AppLocalizations l) => switch (how) {
            'offline' => l.err_network,
            '429' when name != 'online booking' => l.err_rate_limited_wait,
            _ => l.cal_error_title,
          };

      for (final lang in ['az', 'ru', 'en']) {
        for (final width in [320.0, 375.0, 393.0]) {
          testWidgets('168-AC1–AC3: $name, $how, $lang, $width', (t) async {
            final l = lookupAppLocalizations(Locale(lang));
            for (final scale in [1.0, 1.5, 2.0]) {
              for (final dark in [false, true]) {
                await _open(t, _Api(how), home,
                    lang: lang, width: width, scale: scale, dark: dark);
                _expectCard(t, title(l), l.retry, top, width, dark: dark);
                if (scale == 1 && width == 393 && how == '500') {
                  expect(t.getSize(find.byType(StateMessage)).height,
                      closeTo(245, 2));
                }
                await drain(t);
              }
            }
          });
        }
      }

      testWidgets('168-AC4: $name, $how: one request, then the data', (t) async {
        final l = lookupAppLocalizations(const Locale('az'));
        final api = _Api(how);
        await _open(t, api, home);
        expect(loaded, findsNothing);
        final before = api.fake.count(path);
        api.how = null;
        await t.tap(find.text(l.retry));
        await t.tap(find.text(l.retry), warnIfMissed: false);
        await settle(t);
        expect(api.fake.count(path), before + 1);
        expect(loaded, findsWidgets);
        expect(find.byType(StateMessage), findsNothing);
        await drain(t);
      });
    }

    testWidgets('168-AC1: $name: a card higher than the screen scrolls',
        (t) async {
      await _open(t, _Api('429'), home,
          lang: 'ru', width: 320, height: 400, scale: 2);
      expect(t.takeException(), isNull);
      double end() => t.getRect(find.byType(StateMessage)).bottom + 20;
      expect(end(), greaterThan(400));
      await t.dragFrom(const Offset(160, 200), const Offset(0, -900));
      await settle(t);
      expect(end(), lessThanOrEqualTo(400));
      await drain(t);
    });
  }

  testWidgets('168-AC5: first sign-in, the week did not load: 20 to the note',
      (t) async {
    await _open(
        t,
        _Api(null),
        HoursStep(
            onDone: () {},
            onBack: () {},
            saved: null,
            loadError: const ApiError('INTERNAL')));
    final note = find
        .ancestor(of: find.byIcon(LucideIcons.info), matching: find.byType(Container))
        .first;
    expect(t.getRect(note).top - t.getRect(find.byType(StateMessage)).bottom, 20);
    await drain(t);
  });

  for (final dark in [false, true]) {
    testWidgets('168-AC6: «Profil» scrolled: the header keeps its colour, '
        'dark: $dark', (t) async {
      await _open(t, _Api(null), const ProfileEditScreen(),
          height: 500, dark: dark);
      Color painted() => t
          .renderObjectList<RenderPhysicalModel>(find.descendant(
              of: find.byType(AppBar), matching: find.byType(PhysicalModel)))
          .first
          .color;
      final screen = (dark ? AppTokens.dark : AppTokens.light).bgScreen;
      expect(painted(), screen);
      final top = t.getTopLeft(find.byType(TextField).first).dy;
      await t.drag(find.byType(TextField).first, const Offset(0, -300));
      await settle(t);
      expect(t.getTopLeft(find.byType(TextField, skipOffstage: false).first).dy,
          lessThan(top));
      expect(painted(), screen);
      await drain(t);
    });
  }

  testWidgets('168-AC7: both lines of the button are centred', (t) async {
    for (final lang in ['az', 'ru', 'en']) {
      final l = lookupAppLocalizations(Locale(lang));
      await _open(t, _Api('500'), const ProfileEditScreen(),
          lang: lang, width: 320, scale: 2);
      final label = find.text(l.retry);
      final lines = _centredLines(t, label, t.getRect(label));
      if (lang == 'az') expect(lines, 2);
      await drain(t);
    }
  });
}
