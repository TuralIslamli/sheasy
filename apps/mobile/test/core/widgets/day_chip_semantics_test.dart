import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/core/widgets/work_hours_picker.dart';
import 'package:sheasy/features/schedule/presentation/sheet_helpers.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// TECH-64 M-14: what the screen reader gets for a weekday button.
void main() {
  Future<void> pump(WidgetTester tester, String locale, Widget child) =>
      tester.pumpWidget(MaterialApp(
        locale: Locale(locale),
        theme: AppTheme.light,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ));

  void expectDay(WidgetTester tester, String name,
      {required bool selected, bool enabled = true}) {
    final data =
        tester.getSemantics(find.bySemanticsLabel(name)).getSemanticsData();
    expect(data.label, name);
    expect(
        tester.getSemantics(find.bySemanticsLabel(name)),
        containsSemantics(
            isButton: true,
            hasEnabledState: true,
            isEnabled: enabled,
            hasSelectedState: true,
            isSelected: selected,
            hasToggledState: false),
        reason: name);
    expect(data.hasAction(SemanticsAction.tap), enabled, reason: name);
  }

  for (final (locale, monday) in [
    ('az', 'Bazar ertəsi'),
    ('ru', 'Понедельник'),
    ('en', 'Monday'),
  ]) {
    testWidgets('onboarding [$locale]: every day is an enabled button; a tap '
        'flips «selected»', (tester) async {
      final h = tester.ensureSemantics();
      final names = lookupAppLocalizations(Locale(locale))
          .weekday_full_names
          .split(',');
      expect(names.first, monday);
      var hours = WorkHours.initial; // Mon–Sat
      await pump(
          tester,
          locale,
          StatefulBuilder(
            builder: (_, setState) => WorkHoursPicker(
                value: hours, onChanged: (v) => setState(() => hours = v)),
          ));
      for (var d = 0; d < 7; d++) {
        expectDay(tester, names[d], selected: d < 6);
      }
      tester.semantics.tap(find.semantics.byLabel(monday));
      await tester.pump();
      expectDay(tester, monday, selected: false);
      h.dispose();
    });
  }

  testWidgets('onboarding while saving: disabled, no tap action', (tester) async {
    final h = tester.ensureSemantics();
    await pump(
        tester,
        'az',
        WorkHoursPicker(
            value: WorkHours.initial, enabled: false, onChanged: (_) {}));
    expectDay(tester, 'Bazar ertəsi', selected: true, enabled: false);
    h.dispose();
  });

  // TECH-64 M-17: the time cells say whether they are available.
  for (final enabled in [true, false]) {
    testWidgets('onboarding time cells, enabled: $enabled', (tester) async {
      final h = tester.ensureSemantics();
      await pump(
          tester,
          'az',
          WorkHoursPicker(
              value: WorkHours.initial, enabled: enabled, onChanged: (_) {}));
      final cells = find.bySemanticsLabel(RegExp(r', .*\d\d:\d\d$'));
      expect(cells, findsAtLeastNWidgets(2));
      for (var i = 0; i < cells.evaluate().length; i++) {
        final node = tester.getSemantics(cells.at(i));
        expect(
            node,
            containsSemantics(
                isButton: true, hasEnabledState: true, isEnabled: enabled));
        expect(node.getSemanticsData().hasAction(SemanticsAction.tap), enabled);
      }
      h.dispose();
    });
  }

  testWidgets('«İş qrafiki» day chip: the same', (tester) async {
    final h = tester.ensureSemantics();
    var on = false;
    await pump(
        tester,
        'az',
        StatefulBuilder(
          builder: (_, setState) => DayChip(
              label: 'Be',
              semanticLabel: 'Bazar ertəsi',
              selected: on,
              onTap: () => setState(() => on = !on)),
        ));
    expectDay(tester, 'Bazar ertəsi', selected: false);
    tester.semantics.tap(find.semantics.byLabel('Bazar ertəsi'));
    await tester.pump();
    expectDay(tester, 'Bazar ertəsi', selected: true);
    h.dispose();
  });
}
