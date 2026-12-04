import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';
import 'package:sheasy/features/schedule/presentation/working_day_row.dart';
import 'package:sheasy/l10n/app_localizations.dart';

Widget _harness(DayState day, int index, ThemeMode mode) => MaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: mode,
      locale: const Locale('az'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: WorkingDayRow(
          weekdayIndex: index,
          day: day,
          isLast: false,
          onTap: () {},
        ),
      ),
    );

final _workingNoBreaks = DayState(
  isWorking: true,
  start: TimeOfDayMinutes(600),
  end: TimeOfDayMinutes(1140),
  breaks: [],
);

final _workingTwoBreaks = DayState(
  isWorking: true,
  start: TimeOfDayMinutes(600),
  end: TimeOfDayMinutes(1140),
  breaks: [
    WorkBreak(start: TimeOfDayMinutes(780), end: TimeOfDayMinutes(840)),
    WorkBreak(start: TimeOfDayMinutes(900), end: TimeOfDayMinutes(915)),
  ],
);

final _nonWorking = DayState(
  isWorking: false,
  start: TimeOfDayMinutes(600),
  end: TimeOfDayMinutes(1140),
  breaks: [],
);

// Golden tests rely on platform-specific font rendering (google_fonts fetches
// Inter at runtime). Skipped by default so CI on different platforms does not
// fail on pixel diffs or network. Run locally with:
//   flutter test --dart-define=RUN_GOLDEN_TESTS=true --update-goldens \
//     test/features/schedule/working_day_row_golden_test.dart
// Font bootstrap for golden runs is tracked in TECH-30.
const bool _runGoldens =
    bool.fromEnvironment('RUN_GOLDEN_TESTS', defaultValue: false);

void main() {
  for (final mode in [ThemeMode.dark, ThemeMode.light]) {
    final modeName = mode == ThemeMode.dark ? 'dark' : 'light';

    testWidgets('WorkingDayRow working-no-breaks $modeName', (tester) async {
      tester.view
        ..physicalSize = const Size(390, 100)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_harness(_workingNoBreaks, 0, mode));
      await tester.pump();
      await expectLater(
        find.byType(WorkingDayRow),
        matchesGoldenFile('goldens/working_day_row_no_breaks_$modeName.png'),
      );
    }, skip: !_runGoldens);

    testWidgets('WorkingDayRow working-two-breaks $modeName', (tester) async {
      tester.view
        ..physicalSize = const Size(390, 100)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_harness(_workingTwoBreaks, 1, mode));
      await tester.pump();
      await expectLater(
        find.byType(WorkingDayRow),
        matchesGoldenFile('goldens/working_day_row_two_breaks_$modeName.png'),
      );
    }, skip: !_runGoldens);

    testWidgets('WorkingDayRow non-working $modeName', (tester) async {
      tester.view
        ..physicalSize = const Size(390, 100)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_harness(_nonWorking, 6, mode));
      await tester.pump();
      await expectLater(
        find.byType(WorkingDayRow),
        matchesGoldenFile('goldens/working_day_row_non_working_$modeName.png'),
      );
    }, skip: !_runGoldens);
  }
}
