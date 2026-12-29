// TECH-116: on the screens an unreadable answer is the usual «error_generic»:
// no endless spinner, what was typed stays, the action works again.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:pinput/pinput.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/widgets/primary_button.dart';
import 'package:sheasy/features/auth/presentation/email_code_screen.dart';
import 'package:sheasy/features/auth/presentation/email_entry_screen.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/calendar/presentation/widgets/price_sheet.dart';
import 'package:sheasy/features/clients/presentation/clients_screen.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/onboarding/presentation/name_step.dart';
import 'package:sheasy/features/onboarding/presentation/sector_step.dart';
import 'package:sheasy/features/onboarding/presentation/welcome_screen.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';
import 'package:sheasy/features/services/presentation/services_screen.dart';
import 'package:sheasy/features/settings/presentation/delete_account_screen.dart';

import '../core/api/fake_backend.dart';
import '../test_me.dart';
import 'auth/auth_harness.dart';
import 'calendar/appointments_harness.dart' show appt;
import 'clients/clients_test.dart' show client;

class _NoCache extends SecureCache {
  @override
  Future<Box<T>> open<T>(String name) async => throw HiveError('no cache');
  @override
  Future<void> wipe() async {}
}

final _noCache = [secureCacheProvider.overrideWithValue(_NoCache())];
const _generic = 'Xəta baş verdi. Yenidən cəhd edin';
const _notLoaded = 'Yüklənmədi';
const _notSaved = 'Saxlanmadı';
final _spinner = find.byType(CircularProgressIndicator);

/// [path] answers [bad] while it is set, then as the contract says.
class _Api {
  _Api(this.path, this.bad);

  final String path;
  Object? bad;

  late final fake = FakeBackend((o) async {
    if (bad != null && '${o.method} ${o.uri.path}' == path) return (200, bad!);
    return switch ('${o.method} ${o.uri.path}') {
      'POST /v1/auth/email/start' ||
      'POST /v1/me/deletion-code' =>
        (202, challenge),
      'GET /v1/me' || 'PATCH /v1/me/profile' => (200, onboardedMe.toJson()),
      'GET /v1/clients' => (
          200,
          {
            'items': [client('c1', 'Aysel')],
            'page': 0,
            'size': 20,
            'totalItems': 1
          }
        ),
      'GET /v1/services' => (
          200,
          {
            'items': [
              {
                'id': 's1',
                'name': 'Manikür',
                'durationMinutes': 30,
                'priceAmount': '10.00',
                'currency': 'AZN',
                'isActive': true,
                'publicVisible': true,
                'createdAt': '2026-12-01T00:00:00Z',
                'updatedAt': '2026-12-01T00:00:00Z',
              }
            ]
          }
        ),
      'GET /v1/appointments' => (200, {'items': [_visit]}),
      'PATCH /v1/appointments/a1' ||
      'POST /v1/appointments/a1/status' =>
        (200, _visit),
      _ => (404, err('NOT_FOUND')),
    };
  });
}

/// 2 December 2026, 10:00 in Baku.
final _clock = DateTime.utc(2026, 12, 2, 6);
final _visit = appt(
    id: 'a1',
    startsAt: '2026-12-02T05:00:00Z',
    endsAt: '2026-12-02T05:30:00Z',
    clientName: 'Aysel');

Future<void> _tap(WidgetTester t, String text) async {
  await t.ensureVisible(find.text(text).last);
  await t.tap(find.text(text).last);
  await settle(t);
}

