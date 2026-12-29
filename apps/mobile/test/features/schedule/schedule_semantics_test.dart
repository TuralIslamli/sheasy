// TECH-64 M-17: what the screen reader gets for the schedule elements.
import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';
import 'package:sheasy/features/schedule/presentation/break_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/conflict_list_item.dart';
import 'package:sheasy/features/schedule/presentation/conflicts_banner.dart';
import 'package:sheasy/features/schedule/presentation/date_range_picker.dart';
import 'package:sheasy/features/schedule/presentation/day_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/working_day_row.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../auth/auth_harness.dart';
import 'schedule_harness.dart';

Future<void> _pump(WidgetTester t, Widget child) {
  initBakuTime();
  t.view
    ..physicalSize = const Size(390, 1600)
    ..devicePixelRatio = 1;
  addTearDown(t.view.reset);
  return t.pumpWidget(MaterialApp(
    locale: const Locale('az'),
    theme: AppTheme.light,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: SingleChildScrollView(child: child)),
  ));
}

/// An element with an enabled state and, when enabled, a tap action.
void _expect(WidgetTester t, Pattern label, {bool enabled = true}) {
  final node = t.getSemantics(find.bySemanticsLabel(label).first);
  expect(node, containsSemantics(hasEnabledState: true, isEnabled: enabled),
      reason: '$label');
  expect(node.getSemanticsData().hasAction(SemanticsAction.tap), enabled,
      reason: '$label');
}

Future<void> _tap(WidgetTester t, Pattern label) async {
  t.semantics.tap(find.semantics.byLabel(label).first);
  await t.pumpAndSettle();
}

/// Every node of the tree now on the screen.
List<SemanticsData> _nodes(WidgetTester t) {
  final all = <SemanticsData>[];
  void walk(SemanticsNode n) {
    all.add(n.getSemanticsData());
    n.visitChildren((c) {
      walk(c);
      return true;
    });
  }

  walk(t.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!);
  return all;
}

/// No button or switch that says «available» without a tap action.
void _expectNoDeadControls(WidgetTester t, String where) {
  final controls = [
    for (final d in _nodes(t))
      if (d.flagsCollection.isButton ||
          d.flagsCollection.isToggled != Tristate.none)
        d
  ];
  expect(controls, isNotEmpty, reason: where);
  expect([
    for (final d in controls)
      if (d.flagsCollection.isEnabled != Tristate.isFalse &&
          !d.hasAction(SemanticsAction.tap))
        d.label
  ], isEmpty, reason: where);
}

DayState _day() => DayState(
      isWorking: true,
      start: TimeOfDayMinutes(600),
      end: TimeOfDayMinutes(1140),
      breaks: [],
    );

