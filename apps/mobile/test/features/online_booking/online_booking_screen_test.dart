// ignore_for_file: lines_longer_than_80_chars

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/features/online_booking/presentation/online_booking_screen.dart';
import 'package:sheasy/features/online_booking/presentation/widgets/buffer_picker.dart';
import 'package:sheasy/features/online_booking/presentation/widgets/readiness_checklist.dart';
import 'package:sheasy/features/online_booking/presentation/widgets/share_link_card.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/api/fake_backend.dart';
import '../../core/widgets/unsaved_close.dart';
import '../auth/auth_harness.dart';
import 'online_booking_harness.dart';

void main() {
  group('OnlineBookingScreen —', () {
    // -----------------------------------------------------------------------
    // 1. Loading skeleton then ready state
    // -----------------------------------------------------------------------
    testWidgets('shows skeleton while loading, then ready state',
        (tester) async {
      // Delay the /v1/me response to observe the skeleton.
      final resolve = Completer<void>();
      final fake = FakeBackend((o) async {
        if (o.path == '/v1/me') {
          await resolve.future;
          return (200, meJson(readyMe));
        }
        return (404, err('NOT_FOUND'));
      });

      await pumpBookingScreen(tester, fake);

      // Skeleton visible before resolve
      expect(find.byType(ShareLinkCard), findsNothing);
      resolve.complete();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(ShareLinkCard), findsOneWidget);
    });

    // -----------------------------------------------------------------------
    // 2. Ready state: ShareLinkCard and phone line visible
    // -----------------------------------------------------------------------
    testWidgets('ready state shows ShareLinkCard and phone info', (tester) async {
      final fake = bookingBackend(
          meInitial: readyMe.copyWith(
              profile: readyMe.profile.copyWith(contactPhone: '+994501234567')));
      await pumpBookingScreen(tester, fake);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(ShareLinkCard), findsOneWidget);
      expect(find.text('https://sheasy.az/ali-m'), findsOneWidget);
      // phone shown label
      expect(find.textContaining('qeydiyyatdan'), findsOneWidget);
      expect(find.text('+994 50 123-45-67'), findsOneWidget);
    });

    // -----------------------------------------------------------------------
    // 3. Not ready: checklist shows the 4 steps (the switch is not one)
    // -----------------------------------------------------------------------
    testWidgets('not ready state shows ReadinessChecklist with 4 items',
        (tester) async {
      final fake = bookingBackend(meInitial: notReadyMe);
      await pumpBookingScreen(tester, fake);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(ReadinessChecklist), findsOneWidget);
      expect(find.byType(ShareLinkCard), findsNothing);
      // 4 checklist labels
      expect(find.text('Adınızı yazın'), findsOneWidget);
      expect(find.text('Telefon nömrənizi yazın'), findsOneWidget);
      expect(find.text('Ən azı 1 xidmət əlavə edin'), findsOneWidget);
      expect(find.text('İş saatlarını təyin edin'), findsOneWidget);
      expect(find.text('Online qeydi aktiv edin'), findsNothing);
      expect(find.byType(Switch), findsOneWidget);
    });

    // -----------------------------------------------------------------------
    // 4. Copy link calls Clipboard
    // -----------------------------------------------------------------------
    testWidgets('Copy button copies publicUrl to clipboard', (tester) async {
      String? clipboardContent;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            final data = call.arguments as Map;
            clipboardContent = data['text'] as String?;
          }
          return null;
        },
      );

      final fake = bookingBackend(meInitial: readyMe);
      await pumpBookingScreen(tester, fake);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.text('Kopyala'));
      await tester.pump();

      expect(clipboardContent, equals('https://sheasy.az/ali-m'));
    });

    // -----------------------------------------------------------------------
    // 5. bookingEnabled switch sends PATCH
    // -----------------------------------------------------------------------
    testWidgets('toggling the switch sends PATCH bookingEnabled', (tester) async {
      final fake = bookingBackend(
        meInitial: readyMe,
        afterPatch: readyMe.copyWith(
            profile: readyMe.profile.copyWith(bookingEnabled: false)),
      );
      await pumpBookingScreen(tester, fake);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.byType(Switch));
      await tester.pump(const Duration(milliseconds: 300));

      final patches = fake.requests
          .where((r) => r.path == '/v1/me/profile' && r.method == 'PATCH')
          .toList();
      expect(patches, isNotEmpty);
      final body = patches.first.data as Map;
      expect(body['bookingEnabled'], isFalse);
    });

    // -----------------------------------------------------------------------
    // 6. Buffer picker sends PATCH bufferMinutes
    // -----------------------------------------------------------------------
    testWidgets('selecting buffer sends PATCH bufferMinutes', (tester) async {
      final fake = bookingBackend(
        meInitial: readyMe,
        afterPatch:
            readyMe.copyWith(profile: readyMe.profile.copyWith(bufferMinutes: 10)),
      );
      await pumpBookingScreen(tester, fake);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(BufferPicker), findsOneWidget);
      // tap 10 dəq chip
      await tester.tap(find.text('10 dəq'));
      await tester.pump(const Duration(milliseconds: 300));

      final patches = fake.requests
          .where((r) => r.path == '/v1/me/profile' && r.method == 'PATCH')
          .toList();
      expect(patches, isNotEmpty);
      final body = patches.first.data as Map;
      expect(body['bufferMinutes'], equals(10));
    });
  });

  for (final lang in ['az', 'ru', 'en']) {
    testWidgets('TECH-151 AC9: only the chosen buffer chip is selected, $lang',
        (tester) async {
      final semantics = tester.ensureSemantics();
      MeResponse me(int m) =>
          readyMe.copyWith(profile: readyMe.profile.copyWith(bufferMinutes: m));
      await pumpAuth(
        tester,
        bookingBackend(meInitial: me(10), afterPatch: me(15)),
        home: const OnlineBookingScreen(),
        locale: Locale(lang),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      final l = lookupAppLocalizations(Locale(lang));
      void expectSelected(int minutes) {
        for (final v in BufferPicker.values) {
          final label = v == 0 ? l.buffer_none : l.duration_min(v);
          expect(
              tester.getSemantics(find.text(label)),
              containsSemantics(
                  label: label, isButton: true, isSelected: v == minutes),
              reason: label);
        }
      }

      expectSelected(10);
      await tester.ensureVisible(find.text(l.duration_min(15)));
      await tester.tap(find.text(l.duration_min(15)));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expectSelected(15);
      semantics.dispose();
    });
  }

  group('SlugEditSheet —', () {
    // -----------------------------------------------------------------------
    // 7. Slug available shows green check; taken shows error
    // -----------------------------------------------------------------------
    testWidgets('available slug shows success icon; taken shows error text',
        (tester) async {
      final fake = bookingBackend(
        meInitial: readyMe,
        slugAvail: availabilityResponse(false, reason: 'taken'),
      );
      await pumpBookingScreen(tester, fake);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));

      // Open slug sheet via the pencil edit button (keyed)
      await tester.tap(find.byKey(const Key('slug_edit_btn')));
      await tester.pump(const Duration(milliseconds: 300));

      // The current link is not checked (TECH-135 item 11): type another one.
      await tester.enterText(find.byType(TextField), 'yeni-link');
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.text('Bu link artıq tutulub'), findsOneWidget);

      // Save button disabled when taken
      final saveButton = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Saxla'));
      expect(saveButton.onPressed, isNull);
    });

    testWidgets('available slug enables save button', (tester) async {
      final fake = bookingBackend(
        meInitial: readyMe,
        slugAvail: availabilityResponse(true),
      );
      await pumpBookingScreen(tester, fake);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.byKey(const Key('slug_edit_btn')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.enterText(find.byType(TextField), 'yeni-link');
      await tester.pump(const Duration(milliseconds: 600));

      final saveButton = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Saxla'));
      expect(saveButton.onPressed, isNotNull);
    });
  });

  // TECH-64 M-5 (D-156): the slug sheet asks before the typed address is lost.
  group('SlugEditSheet unsaved —', () {
    const confirm = 'Dəyişikliklər saxlanılmasın?';
    const title = 'Linki dəyiş';

    Future<FakeBackend> open(WidgetTester tester) async {
      final fake = bookingBackend(meInitial: readyMe);
      await pumpBookingScreen(tester, fake);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('slug_edit_btn')));
      await tester.pumpAndSettle();
      return fake;
    }

    Future<void> type(WidgetTester tester, String v) async {
      await tester.enterText(find.byType(TextField), v);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
    }

    for (final (way, close) in sheetCloseWays) {
      testWidgets('changed → $way asks; «Saxlama» drops without a request',
          (tester) async {
        final fake = await open(tester);
        await type(tester, 'yeni-link');
        await close(tester);
        await tester.pumpAndSettle();
        expect(find.text(confirm), findsOneWidget);
        await tester.tap(find.text('Geri'));
        await tester.pumpAndSettle();
        expect(find.text('yeni-link'), findsOneWidget);
        await close(tester);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Saxlama'));
        await tester.pumpAndSettle();
        expect(find.text(title), findsNothing);
        expect(fake.requests.where((r) => r.method == 'PUT'), isEmpty);
      });

      testWidgets('back to the current address → $way closes at once',
          (tester) async {
        await open(tester);
        await type(tester, 'yeni-link');
        await type(tester, readyMe.profile.slug);
        await close(tester);
        await tester.pumpAndSettle();
        expect(find.text(confirm), findsNothing);
        expect(find.text(title), findsNothing);
      });
    }

    testWidgets('a swipe down does not close', (tester) async {
      await open(tester);
      await swipeDown(tester, find.text(title));
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
    });

    testWidgets('a successful save closes without asking', (tester) async {
      await open(tester);
      await type(tester, 'yeni-link');
      await tester.tap(find.text('Saxla'));
      await tester.pumpAndSettle();
      expect(find.text(confirm), findsNothing);
      expect(find.text(title), findsNothing);
    });
  });

  group('ReadinessChecklist —', () {
    // -----------------------------------------------------------------------
    // 8. Missing contact_phone shows single item with shortcut
    // -----------------------------------------------------------------------
    testWidgets('single contact_phone missing shows one checklist item',
        (tester) async {
      final missingPhone = readyMe.copyWith(
        profile: readyMe.profile.copyWith(contactPhone: null),
        bookingReadiness:
            const BookingReadiness(ready: false, missing: ['contact_phone']),
      );
      final fake = bookingBackend(meInitial: missingPhone);
      await pumpBookingScreen(tester, fake);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Telefon nömrənizi yazın'), findsOneWidget);
      expect(find.text('Adınızı yazın'), findsNothing);
    });

    // -----------------------------------------------------------------------
    // contact_phone shortcut opens ProfileEditScreen and saves the phone
    // -----------------------------------------------------------------------
    testWidgets('tapping contact_phone opens profile edit and saves the phone',
        (tester) async {
      final fake = bookingBackend(meInitial: notReadyMe);
      await pumpBookingScreen(tester, fake);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.text('Telefon nömrənizi yazın'));
      await tester.pumpAndSettle();

      // Profile edit screen is open with the +994 prefix.
      expect(find.text('+994'), findsOneWidget);

      // Enter a valid 9-digit national number and save.
      await tester.enterText(find.byType(TextField).at(1), '501234567');
      await tester.pump();
      await tester.tap(find.text('Saxla'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // The PATCH carried the full +994 number.
      final patch = fake.requests.lastWhere(
          (r) => r.path == '/v1/me/profile' && r.method == 'PATCH');
      expect((patch.data as Map)['contactPhone'], '+994501234567');
    });
  });
}
