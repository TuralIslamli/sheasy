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
    });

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
    });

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
    });
  }
}