void main() {
  testWidgets('working day row on «İş qrafiki»', (t) async {
    final h = t.ensureSemantics();
    var taps = 0;
    await _pump(
        t,
        WorkingDayRow(
            weekdayIndex: 0, day: _day(), isLast: false, onTap: () => taps++));
    _expect(t, RegExp('^Bazar ertəsi'));
    await _tap(t, RegExp('^Bazar ertəsi'));
    expect(taps, 1);
    h.dispose();
  });

  testWidgets('day sheet: working-day switch and time cells; unavailable while saving',
      (t) async {
    final h = t.ensureSemantics();
    final saving = Completer<void>();
    await _pump(
        t,
        DayEditorSheet(
            weekdayIndex: 0, initial: _day(), onSave: (_, __) => saving.future));
    const toggle = 'İş günü';
    void expectSwitch(bool on, {bool enabled = true}) {
      _expect(t, toggle, enabled: enabled);
      expect(t.getSemantics(find.bySemanticsLabel(toggle)),
          containsSemantics(hasToggledState: true, isToggled: on));
    }

    expectSwitch(true);
    await _tap(t, toggle);
    expectSwitch(false);
    await _tap(t, toggle);
    expectSwitch(true);
    _expect(t, 'Başlama 10:00');
    _expect(t, 'Bitmə 19:00');
    await _tap(t, 'Başlama 10:00');
    expect(find.byType(CupertinoPicker), findsNWidgets(2));
    await _tap(t, 'Başlama 10:00');

    await t.tap(find.text('Saxla'));
    await t.pump();
    expectSwitch(true, enabled: false);
    _expect(t, 'Başlama 10:00', enabled: false);
    _expect(t, 'Bitmə 19:00', enabled: false);
    saving.complete();
    await t.pumpAndSettle();
    h.dispose();
  });

  testWidgets('day sheet: everything is locked while saving, back after an error',
      (t) async {
    final h = t.ensureSemantics();
    final saving = Completer<void>();
    await _pump(
        t,
        DayEditorSheet(
            weekdayIndex: 0,
            initial: _day().copyWith(breaks: [
              WorkBreak(start: TimeOfDayMinutes(780), end: TimeOfDayMinutes(840))
            ]),
            onSave: (_, __) => saving.future));
    bool canTap(Pattern label) => t
        .getSemantics(find.bySemanticsLabel(label).first)
        .getSemanticsData()
        .hasAction(SemanticsAction.tap);
    final controls = <Pattern>[
      'İş günü',
      'Başlama 10:00',
      'Bitmə 19:00',
      '13:00\u00a0–\u2060\u00a014:00',
      'Fasilə əlavə et',
      'Çərşənbə axşamı',
    ];
    IconButton trash() => t.widget(find.ancestor(
        of: find.byIcon(LucideIcons.trash2), matching: find.byType(IconButton)));

    await _tap(t, 'Başlama 10:00');
    expect(find.byType(CupertinoPicker), findsNWidgets(2));
    await t.tap(find.text('Saxla'));
    await t.pump();
    // An open wheel would still change the hours.
    expect(find.byType(CupertinoPicker), findsNothing);
    for (final c in controls) {
      expect(canTap(c), isFalse, reason: '$c');
    }
    expect(trash().onPressed, isNull);

    saving.completeError(Exception('no'));
    await t.pumpAndSettle();
    expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsOneWidget);
    for (final c in controls) {
      expect(canTap(c), isTrue, reason: '$c');
    }
    expect(trash().onPressed, isNotNull);
    h.dispose();
  });

  testWidgets('M-18: a day switched off, not saved → the error is in the sheet',
      (t) async {
    final h = t.ensureSemantics();
    await _pump(
        t,
        DayEditorSheet(
            weekdayIndex: 0,
            initial: _day(),
            onSave: (_, __) async => throw Exception('no')));
    await _tap(t, 'İş günü');
    await t.tap(find.text('Saxla'));
    await t.pumpAndSettle();
    expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsOneWidget);
    _expect(t, 'İş günü');
    expect(saveEnabled(t), isTrue);
    h.dispose();
  });

  testWidgets('«Ümumi fasilə»: locked while saving, back after an error',
      (t) async {
    final h = t.ensureSemantics();
    final api = ScheduleApi()
      ..putGate = Completer<void>()
      ..putStatus = 500;
    await pumpSchedule(t, api);
    await tapText(t, 'Ümumi fasilə');
    await t.tap(find.bySemanticsLabel(RegExp('^Başlama ')).last);
    await settle(t);
    await t.drag(find.byType(CupertinoPicker).first, const Offset(0, 40));
    await settle(t);
    final start = RegExp('^Başlama ');
    await t.tap(find.text('Saxla'));
    await t.pump();
    expect(find.byType(CupertinoPicker), findsNothing);
    _expect(t, start, enabled: false);
    _expect(t, 'Bazar ertəsi', enabled: false);
    api.putGate!.complete();
    await settle(t);
    expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsOneWidget);
    _expect(t, start);
    _expect(t, 'Bazar ertəsi');
    h.dispose();
    await drain(t);
  });

  testWidgets('no working days: «Ümumi fasilə» is unavailable', (t) async {
    final h = t.ensureSemantics();
    await pumpSchedule(
        t,
        ScheduleApi()
          ..weekDays = [for (var wd = 1; wd <= 7; wd++) whDay(wd, on: false)]);
    _expect(t, RegExp('^Ümumi fasilə'), enabled: false);
    h.dispose();
    await drain(t);
  });

  testWidgets('the screen and its sheets: no available control without a tap',
      (t) async {
    final h = t.ensureSemantics();
    await pumpSchedule(
        t,
        ScheduleApi(
            daysOff: [dayOff('d1', '2026-12-20', '2026-12-22')],
            conflicts: conflictsBody([conflict('a1')])));
    _expectNoDeadControls(t, 'screen');

    await tapText(t, 'Bazar ertəsi');
    _expectNoDeadControls(t, 'day');
    await tapText(t, 'Fasilə əlavə et');
    _expectNoDeadControls(t, 'break');
    await t.tap(find.byTooltip('Bağla').last);
    await settle(t);
    await t.tap(find.byTooltip('Bağla').last);
    await settle(t);

    await tapText(t, 'Ümumi fasilə');
    _expectNoDeadControls(t, 'common break');
    await t.tap(find.byTooltip('Bağla').last);
    await settle(t);

    await tapText(t, 'İstirahət günü əlavə et');
    _expectNoDeadControls(t, 'day off and date picker');
    await t.tap(find.byTooltip('Bağla').last);
    await settle(t);

    await t.tap(find.byType(ConflictsBanner));
    await settle(t);
    expect(find.byType(ConflictListItem), findsOneWidget);
    _expectNoDeadControls(t, 'conflicts');
    h.dispose();
    await drain(t);
  });

  testWidgets('break sheet: time cells', (t) async {
    final h = t.ensureSemantics();
    await _pump(
        t,
        BreakEditorSheet(
            dayStart: TimeOfDayMinutes(600), dayEnd: TimeOfDayMinutes(1140)));
    _expect(t, 'Başlama 14:30');
    _expect(t, 'Bitmə 15:30');
    await _tap(t, 'Bitmə 15:30');
    expect(find.byType(CupertinoPicker), findsNWidgets(2));
    h.dispose();
  });

  testWidgets('date picker: a day; outside the range it is unavailable', (t) async {
    final h = t.ensureSemantics();
    final picked = <DateTime>[];
    await _pump(
        t,
        DateRangePicker(
            today: testToday,
            start: testToday,
            end: testToday,
            minDate: testToday,
            maxDate: DateTime(2027, 12, 6),
            onTap: picked.add));
    _expect(t, '8 dekabr');
    _expect(t, '5 dekabr', enabled: false);
    await _tap(t, '8 dekabr');
    expect(picked.single.day, 8);
    h.dispose();
  });

  testWidgets('conflict row opens the appointment', (t) async {
    final h = t.ensureSemantics();
    var opened = 0;
    await _pump(
        t,
        ConflictListItem(
            conflict: ScheduleConflict.fromJson(conflict('a1')),
            onOpen: () => opened++));
    final label = RegExp('Səbinə Quliyeva');
    _expect(t, label);
    await _tap(t, label);
    expect(opened, 1);
    h.dispose();
  });

  testWidgets('«Ümumi fasilə» row and the day off «Gün / Tarix aralığı»', (t) async {
    final h = t.ensureSemantics();
    await pumpSchedule(t, ScheduleApi());
    await t.ensureVisible(find.text('Ümumi fasilə'));
    final row = RegExp('^Ümumi fasilə:');
    _expect(t, row);
    t.semantics.tap(find.semantics.byLabel(row));
    await settle(t);
    expect(find.byTooltip('Bağla'), findsOneWidget);
    await t.tap(find.byTooltip('Bağla'));
    await settle(t);

    await t.ensureVisible(find.text('İstirahət günü əlavə et'));
    await tapText(t, 'İstirahət günü əlavə et');
    _expect(t, 'Gün');
    _expect(t, 'Tarix aralığı');
    t.semantics.tap(find.semantics.byLabel('Tarix aralığı'));
    await settle(t);
    expect(t.getSemantics(find.bySemanticsLabel('Tarix aralığı')),
        containsSemantics(isSelected: true));
    h.dispose();
    await drain(t);
  });
}
