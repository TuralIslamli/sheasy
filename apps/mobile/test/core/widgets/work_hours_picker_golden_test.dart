// Golden for WorkHoursPicker (UI-22 DoD). Excluded from CI like the other
// goldens: run on macOS with `flutter test --update-goldens test/core/widgets`.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/core/widgets/work_hours_picker.dart';
import 'package:sheasy/l10n/app_localizations.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets('WorkHoursPicker · ${dark ? 'dark' : 'light'}', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        locale: const Locale('az'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: WorkHoursPicker(value: WorkHours.initial, onChanged: (_) {}),
          ),
        ),
      ));
      await expectLater(find.byType(WorkHoursPicker),
          matchesGoldenFile('goldens/work_hours_picker_${dark ? 'dark' : 'light'}.png'));
    });

    // FB-12 DoD (TECH-64 M-16): the break block on a small phone, large text.
    testWidgets('WorkHoursPicker · break block · 320 pt ×1.3 · ${dark ? 'dark' : 'light'}',
        (tester) async {
      tester.view
        ..physicalSize = const Size(320, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(MaterialApp(
        theme: dark ? AppTheme.dark : AppTheme.light,
        locale: const Locale('az'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: WorkHoursPicker(value: WorkHours.initial, onChanged: (_) {}),
          ),
        ),
      ));
      expect(WorkHours.initial.breakOn, isTrue);
      await expectLater(
          find.byType(WorkHoursPicker),
          matchesGoldenFile(
              'goldens/work_hours_picker_break_${dark ? 'dark' : 'light'}.png'));
    });
  }
}
