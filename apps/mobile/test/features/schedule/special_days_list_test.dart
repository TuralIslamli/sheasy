// FB-10 rules 31–33: «Xüsusi günlər» on «İş qrafiki» and the hint in the
// day-off sheet.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart' show AuthTokensResponse;
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/domain/special_days.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';
import 'package:sheasy/features/schedule/domain/working_hours_providers.dart';
import 'package:sheasy/features/schedule/presentation/day_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/day_off_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/day_timeline.dart';
import 'package:sheasy/features/schedule/presentation/days_off_section.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/api/fake_backend.dart';
import '../../core/widgets/visual_check.dart';
import '../auth/auth_harness.dart';
import 'schedule_harness.dart';

ScheduleApi _both() => ScheduleApi(
      daysOff: [
        dayOff('d1', '2026-12-31', '2026-12-31'),
        dayOff('d2', '2027-01-01', '2027-01-05', label: 'Məzuniyyət'),
        dayOff('d3', '2027-01-08', '2027-01-08', label: 'Toy'),
      ],
      specialDays: [specialDay('2026-12-24'), specialDay('2027-01-07')],
    );

void main() {
  testWidgets('both kinds in one list by the first date', (t) async {
    await pumpSchedule(t, _both());
    expect(find.text('Xüsusi günlər'), findsOneWidget);
    expect(
        find.text('Bir günün saatlarını dəyişmək üçün Təqvimdə həmin günü açın'),
        findsOneWidget);
    final rows = find.byWidgetPredicate(
        (w) => w is SpecialDayListItem || w is DayOffListItem);
    expect([
      for (final row in rows.evaluate())
        [
          for (final x in find
              .descendant(of: find.byWidget(row.widget), matching: find.byType(Text))
              .evaluate())
            (x.widget as Text).data
        ]
    ], [
      ['24 dekabr, cümə axşamı', 'Xüsusi saatlar · 10:00\u00a0–\u2060\u00a017:00'],
      ['31 dekabr', 'Bütün gün bağlı'],
      ['1 – 5 yanvar', 'Məzuniyyət · bütün gün bağlı'],
      ['7 yanvar, cümə axşamı', 'Xüsusi saatlar · 10:00\u00a0–\u2060\u00a017:00'],
      ['8 yanvar', 'Toy · bütün gün bağlı'],
    ]);
    final handle = t.ensureSemantics();
    expect(
        find.bySemanticsLabel(
            '24 dekabr, cümə axşamı, Xüsusi saatlar · 10:00\u00a0–\u2060\u00a017:00. Redaktə et'),
        findsOneWidget);
    handle.dispose();
    await drain(t);
  });

  testWidgets('a tap: a special day → the date editor, any day off → its sheet',
      (t) async {
    await pumpSchedule(t, _both());
    for (final (row, date) in [
      ('24 dekabr, cümə axşamı', true),
      ('31 dekabr', false),
      ('1 – 5 yanvar', false),
    ]) {
      await tapText(t, row);
      expect(find.byType(DayEditorSheet), date ? findsOneWidget : findsNothing);
      expect(find.byType(DayOffEditorSheet), date ? findsNothing : findsOneWidget);
      await t.tap(find.byTooltip('Bağla').last);
      await settle(t);
    }
    await drain(t);
  });

  testWidgets('back to the usual schedule removes the row', (t) async {
    await pumpSchedule(t, _both());
    await tapText(t, '24 dekabr, cümə axşamı');
    await tapText(t, 'Adi qrafikə qaytar');
    await tapText(t, 'Qaytar');
    expect(find.text('24 dekabr, cümə axşamı'), findsNothing);
    expect(find.text('7 yanvar, cümə axşamı'), findsOneWidget);
    await drain(t);
  });

  for (final (row, buttons, daysOff) in [
    ('24 dekabr, cümə axşamı', ['Adi qrafikə qaytar', 'Qaytar'], false),
    ('24 dekabr', ['Sil', 'Sil'], true),
  ]) {
    testWidgets('$row removed → the conflicts banner follows the server', (t) async {
      final api = ScheduleApi(
        daysOff: [if (daysOff) dayOff('d1', '2026-12-24', '2026-12-24')],
        specialDays: [if (!daysOff) specialDay('2026-12-24')],
      );
      api.conflictsFn = () => conflictsBody([
            if (api.daysOff.isNotEmpty || api.specialDays.isNotEmpty) conflict('a1'),
          ]);
      await pumpSchedule(t, api);
      expect(find.text('1 qeyd qrafikdən kənardadır'), findsOneWidget);
      await tapText(t, row);
      for (final b in buttons) {
        await t.tap(find.text(b).last);
        await settle(t);
      }
      expect(find.text('1 qeyd qrafikdən kənardadır'), findsNothing);
      await drain(t);
    });
  }

  testWidgets('special days fail → the error, retry shows the list', (t) async {
    final api = _both()..specialDaysStatus = 500;
    await pumpSchedule(t, api);
    expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsOneWidget);
    expect(find.text('31 dekabr'), findsNothing);
    api.specialDaysStatus = 200;
    await tapText(t, 'Yenidən cəhd et');
    expect(find.text('24 dekabr, cümə axşamı'), findsOneWidget);
    await drain(t);
  });

  testWidgets('a range over special days names them, then they are gone',
      (t) async {
    final api = ScheduleApi(
        specialDays: [specialDay('2026-12-24'), specialDay('2026-12-28')]);
    await pumpSchedule(t, api);
    await tapText(t, 'İstirahət günü əlavə et');
    await tapText(t, 'Tarix aralığı');
    await t.tap(gridDay(20));
    await settle(t, 3);
    expect(find.textContaining('xüsusi saatlar silinəcək'), findsNothing);
    await t.tap(gridDay(26));
    await settle(t, 3);
    expect(find.text('Bu tarixlərdəki xüsusi saatlar silinəcək: 24\u00a0dekabr'),
        findsOneWidget);
    await tapText(t, 'Saxla');
    expect(api.writes, ['POST /v1/me/days-off']);
    expect(find.text('24 dekabr, cümə axşamı'), findsNothing);
    expect(find.text('28 dekabr, bazar ertəsi'), findsOneWidget);
    await drain(t);
  });

  testWidgets('rows at 320 pt and text ×2 are not cut', (t) async {
    t.view
      ..physicalSize = const Size(320, 900)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: Scaffold(
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(children: [
              SpecialDayListItem(
                  day: SpecialDay.fromJson(specialDay('2026-12-24')), onTap: () {}),
              DayOffListItem(
                  dayOff: DayOff.fromJson(dayOff('d', '2026-11-20', '2026-12-10',
                      label: 'Məzuniyyət və ailə tədbiri')),
                  ongoing: true,
                  onTap: () {}),
            ]),
          ),
        ),
      ),
    ));
    expect(t.takeException(), isNull);
    expectNotCut(t, find.byType(Column).first);
  });

  testWidgets('another account signs in, its week fails → not the old hours',
      (t) async {
    final api = ScheduleApi();
    final c = await pumpSchedule(t, api);
    final date = dateScheduleProvider(DateTime(2026, 12, 24));
    c.listen(date, (_, __) {});
    await settle(t);
    expect(c.read(date), isNotNull);
    api.weekStatus = 500;
    c.read(accountEpochProvider.notifier).state++;
    c.invalidate(workingHoursProvider);
    await t.pump();
    expect(c.read(date), isNull);
    await settle(t);
    expect(c.read(workingHoursProvider).hasError, isTrue);
    expect(c.read(date), isNull);
    await drain(t);
  });

  testWidgets('a week edit is not sent in another session', (t) async {
    final api = ScheduleApi();
    final c = await pumpSchedule(t, api);
    final gate = api.weekGate = Completer<void>();
    c.invalidate(workingHoursProvider);
    await t.pump();
    Object? error;
    final saving = c
        .read(workingHoursProvider.notifier)
        .change((w) => w)
        .catchError((Object e) => error = e);
    await c.read(sessionStoreProvider).startSession(
        AuthTokensResponse.fromJson(tokens('acc-2', 'ref-2')));
    c.read(accountEpochProvider.notifier).state++;
    gate.complete();
    await settle(t);
    await saving;
    expect(error, isA<ApiError>());
    expect(api.requests('PUT', '/v1/me/working-hours'), isEmpty);
    await drain(t);
  });

  test('sameDay: breaks in any order; two closed days are the same', () {
    DayState day(List<(int, int)> breaks, {bool on = true, int end = 1140}) =>
        DayState(
            isWorking: on,
            start: TimeOfDayMinutes(600),
            end: TimeOfDayMinutes(end),
            breaks: [
              for (final (a, b) in breaks)
                WorkBreak(start: TimeOfDayMinutes(a), end: TimeOfDayMinutes(b))
            ]);
    expect(sameDay(day([(780, 840), (900, 915)]), day([(900, 915), (780, 840)])),
        isTrue);
    expect(sameDay(day([(780, 840)]), day([])), isFalse);
    expect(sameDay(day([(780, 840)]), day([(780, 855)])), isFalse);
    expect(sameDay(day([]), day([], on: false)), isFalse);
    expect(sameDay(day([], on: false), day([(780, 840)], on: false, end: 900)),
        isTrue);
  });

  test('timeline axis: 08–20, wider in whole steps when the day is', () {
    DayState day(int start, int end) => DayState(
        isWorking: true,
        start: TimeOfDayMinutes(start),
        end: TimeOfDayMinutes(end),
        breaks: []);
    expect(timelineHours(day(600, 1140)), (8, 20));
    expect(timelineHours(day(600, 1260)), (8, 24));
    expect(timelineHours(day(420, 1140)), (7, 23));
    expect(timelineHours(day(0, 1425)), (0, 24));
  });
}
