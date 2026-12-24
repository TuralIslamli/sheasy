// FB-10 rules 23–30: the editor of one date, one request per save.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/presentation/day_editor_sheet.dart';

import '../../core/api/fake_backend.dart';
import '../../core/widgets/visual_check.dart';
import '../auth/auth_harness.dart';
import 'schedule_harness.dart';
import 'special_day_harness.dart';

const _special = '/v1/me/special-days/2026-12-24';
const _usual = 'Adi qrafik (cümə axşamı): 10:00\u00a0–\u2060\u00a019:00 · fasilə\u00a013:00\u00a0–\u2060\u00a014:00';
const _back = 'Adi qrafikə qaytar';
const _savedHours = 'Yadda saxlanıldı. Online qeyd yeni saatlarla açıqdır';

Finder get _sheet => find.byType(DayEditorSheet);

/// Texts drawn struck through.
List<String> _old(WidgetTester t) => [
      for (final w in t.widgetList<Text>(find.byType(Text)))
        if (w.style?.decoration == TextDecoration.lineThrough) w.data!
    ];

bool _working(WidgetTester t) => t.widget<Switch>(find.byType(Switch)).value;

Future<void> _save(WidgetTester t) async {
  expect(saveEnabled(t), isTrue);
  await tapText(t, 'Saxla');
}