void main() {
  for (final MapEntry(key: what, value: body) in offContract.entries) {
    group('200 with $what', () {
      // Screen, path, how to fill it, its button, what stays, what a good
      // answer opens (null: the form says it is done).
      for (final (name, path, home, fill, button, stays, done) in <(
        String,
        String,
        Widget,
        Future<void> Function(WidgetTester),
        String,
        Finder,
        Finder?
      )>[
        (
          'sign-in e-mail',
          'POST /v1/auth/email/start',
          const EmailEntryScreen(initialEmail: 'aynur@salon.az'),
          (_) async {},
          'Kodu göndər',
          find.text('aynur@salon.az'),
          find.byType(EmailCodeScreen)
        ),
        (
          'sectors',
          'PATCH /v1/me/profile',
          SectorStep(onDone: () => _done++),
          (t) => _tap(t, 'Bərbər'),
          'Davam et · 1 seçilib',
          find.text('1 seçilib'),
          null
        ),
        (
          'name',
          'PATCH /v1/me/profile',
          NameStep(onDone: (_) => _done++, onBack: () {}, initialName: 'Aynur'),
          (_) async {},
          'Davam et',
          find.widgetWithText(TextField, 'Aynur'),
          null
        ),
        (
          'welcome',
          'PATCH /v1/me/profile',
          const WelcomeScreen(),
          (_) async {},
          'Başlayaq',
          find.text('Başlayaq'),
          find.byType(MainShell)
        ),
        (
          'profile',
          'PATCH /v1/me/profile',
          Builder(
              builder: (context) => TextButton(
                  onPressed: () => Navigator.of(context)
                      .push(MaterialPageRoute<void>(
                          builder: (_) => const ProfileEditScreen()))
                      .then((_) => _done++),
                  child: const Text('open'))),
          (t) async {
            await _tap(t, 'open');
            await t.enterText(find.byType(TextField).first, 'Aynur');
          },
          'Saxla',
          find.widgetWithText(TextField, 'Aynur'),
          null
        ),
      ]) {
        testWidgets('AC3 $name: the text, no spinner; again → done', (t) async {
          _done = 0;
          final api = _Api(path, body);
          await pumpAuth(t, api.fake,
              home: home, size: const Size(390, 1200), overrides: _noCache);
          await fill(t);
          await settle(t, 2);
          await _tap(t, button);
          // The onboarding steps say it next to their «again» (TECH-163).
          expect(
              find.text(const {'sectors', 'name', 'welcome'}.contains(name)
                  ? _notSaved
                  : _generic),
              findsOneWidget);
          expect(_spinner, findsNothing);
          expect(stays, findsWidgets);
          expect(_done, 0);
          api.bad = null;
          // The onboarding steps have «again» in the message, which covers
          // their button; elsewhere it is the same button once it has gone.
          if (find.byType(SnackBarAction).evaluate().isEmpty) {
            await t.pump(const Duration(seconds: 6));
            await settle(t);
            await _tap(t, button);
          } else {
            await _tap(t, 'Yenidən cəhd et');
          }
          done == null ? expect(_done, 1) : expect(done, findsOneWidget);
          await drain(t);
        });
      }

      for (final (name, path, home, item) in [
        ('clients', 'GET /v1/clients', const Scaffold(body: ClientsScreen()), 'Aysel'),
        ('services', 'GET /v1/services', const ServicesScreen(), 'Manikür'),
        (
          'Home',
          'GET /v1/appointments',
          Scaffold(body: HomeScreen(clock: _clock)),
          'Aysel'
        ),
      ]) {
        testWidgets('AC4 $name: the error with retry; retry → the data',
            (t) async {
          final api = _Api(path, body);
          await pumpAuth(t, api.fake,
              home: home,
              size: const Size(390, 1600),
              overrides: _noCache);
          expect(find.textContaining(_notLoaded), findsOneWidget);
          expect(find.textContaining(item), findsNothing);
          api.bad = null;
          await _tap(t, 'Yenidən cəhd et');
          expect(find.textContaining(_notLoaded), findsNothing);
          expect(find.textContaining(item), findsWidgets);
          await drain(t);
        });
      }

      for (final complete in [true, false]) {
        testWidgets('AC5 price, complete: $complete: the error in the sheet, '
            'the price stays', (t) async {
          final api = _Api(
              complete
                  ? 'POST /v1/appointments/a1/status'
                  : 'PATCH /v1/appointments/a1',
              body);
          await _card(t, api, completed: !complete);
          await _tap(t, complete ? 'Tamamlandı' : 'Qiymət');
          await t.enterText(find.byType(TextField), '35');
          await t.pump();
          await t.tap(find.byType(PrimaryButton).last);
          await settle(t);
          final sheet = find.byType(PriceSheet);
          expect(find.descendant(of: sheet, matching: find.text(_generic)),
              findsOneWidget);
          expect(find.descendant(of: sheet, matching: find.text('35')),
              findsOneWidget);
          expect(_spinner, findsNothing);
          await drain(t);
        });
      }

      testWidgets('AC5 card: the error in the card', (t) async {
        final api = _Api('POST /v1/appointments/a1/status', body);
        await _card(t, api);
        await _tap(t, 'Gəlmədi');
        final card = find.byType(AppointmentDetailSheet);
        expect(card, findsOneWidget);
        expect(find.text(_generic), findsOneWidget);
        expect(_spinner, findsNothing);
        await drain(t);
      });
    });
  }

  for (final what in ['HTML', 'broken JSON']) {
    testWidgets('AC6: the account deletion gets $what → a refusal, nothing '
        'wiped', (t) async {
      final api = _Api('DELETE /v1/me', offContract[what]);
      final c = await pumpAuth(t, api.fake,
          home: const DeleteAccountScreen(),
          size: const Size(390, 1200),
          secure: {'sheasy_access_token': 'a', 'sheasy_refresh_token': 'r'});
      await _tap(t, 'Kodu göndər');
      await t.enterText(find.byType(Pinput), '123456');
      await settle(t);
      await _tap(t, 'Hesabı həmişəlik sil');
      expect(find.text(_generic), findsOneWidget);
      expect(find.byType(DeleteAccountScreen), findsOneWidget);
      expect(await c.read(sessionStoreProvider).refreshToken(), 'r');
      await drain(t);
    });
  }
}

int _done = 0;

Future<void> _card(WidgetTester t, _Api api, {bool completed = false}) async {
  if (completed) _visit['status'] = 'completed';
  addTearDown(() => _visit['status'] = 'scheduled');
  final range = DateRange(DateTime(2026, 12, 1), DateTime(2026, 12, 7));
  await pumpAuth(t, api.fake,
      size: const Size(390, 1200),
      overrides: _noCache,
      home: Scaffold(
        body: Consumer(builder: (context, ref, _) {
          final list = ref.watch(appointmentsProvider(range)).valueOrNull;
          return TextButton(
            onPressed: list == null
                ? null
                : () => showAppointmentDetail(context,
                    appointment: list.first, range: range, clock: _clock),
            child: const Text('open'),
          );
        }),
      ));
  await _tap(t, 'open');
}
