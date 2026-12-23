import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/l10n/app_localizations.dart';
import 'package:sheasy/features/schedule/presentation/schedule_screen.dart';
import 'package:sheasy/features/schedule/presentation/days_off_text.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/features/schedule/data/days_off_repository.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/presentation/days_off_section.dart';

import '../../core/api/fake_backend.dart';
import '../../core/widgets/visual_check.dart';
import '../auth/auth_harness.dart';
import 'schedule_harness.dart';

/// M-19: every write fails with something that is not an `ApiError`.
class _BrokenRepo extends DaysOffRepository {
  _BrokenRepo(super.dio);
  @override
  Future<DayOff> create(DateTime start, DateTime end, String? label) async =>
      throw const FormatException('unexpected body');
  @override
  Future<DayOff> update(String id, Map<String, Object?> changes) async =>
      throw const FormatException('unexpected body');
  @override
  Future<void> delete(String id) async =>
      throw const FormatException('unexpected body');
}

Future<void> openAdd(WidgetTester tester) async {
  await tester.ensureVisible(find.text('İstirahət günü əlavə et'));
  await tapText(tester, 'İstirahət günü əlavə et');
}

void main() {
  for (final action in ['create', 'edit', 'delete']) {
    testWidgets('M-19: $action throws not an ApiError → error_generic, not locked',
        (tester) async {
      await pumpSchedule(
          tester, ScheduleApi(daysOff: [dayOff('d2', '2026-12-31', '2026-12-31')]),
          overrides: [
            daysOffRepositoryProvider
                .overrideWith((ref) => _BrokenRepo(ref.watch(apiClientProvider))),
          ]);
      action == 'create' ? await openAdd(tester) : await tapText(tester, '31 dekabr');
      if (action == 'delete') {
        await tapText(tester, 'Sil');
        await tester.tap(
            find.descendant(of: find.byType(Dialog), matching: find.text('Sil')));
        await settle(tester, 10);
        // TECH-103: the error is in the dialog; «Geri» leaves the form usable.
        Finder inDialog(String s) => find.descendant(
            of: find.byType(Dialog), matching: find.text(s));
        expect(inDialog('Xəta baş verdi. Yenidən cəhd edin'), findsOneWidget);
        await tester.tap(inDialog('Geri'));
        await settle(tester, 6);
      } else {
        await tester.enterText(find.byType(TextField), 'Yeni il');
        await tapText(tester, 'Saxla');
        expect(find.text('Yeni il'), findsOneWidget); // kept
      }
      expect(find.text('Xəta baş verdi. Yenidən cəhd edin'),
          action == 'delete' ? findsNothing : findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(saveEnabled(tester), isTrue);
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse);
      // The sheet can be closed again.
      await tester.tap(find.byTooltip('Bağla').last);
      await settle(tester, 6);
      if (action != 'delete') await tapText(tester, 'Saxlama');
      expect(find.byType(TextField), findsNothing);
      await drain(tester);
    });
  }

  group('list', () {
    testWidgets('empty: text and hint, add button', (tester) async {
      await pumpSchedule(tester, ScheduleApi());
      expect(find.text('Xüsusi günlər'), findsOneWidget);
      expect(find.text('Hələ xüsusi gün yoxdur'), findsOneWidget);
      expect(find.textContaining('online qeyd bağlı olacaq'), findsOneWidget);
      expect(find.text('İstirahət günü əlavə et'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('single, range with label and ongoing range', (tester) async {
      await pumpSchedule(
          tester,
          ScheduleApi(daysOff: [
            dayOff('d1', '2026-11-20', '2026-12-10', label: 'Məzuniyyət'),
            dayOff('d2', '2026-12-31', '2026-12-31'),
            dayOff('d3', '2027-01-10', '2027-01-12', label: 'Toy'),
          ]));
      expect(find.byType(DayOffListItem), findsNWidgets(3));
      expect(find.text('20 noyabr – 10 dekabr'), findsOneWidget);
      expect(find.text('Məzuniyyət · bütün gün bağlı'), findsOneWidget);
      expect(find.text('Bütün gün bağlı'), findsOneWidget);
      expect(find.text('31 dekabr'), findsOneWidget);
      expect(find.text('10 – 12 yanvar'), findsOneWidget);
      // Only the range that started before today is «Davam edir».
      expect(find.text('Davam edir'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('loading: skeleton until the list arrives', (tester) async {
      final gate = Completer<(int, Object)>();
      await pumpSchedule(tester, ScheduleApi()..daysOffGate = gate);
      expect(find.text('Hələ xüsusi gün yoxdur'), findsNothing);
      expect(find.byType(DayOffListItem), findsNothing);
      expect(find.text('İstirahət günü əlavə et'), findsNothing);
      gate.complete((200, {'items': <Object>[]}));
      await settle(tester);
      expect(find.text('Hələ xüsusi gün yoxdur'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('error: error_generic and retry reloads', (tester) async {
      final api = ScheduleApi()..daysOffStatus = 500;
      await pumpSchedule(tester, api);
      expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsOneWidget);
      expect(find.text('İstirahət günü əlavə et'), findsNothing);
      api.daysOffStatus = 200;
      await tester.tap(find.text('Yenidən cəhd et'));
      await settle(tester);
      expect(api.requests('GET', '/v1/me/days-off'), hasLength(2));
      expect(find.text('Hələ xüsusi gün yoxdur'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('light theme renders the section', (tester) async {
      await pumpSchedule(
          tester, ScheduleApi(daysOff: [dayOff('d2', '2026-12-31', '2026-12-31')]),
          dark: false);
      expect(find.text('31 dekabr'), findsOneWidget);
      await drain(tester);
    });
  });

  group('editor', () {
    for (final dark in [true, false]) {
      testWidgets('TECH-77 item 10: today in the grid, dark: $dark', (tester) async {
        await pumpSchedule(
            tester,
            ScheduleApi(daysOff: [
              dayOff('d1', '2026-12-01', '2026-12-10'),
              dayOff('d2', '2026-12-31', '2026-12-31'),
            ]),
            dark: dark);
        Future<void> close() async {
          await tester.tap(find.byTooltip('Bağla').last);
          await settle(tester, 6);
        }

        await tapText(tester, '31 dekabr');
        expectToday(tester, gridDay(6), dark: dark);
        await close();
        await tapText(tester, '1 – 10 dekabr');
        expectToday(tester, gridDay(6), dark: dark, inStrip: true);
        await close();
        // A new day off starts today.
        await openAdd(tester);
        expectToday(tester, gridDay(6), dark: dark, selected: true);
        await drain(tester);
      });
    }

    testWidgets('AC1: range 20.12.2026–05.01.2027 «Məzuniyyət»', (tester) async {
      final api = ScheduleApi();
      await pumpSchedule(tester, api);
      await openAdd(tester);
      await tapText(tester, 'Tarix aralığı');
      await tester.tap(gridDay(20));
      await settle(tester, 3);
      await tester.tap(find.byTooltip('Növbəti ay'));
      await settle(tester, 3);
      await tester.tap(gridDay(5));
      await settle(tester, 3);
      expect(find.text('17 gün'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Məzuniyyət');
      await tapText(tester, 'Saxla');

      expect(api.lastBody('POST'), {
        'startDate': '2026-12-20',
        'endDate': '2027-01-05',
        'label': 'Məzuniyyət',
      });
      expect(find.text('20 dekabr – 5 yanvar'), findsOneWidget);
      expect(find.text('Məzuniyyət · bütün gün bağlı'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('AC2: mode «Gün» sends startDate = endDate', (tester) async {
      final api = ScheduleApi();
      await pumpSchedule(tester, api);
      await openAdd(tester);
      await tester.tap(gridDay(31));
      await settle(tester, 3);
      await tapText(tester, 'Saxla');

      expect(api.lastBody('POST'), {'startDate': '2026-12-31', 'endDate': '2026-12-31'});
      expect(find.text('31 dekabr'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('TECH-16: label limit and counter in code points, as the API',
        (tester) async {
      final api = ScheduleApi();
      await pumpSchedule(tester, api);
      await openAdd(tester);
      await tester.tap(gridDay(31));
      await settle(tester, 3);
      // 58 × «ə» + 👍🏽 (1 grapheme, 2 code points) = exactly 60.
      final atLimit = '${'ə' * 58}👍🏽';
      await tester.enterText(find.byType(TextField), atLimit);
      await tester.pump();
      expect(find.text('60/60'), findsOneWidget);
      // 59 × «ş» + 👩‍👩‍👧 (1 grapheme, 5 code points): the emoji is cut whole.
      await tester.enterText(find.byType(TextField), '');
      await tester.enterText(find.byType(TextField), '${'ş' * 59}👩‍👩‍👧');
      await tester.pump();
      expect(find.text('59/60'), findsOneWidget);
      await tapText(tester, 'Saxla');
      expect((api.lastBody('POST')! as Map)['label'], 'ş' * 59);
      await drain(tester);
    });

    testWidgets('AC3: range over a year → error, Saxla disabled, no request',
        (tester) async {
      // Ongoing since 20.11.2026: the start is locked, the end can go to today + 365.
      final api = ScheduleApi(daysOff: [dayOff('d1', '2026-11-20', '2026-12-10')]);
      await pumpSchedule(tester, api);
      await tapText(tester, '20 noyabr – 10 dekabr');
      expect(saveEnabled(tester), isTrue);
      for (var i = 0; i < 12; i++) {
        await tester.tap(find.byTooltip('Növbəti ay'));
        await tester.pump();
      }
      await tester.tap(gridDay(1));
      await settle(tester, 3);

      expect(find.text('Ən çox 1 il seçmək olar'), findsOneWidget);
      expect(saveEnabled(tester), isFalse);
      expect(api.requests('PATCH', '/v1/me/days-off/d1'), isEmpty);
      await drain(tester);
    });

    testWidgets('AC4: 409 DAY_OFF_OVERLAP keeps the sheet and the values',
        (tester) async {
      final api = ScheduleApi()..postError = (409, err('DAY_OFF_OVERLAP'));
      await pumpSchedule(tester, api);
      await openAdd(tester);
      await tester.tap(gridDay(20));
      await settle(tester, 3);
      await tester.enterText(find.byType(TextField), 'Məzuniyyət');
      await tapText(tester, 'Saxla');

      expect(find.text('Bu tarixlər artıq istirahət günlərinə daxildir'), findsOneWidget);
      expect(find.text('Məzuniyyət'), findsOneWidget); // the typed label
      expect(find.text('20 dekabr'), findsOneWidget); // the picked date
      expect(saveEnabled(tester), isTrue);
      await drain(tester);
    });

    testWidgets('DAY_OFF_INVALID start_in_past → err_day_off_past', (tester) async {
      final api = ScheduleApi()
        ..postError = (400, {...err('DAY_OFF_INVALID'), 'details': {'reason': 'start_in_past'}});
      await pumpSchedule(tester, api);
      await openAdd(tester);
      await tester.tap(gridDay(20));
      await settle(tester, 3);
      await tapText(tester, 'Saxla');
      expect(find.text('Keçmiş tarix seçmək olmaz'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('DAY_OFF_LIMIT (422) → err_day_off_limit', (tester) async {
      final api = ScheduleApi()..postError = (422, err('DAY_OFF_LIMIT'));
      await pumpSchedule(tester, api);
      await openAdd(tester);
      await tester.tap(gridDay(20));
      await settle(tester, 3);
      await tapText(tester, 'Saxla');
      expect(find.text('İstirahət günlərinin sayı çox böyükdür'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('past days of the grid are not selectable', (tester) async {
      final api = ScheduleApi();
      await pumpSchedule(tester, api);
      await openAdd(tester);
      await tester.tap(gridDay(3)); // 3 dekabr < today (6 dekabr)
      await settle(tester, 3);
      // The summary still shows today, the default.
      expect(find.text('6 dekabr'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('AC8: ongoing range — start locked, only the end changes',
        (tester) async {
      final api = ScheduleApi(
          daysOff: [dayOff('d1', '2026-11-20', '2026-12-10', label: 'Məzuniyyət')]);
      await pumpSchedule(tester, api);
      await tapText(tester, '20 noyabr – 10 dekabr');
      expect(find.textContaining('Başlanğıc tarixi keçib'), findsOneWidget);
      // The segmented control is hidden when editing.
      expect(find.text('Tarix aralığı'), findsNothing);
      await tester.tap(gridDay(31));
      await settle(tester, 3);
      expect(find.text('20 noyabr – 31 dekabr'), findsWidgets);
      await tapText(tester, 'Saxla');

      // Only the changed field is sent; the past start never is.
      expect(api.lastBody('PATCH'), {'endDate': '2026-12-31'});
      await drain(tester);
    });

    testWidgets('edit label only → PATCH label, no conflicts check', (tester) async {
      final api = ScheduleApi(daysOff: [dayOff('d2', '2026-12-31', '2026-12-31')]);
      await pumpSchedule(tester, api);
      await tapText(tester, '31 dekabr');
      await tester.enterText(find.byType(TextField), 'Yeni il');
      await tapText(tester, 'Saxla');
      expect(api.lastBody('PATCH'), {'label': 'Yeni il'});
      expect(api.rangedConflictChecks, isEmpty);
      await drain(tester);
    });

    testWidgets('delete: confirm, DELETE, no conflicts check', (tester) async {
      final api = ScheduleApi(daysOff: [dayOff('d2', '2026-12-31', '2026-12-31')]);
      await pumpSchedule(tester, api);
      await tapText(tester, '31 dekabr');
      await tapText(tester, 'Sil');
      expect(find.text('İstirahət günü silinsin?'), findsOneWidget);
      expect(find.textContaining('31 dekabr üçün adi iş qrafiki qayıdacaq'), findsOneWidget);
      await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text('Sil')));
      await settle(tester, 10);

      expect(api.requests('DELETE', '/v1/me/days-off/d2'), hasLength(1));
      expect(api.rangedConflictChecks, isEmpty);
      expect(find.text('Hələ xüsusi gün yoxdur'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('delete: «Geri» in the dialog keeps the day off', (tester) async {
      final api = ScheduleApi(daysOff: [dayOff('d2', '2026-12-31', '2026-12-31')]);
      await pumpSchedule(tester, api);
      await tapText(tester, '31 dekabr');
      await tapText(tester, 'Sil');
      expectConfirmDialog(tester);
      await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text('Geri')));
      await settle(tester, 6);
      expect(api.requests('DELETE', '/v1/me/days-off/d2'), isEmpty);
      await drain(tester);
    });

    testWidgets('404 on edit → list refreshed, error_generic, sheet closed',
        (tester) async {
      final api = ScheduleApi(daysOff: [dayOff('d2', '2026-12-31', '2026-12-31')])
        ..patchError = (404, err('NOT_FOUND'));
      await pumpSchedule(tester, api);
      await tapText(tester, '31 dekabr');
      await tester.enterText(find.byType(TextField), 'Yeni il');
      await tapText(tester, 'Saxla');
      expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsOneWidget); // snack bar
      expect(find.text('Saxla'), findsNothing);
      expect(api.requests('GET', '/v1/me/days-off'), hasLength(2));
      await drain(tester);
    });
  });

  group('TECH-105: the delete question of a day off', () {
    test('AC5: the old promise is in none of the arb files', () {
      for (final lang in ['az', 'ru', 'en']) {
        final arb = File('lib/l10n/intl_$lang.arb').readAsStringSync();
        for (final old in [
          'yenidən iş günü olacaq',
          'снова станет рабочим днём',
          'becomes a working day again',
        ]) {
          expect(arb.contains(old), isFalse, reason: '$lang: $old');
        }
      }
    });

    for (final lang in ['az', 'ru', 'en']) {
      for (final dark in [false, true]) {
        testWidgets('AC5, AC7: a range, 320, text ×2, $lang, dark: $dark',
            (tester) async {
          final l = lookupAppLocalizations(Locale(lang));
          final labels = CalendarLabels(l);
          final range = dayOffRangeText(
              labels, DateTime(2026, 12, 20), DateTime(2027, 1, 5));
          await pumpAuth(
              tester,
              ScheduleApi(
                      daysOff: [dayOff('d2', '2026-12-20', '2027-01-05')])
                  .fake,
              home: const ScheduleScreen(),
              dark: dark,
              locale: Locale(lang),
              size: const Size(390, 1600),
              overrides: [
                bakuTodayProvider.overrideWithValue(testToday),
                secureCacheProvider.overrideWithValue(NoCache()),
              ]);
          await tester.ensureVisible(find.text(range));
          await tapText(tester, range);
          await tester.ensureVisible(find.text(l.days_off_delete));
          await tapText(tester, l.days_off_delete);

          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          tester.view.physicalSize = const Size(320, 568);
          await settle(tester);
          await loadInter(tester);
          Finder inDialog(String s) => find.descendant(
              of: find.byType(Dialog), matching: find.text(s));
          expect(inDialog(l.days_off_delete_body(range)), findsOneWidget);
          expectNotCut(tester, find.byType(Dialog));
          for (final button in [l.days_off_delete, l.back]) {
            await tester.ensureVisible(inDialog(button));
            await settle(tester, 3);
            expect(inDialog(button).hitTestable(), findsOneWidget);
          }
          await drain(tester);
        });
      }
    }
  });
}