void main() {
  group('initial state (rule 24)', () {
    testWidgets('by the week: usual hours, «Saxla» off, no way back', (t) async {
      await openDate(t, ScheduleApi(), thursday);
      expect(find.text('24 dekabr, cümə axşamı'), findsOneWidget);
      expect(find.text('Yalnız bu tarix üçün. Həftəlik qrafik dəyişmir'),
          findsOneWidget);
      expect(find.text(_usual), findsOneWidget);
      expect(_working(t), isTrue);
      expect(_old(t), isEmpty);
      expect(saveEnabled(t), isFalse);
      expect(find.text(_back), findsNothing);
      expect(find.textContaining('Digər günlərə'), findsNothing); // weekly only
      await drain(t);
    });

    testWidgets('closed weekday: off, the caption, no hours', (t) async {
      await openDate(t, ScheduleApi(), sunday);
      expect(find.text('27 dekabr, bazar'), findsOneWidget);
      expect(_working(t), isFalse);
      expect(find.text('Bu tarix bütün gün bağlı — online qeyd yoxdur'),
          findsOneWidget);
      expect(find.text('Başlama'), findsNothing);
      expect(saveEnabled(t), isFalse);
      expect(find.text(_back), findsNothing);
      await drain(t);
    });

    testWidgets('special day: its hours, the usual ones struck through', (t) async {
      await openDate(
          t, ScheduleApi(specialDays: [specialDay('2026-12-24')]), thursday);
      expect(find.text('17:00'), findsOneWidget);
      expect(find.text('13:00\u00a0–\u2060\u00a015:00'), findsOneWidget);
      expect(_old(t), ['19:00', '13:00\u00a0–\u2060\u00a014:00']);
      expect(saveEnabled(t), isFalse);
      expect(find.text(_back), findsOneWidget);
      await drain(t);
    });

    testWidgets('an old break is struck through next to the one that overlaps it',
        (t) async {
      final special = specialDay('2026-12-24', breaks: [
        ('11:00', '11:30'),
        ('13:00', '15:00'),
        ('16:00', '16:15'),
      ]);
      await openDate(t, ScheduleApi(specialDays: [special]), thursday);
      final old = find.text('13:00\u00a0–\u2060\u00a014:00');
      expect(old, findsOneWidget);
      expect(t.getCenter(old).dy,
          closeTo(t.getCenter(find.text('13:00\u00a0–\u2060\u00a015:00')).dy, 4));
      await drain(t);
    });

    testWidgets('one-day day off: off, with a way back', (t) async {
      await openDate(
          t,
          ScheduleApi(daysOff: [dayOff('d1', '2026-12-24', '2026-12-24')]),
          thursday);
      expect(_working(t), isFalse);
      expect(saveEnabled(t), isFalse);
      expect(find.text(_back), findsOneWidget);
      await drain(t);
    });

    testWidgets('inside a longer day off: read-only', (t) async {
      final api =
          ScheduleApi(daysOff: [dayOff('d1', '2026-12-20', '2027-01-05')]);
      await openDate(t, api, thursday);
      expect(_working(t), isFalse);
      expect(
          find.text('Bu tarix istirahət günlərinə daxildir: 20\u00a0dekabr – 5\u00a0yanvar. '
              'Dəyişmək üçün İş qrafiki → Xüsusi günlər bölməsində onu açın'),
          findsOneWidget);
      expect(find.text('Saxla'), findsNothing);
      expect(find.text(_back), findsNothing);
      await toggleWorking(t);
      expect(_working(t), isFalse);
      await t.tap(find.byTooltip('Bağla'));
      await settle(t);
      expect(_sheet, findsNothing);
      expect(api.writes, isEmpty);
      await drain(t);
    });
  });

  group('hours of a date that is switched on (rule 25)', () {
    testWidgets('closed by a day off: the weekday\'s hours and breaks', (t) async {
      await openDate(
          t,
          ScheduleApi(daysOff: [dayOff('d1', '2026-12-24', '2026-12-24')]),
          thursday);
      await toggleWorking(t);
      expect(find.text('19:00'), findsOneWidget);
      expect(find.text('13:00\u00a0–\u2060\u00a014:00'), findsOneWidget);
      await drain(t);
    });

    testWidgets('closed weekday: the first working day of the week', (t) async {
      await openDate(
          t,
          ScheduleApi()
            ..weekDays = weekW(override: {
              1: whDay(1, on: false),
              2: whDay(2, start: '09:00', end: '15:00', breaks: [('12:00', '12:30')]),
            }),
          sunday);
      await toggleWorking(t);
      expect(find.text('09:00'), findsOneWidget);
      expect(find.text('15:00'), findsOneWidget);
      expect(find.text('12:00\u00a0–\u2060\u00a012:30'), findsOneWidget);
      // Closed by the week: there is no old value.
      expect(_old(t), isEmpty);
      expect(find.text('Adi qrafik (bazar): İstirahət'), findsOneWidget);
      await drain(t);
    });

    testWidgets('no working days: 10:00–19:00 without breaks', (t) async {
      await openDate(
          t,
          ScheduleApi()
            ..weekDays = [for (var wd = 1; wd <= 7; wd++) whDay(wd, on: false)],
          sunday);
      await toggleWorking(t);
      expect(find.text('10:00'), findsOneWidget);
      expect(find.text('19:00'), findsOneWidget);
      expect(find.text('FASİLƏLƏR · 0/3'), findsOneWidget);
      await drain(t);
    });
  });

  group('one request per save (rule 27)', () {
    testWidgets('other hours → PUT; old values struck through; toast', (t) async {
      final api = ScheduleApi();
      await openDate(t, api, thursday);
      await shortenThursday(t);
      expect(_old(t), ['19:00', '13:00\u00a0–\u2060\u00a014:00']);
      await _save(t);
      expect(api.writes, ['PUT $_special']);
      expect(api.lastBody('PUT'), {
        'start': '10:00',
        'end': '17:00',
        'breaks': [
          {'start': '13:00', 'end': '15:00'}
        ],
      });
      expect(_sheet, findsNothing);
      expect(api.rangedConflictChecks.single.queryParameters,
          {'from': '2026-12-24', 'to': '2026-12-24'});
      expect(find.text(_savedHours), findsOneWidget);
      // Both lists are asked for again.
      expect(api.requests('GET', '/v1/me/special-days'), hasLength(2));
      expect(api.requests('GET', '/v1/me/days-off'), hasLength(2));
      await drain(t);
    });

    testWidgets('a closed weekday opened → PUT even with a usual day\'s hours',
        (t) async {
      final api = ScheduleApi();
      await openDate(t, api, sunday);
      await toggleWorking(t);
      await _save(t);
      expect(api.writes, ['PUT /v1/me/special-days/2026-12-27']);
      await drain(t);
    });

    testWidgets('one-day day off opened with other hours → only PUT', (t) async {
      final api =
          ScheduleApi(daysOff: [dayOff('d1', '2026-12-24', '2026-12-24')]);
      await openDate(t, api, thursday);
      await toggleWorking(t);
      await moveHour(t, 'Bitmə', -2);
      await _save(t);
      expect(api.writes, ['PUT $_special']);
      await drain(t);
    });

    for (final special in [false, true]) {
      testWidgets('a working weekday closed → POST days-off, special: $special',
          (t) async {
        final api = ScheduleApi(
            specialDays: [if (special) specialDay('2026-12-24')]);
        await openDate(t, api, thursday);
        await toggleWorking(t);
        expect(find.text('Başlama'), findsNothing);
        await _save(t);
        expect(api.writes, ['POST /v1/me/days-off']);
        expect(api.lastBody('POST'), {
          'startDate': '2026-12-24',
          'endDate': '2026-12-24',
          'label': null,
        });
        expect(api.rangedConflictChecks, hasLength(1));
        expect(find.text('Yadda saxlanıldı'), findsOneWidget);
        await drain(t);
      });
    }

    testWidgets('an opened Sunday closed again → DELETE the special day', (t) async {
      final api = ScheduleApi(specialDays: [specialDay('2026-12-27')]);
      await openDate(t, api, sunday);
      await toggleWorking(t);
      await _save(t);
      expect(api.writes, ['DELETE /v1/me/special-days/2026-12-27']);
      expect(api.rangedConflictChecks, hasLength(1));
      expect(find.text('Yadda saxlanıldı'), findsOneWidget);
      await drain(t);
    });

    testWidgets('special hours edited back to the week → DELETE, not PUT',
        (t) async {
      final api = ScheduleApi(specialDays: [
        specialDay('2026-12-24', breaks: [('13:00', '14:00')])
      ]);
      await openDate(t, api, thursday);
      await moveHour(t, 'Bitmə', 2);
      await _save(t);
      expect(api.writes, ['DELETE $_special']);
      expect(api.rangedConflictChecks, hasLength(1));
      expect(find.text('Yadda saxlanıldı'), findsOneWidget);
      await drain(t);
    });

    testWidgets('one-day day off opened with the usual hours → DELETE it',
        (t) async {
      final api =
          ScheduleApi(daysOff: [dayOff('d1', '2026-12-24', '2026-12-24')]);
      await openDate(t, api, thursday);
      await toggleWorking(t);
      await _save(t);
      expect(api.writes, ['DELETE /v1/me/days-off/d1']);
      expect(api.rangedConflictChecks, isEmpty);
      expect(find.text('Yadda saxlanıldı'), findsOneWidget);
      await drain(t);
    });
  });

  group('«Saxla» (rule 26)', () {
    testWidgets('nothing changed → off, no request, no message', (t) async {
      final api = ScheduleApi();
      await openDate(t, api, thursday);
      expect(saveEnabled(t), isFalse);
      await tapText(t, 'Saxla');
      expect(api.writes, isEmpty);
      expect(_sheet, findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      await drain(t);
    });

    testWidgets('changed and changed back → off again, ✕ does not ask', (t) async {
      await openDate(t, ScheduleApi(), thursday);
      await toggleWorking(t);
      expect(saveEnabled(t), isTrue);
      await toggleWorking(t);
      expect(saveEnabled(t), isFalse);
      await t.tap(find.byTooltip('Bağla'));
      await settle(t);
      expect(_sheet, findsNothing);
      await drain(t);
    });

    testWidgets('closed, edited, closed again: still closed → off', (t) async {
      await openDate(t, ScheduleApi(), sunday);
      await toggleWorking(t);
      await moveHour(t, 'Bitmə', -2);
      await toggleWorking(t);
      expect(saveEnabled(t), isFalse);
      await drain(t);
    });

    testWidgets('a break outside the hours → the error, off', (t) async {
      final api = ScheduleApi();
      await openDate(t, api, thursday);
      await moveHour(t, 'Bitmə', -5);
      expect(find.text('Fasilə iş saatlarının içində olmalıdır'), findsOneWidget);
      expect(saveEnabled(t), isFalse);
      await drain(t);
    });
  });

  group('«Adi qrafikə qaytar» (rule 28)', () {
    for (final (what, dayOffs, title, body, red) in [
      (
        'a special day',
        false,
        'Adi qrafikə qaytarılsın?',
        '24\u00a0dekabr üçün xüsusi qrafik silinəcək, adi iş qrafiki qayıdacaq. '
            'Online qeyd üçün vaxtlar da buna uyğun dəyişəcək. '
            'Mövcud qeydlər dəyişməyəcək.',
        'Qaytar'
      ),
      (
        'a one-day day off',
        true,
        'İstirahət günü silinsin?',
        '24 dekabr üçün adi iş qrafiki qayıdacaq: iş günlərində müştərilər '
            'online qeyd edə biləcək.',
        'Sil'
      ),
    ]) {
      ScheduleApi api() => ScheduleApi(
            daysOff: [if (dayOffs) dayOff('d1', '2026-12-24', '2026-12-24')],
            specialDays: [if (!dayOffs) specialDay('2026-12-24')],
          );
      final delete =
          dayOffs ? 'DELETE /v1/me/days-off/d1' : 'DELETE $_special';

      testWidgets('$what asks first; «Geri» leaves the editor as it was',
          (t) async {
        final a = api();
        await openDate(t, a, thursday);
        if (!dayOffs) await moveHour(t, 'Bitmə', -1);
        final hours = [
          for (final w in t.widgetList<Text>(find.byType(Text))) w.data
        ];
        await tapText(t, _back);
        expect(find.text(title), findsOneWidget);
        expect(find.text(body), findsOneWidget);
        await tapText(t, 'Geri');
        expect(find.byType(Dialog), findsNothing);
        expect([for (final w in t.widgetList<Text>(find.byType(Text))) w.data],
            hours);
        expect(saveEnabled(t), !dayOffs);
        expect(a.writes, isEmpty);
        await drain(t);
      });

      testWidgets('$what: one DELETE for two taps, busy inside the dialog',
          (t) async {
        final a = api()..deleteGate = Completer();
        await openDate(t, a, thursday);
        await tapText(t, _back);
        await t.tap(find.text(red));
        await t.tap(find.text(red));
        await settle(t);
        expect(a.writes, [delete]);
        expect(
            find.descendant(
                of: find.byType(Dialog),
                matching: find.byType(CircularProgressIndicator)),
            findsOneWidget);
        await t.tapAt(const Offset(5, 5)); // the barrier
        await settle(t);
        expect(find.byType(Dialog), findsOneWidget);
        a.deleteGate!.complete();
        await settle(t);
        expect(find.byType(Dialog), findsNothing);
        expect(_sheet, findsNothing);
        await drain(t);
      });

      testWidgets('$what: an error stays in the dialog', (t) async {
        final a = api()
          ..specialError = (500, err('INTERNAL'))
          ..deleteError = (500, err('INTERNAL'));
        await openDate(t, a, thursday);
        await tapText(t, _back);
        await tapText(t, red);
        expect(
            find.descendant(
                of: find.byType(Dialog),
                matching: find.text('Xəta baş verdi. Yenidən cəhd edin')),
            findsOneWidget);
        a
          ..specialError = null
          ..deleteError = null;
        await tapText(t, red);
        expect(_sheet, findsNothing);
        expect(find.text('Yadda saxlanıldı'), findsOneWidget);
        await drain(t);
      });

      testWidgets('$what is already gone (404) → done', (t) async {
        final a = api()
          ..specialError = (404, err('NOT_FOUND'))
          ..deleteError = (404, err('NOT_FOUND'));
        await openDate(t, a, thursday);
        await tapText(t, _back);
        await tapText(t, red);
        expect(_sheet, findsNothing);
        expect(find.text('Yadda saxlanıldı'), findsOneWidget);
        expect(a.requests('GET', '/v1/me/special-days'), hasLength(2));
        await drain(t);
      });
    }

    testWidgets('special day → DELETE, conflicts check, toast', (t) async {
      final api = ScheduleApi(specialDays: [specialDay('2026-12-24')]);
      await openDate(t, api, thursday);
      await tapText(t, _back);
      await tapText(t, 'Qaytar');
      expect(api.writes, ['DELETE $_special']);
      expect(api.rangedConflictChecks, hasLength(1));
      expect(_sheet, findsNothing);
      expect(find.text('Yadda saxlanıldı'), findsOneWidget);
      await drain(t);
    });

    for (final date in [thursday, sunday]) {
      testWidgets('one-day day off on ${date.day} → DELETE it, no check', (t) async {
        final ymd = '2026-12-${date.day}';
        final api = ScheduleApi(daysOff: [dayOff('d1', ymd, ymd)]);
        await openDate(t, api, date);
        await tapText(t, _back);
        await tapText(t, 'Sil');
        expect(api.writes, ['DELETE /v1/me/days-off/d1']);
        expect(api.requests('GET', '/v1/me/schedule-conflicts'), isEmpty);
        expect(find.text('Yadda saxlanıldı'), findsOneWidget);
        await drain(t);
      });
    }
  });

  testWidgets('a closed date back to the week → the banner follows the server',
      (t) async {
    final api = ScheduleApi(daysOff: [dayOff('d1', '2026-12-24', '2026-12-24')]);
    api.conflictsFn = () =>
        conflictsBody([if (api.daysOff.isNotEmpty) conflict('a1')]);
    await openDate(t, api, thursday);
    final banner = ProviderScope.containerOf(t.element(_sheet))
        .listen(scheduleConflictsProvider, (_, __) {});
    await settle(t);
    expect(banner.read().value!.total, 1);
    await tapText(t, _back);
    await tapText(t, 'Sil');
    expect(banner.read().value!.total, 0);
    banner.close();
    await drain(t);
  });

  testWidgets('conflicts after a save → the UI-31 sheet, no toast (rule 29)',
      (t) async {
    final api = ScheduleApi(
        conflicts: conflictsBody([
      conflict('a1',
          name: 'Murad Əliyev', date: '2026-12-24', reason: 'outside_working_hours')
    ]));
    await openDate(t, api, thursday);
    await moveHour(t, 'Bitmə', -2);
    await _save(t);
    expect(find.text('Qrafikdən kənar qeydlər'), findsOneWidget);
    expect(find.textContaining('Murad Əliyev'), findsOneWidget);
    expect(find.text('İş saatlarından kənar'), findsOneWidget);
    await t.tap(find.text('Bağla'));
    await settle(t);
    expect(find.text(_savedHours), findsNothing);
    await drain(t);
  });

  group('errors (rule 30)', () {
    testWidgets('409 on PUT, a longer day off is there now → read-only', (t) async {
      final api = ScheduleApi()..specialError = (409, err('DAY_OFF_OVERLAP'));
      await openDate(t, api, thursday);
      await moveHour(t, 'Bitmə', -2);
      api.daysOff.add(dayOff('d9', '2026-12-20', '2026-12-26'));
      await _save(t);
      expect(find.textContaining('istirahət günlərinə daxildir: 20 – 26\u00a0dekabr'),
          findsOneWidget);
      expect(_working(t), isFalse);
      expect(find.text('Saxla'), findsNothing);
      expect(api.requests('GET', '/v1/me/special-days'), hasLength(2));
      // Nothing to lose: closes without a question.
      await t.tap(find.byTooltip('Bağla'));
      await settle(t);
      expect(_sheet, findsNothing);
      await drain(t);
    });

    testWidgets('409 on PUT, the list does not load → err_day_off_overlap',
        (t) async {
      final api = ScheduleApi()..specialError = (409, err('DAY_OFF_OVERLAP'));
      await openDate(t, api, thursday);
      await moveHour(t, 'Bitmə', -2);
      api.daysOffStatus = 500;
      await _save(t);
      expect(find.text('Bu tarixlər artıq istirahət günlərinə daxildir'),
          findsOneWidget);
      expect(find.text('17:00'), findsOneWidget);
      await drain(t);
    });

    for (final (code, status, text, gets) in [
      ('DAY_OFF_OVERLAP', 409, 'Bu tarixlər artıq istirahət günlərinə daxildir', 2),
      ('DAY_OFF_LIMIT', 422, 'İstirahət günlərinin sayı çox böyükdür', 1),
    ]) {
      testWidgets('$code on POST → its text, the sheet stays', (t) async {
        final api = ScheduleApi()..postError = (status, err(code));
        await openDate(t, api, thursday);
        await toggleWorking(t);
        await _save(t);
        expect(find.text(text), findsOneWidget);
        expect(_sheet, findsOneWidget);
        expect(saveEnabled(t), isTrue);
        expect(api.requests('GET', '/v1/me/days-off'), hasLength(gets));
        await drain(t);
      });
    }

    for (final (name, close, reply) in [
      (
        'PUT',
        false,
        {
          ...err('VALIDATION_ERROR'),
          'details': {
            'fields': [
              {'field': 'date', 'code': 'min'}
            ]
          }
        }
      ),
      (
        'POST days-off',
        true,
        {
          ...err('DAY_OFF_INVALID'),
          'details': {'reason': 'start_in_past'}
        }
      ),
    ]) {
      testWidgets('$name after midnight → toast, closed, lists again', (t) async {
        final api = ScheduleApi()
          ..specialError = (400, reply)
          ..postError = (400, reply);
        await openDate(t, api, thursday);
        close ? await toggleWorking(t) : await moveHour(t, 'Bitmə', -2);
        await _save(t);
        expect(find.text('Keçmiş tarix seçmək olmaz'), findsOneWidget);
        expect(_sheet, findsNothing);
        expect(api.rangedConflictChecks, isEmpty);
        expect(api.requests('GET', '/v1/me/special-days'), hasLength(2));
        await drain(t);
      });
    }

    for (final single in [false, true]) {
      testWidgets('back to the usual hours by «Saxla», already gone on the '
          'other phone → saved, day off: $single', (t) async {
        final api = ScheduleApi(
            specialDays: [if (!single) specialDay('2026-12-27')],
            daysOff: [if (single) dayOff('d1', '2026-12-24', '2026-12-24')])
          ..deleteError = (404, err('NOT_FOUND'));
        await openDate(t, api, single ? thursday : sunday);
        api.specialDays.clear();
        api.daysOff.clear();
        await toggleWorking(t);
        await _save(t);
        expect(api.writes, [
          single
              ? 'DELETE /v1/me/days-off/d1'
              : 'DELETE /v1/me/special-days/2026-12-27'
        ]);
        expect(find.text('Yadda saxlanıldı'), findsOneWidget);
        expect(_sheet, findsNothing);
        expect(api.requests('GET', '/v1/me/special-days'), hasLength(2));
        expect(api.rangedConflictChecks, hasLength(single ? 0 : 1));
        await drain(t);
      });
    }

    testWidgets('404 on the PUT of «Saxla» → error_generic, closed, lists again',
        (t) async {
      final api = ScheduleApi()..specialError = (404, err('NOT_FOUND'));
      await openDate(t, api, thursday);
      await moveHour(t, 'Bitmə', -2);
      await _save(t);
      expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsOneWidget);
      expect(_sheet, findsNothing);
      expect(api.requests('GET', '/v1/me/special-days'), hasLength(2));
      await drain(t);
    });

    for (final back in [false, true]) {
      testWidgets('an unreadable answer → error_generic, the lists again, '
          'back: $back', (t) async {
        final api = ScheduleApi(specialDays: [specialDay('2026-12-24')])
          ..specialError = (200, const RawBody('<html></html>', 'text/html'));
        await openDate(t, api, thursday);
        if (back) {
          await tapText(t, _back);
          await tapText(t, 'Qaytar');
        } else {
          await moveHour(t, 'Bitmə', -1);
          await _save(t);
        }
        expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsOneWidget);
        expect(_sheet, findsOneWidget);
        expect(api.requests('GET', '/v1/me/special-days'), hasLength(2));
        await drain(t);
      });
    }

    testWidgets('offline → err_network, the values stay', (t) async {
      final api = ScheduleApi()..offline = true;
      await openDate(t, api, thursday);
      await moveHour(t, 'Bitmə', -2);
      await _save(t);
      expect(find.text('İnternet bağlantısı yoxdur'), findsOneWidget);
      expect(find.text('17:00'), findsOneWidget);
      expect(saveEnabled(t), isTrue);
      await drain(t);
    });

    for (final (reason, index, text) in [
      ('start_not_before_end', null, 'Başlama vaxtı bitmə vaxtından əvvəl olmalıdır'),
      ('break_overlap', 0, 'Fasilələr üst-üstə düşür'),
      ('not_on_grid', null, 'Xəta baş verdi. Yenidən cəhd edin'),
    ]) {
      testWidgets('WORKING_HOURS_INVALID $reason → its text until a change',
          (t) async {
        final api = ScheduleApi()
          ..specialError = (400, {
            ...err('WORKING_HOURS_INVALID'),
            'details': {
              'weekday': 4,
              'reason': reason,
              if (index != null) 'breakIndex': index,
            },
          });
        await openDate(t, api, thursday);
        await moveHour(t, 'Bitmə', -2);
        await _save(t);
        expect(find.text(text), findsOneWidget);
        if (reason != 'not_on_grid') {
          await moveHour(t, 'Bitmə', 1);
          expect(find.text(text), findsNothing);
        }
        await drain(t);
      });
    }
  });

  for (final (locale, title, usual) in [
    ('ru', '24 декабря, четверг',
        'Обычный график (четверг): 10:00\u00a0–\u2060\u00a019:00 · перерыв\u00a013:00\u00a0–\u2060\u00a014:00'),
    ('en', '24 December, Thursday',
        'Usual schedule (Thursday): 10:00\u00a0–\u2060\u00a019:00 · break\u00a013:00\u00a0–\u2060\u00a014:00'),
  ]) {
    testWidgets('dates in $locale', (t) async {
      await openDate(t, ScheduleApi(), thursday, locale: Locale(locale));
      expect(find.text(title), findsOneWidget);
      expect(find.text(usual), findsOneWidget);
      await drain(t);
    });
  }

  for (final (locale, width, scale) in [
    ('az', 393.0, 1.0),
    ('ru', 320.0, 2.0),
  ]) {
    testWidgets('the usual hours are not torn: $locale, $width, ×$scale', (t) async {
      await openDate(t, ScheduleApi(), thursday,
          size: Size(width, 1400), textScale: scale, locale: Locale(locale));
      await loadInter(t);
      final usual = find.textContaining('(');
      expectOneLine(t, usual, '10:00\u00a0–\u2060\u00a019:00');
      expectOneLine(t, usual,
          '${locale == 'az' ? 'fasilə' : 'перерыв'}\u00a013:00\u00a0–\u2060\u00a014:00');
      await drain(t);
    });
  }

  for (final longDayOff in [false, true]) {
    testWidgets('320 pt, text ×2: nothing cut, targets ≥ 44, long: $longDayOff',
        (t) async {
      await openDate(
          t,
          ScheduleApi(
            specialDays: [if (!longDayOff) specialDay('2026-12-24')],
            daysOff: [if (longDayOff) dayOff('d1', '2026-12-20', '2027-01-05')],
          ),
          thursday,
          size: const Size(320, 1400),
          textScale: 2);
      expect(_sheet, findsOneWidget);
      expect(t.takeException(), isNull);
      expectNotCut(t, find.descendant(
          of: _sheet, matching: find.byType(SingleChildScrollView)));
      final handle = t.ensureSemantics();
      await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
      handle.dispose();
      await drain(t);
    });
  }
}
