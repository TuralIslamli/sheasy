import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/features/schedule/presentation/days_off_section.dart';
import 'package:sheasy/l10n/app_localizations.dart';

DayOff _d(String start, String end, {String? label}) => DayOff(
    id: start, start: parseYmd(start), end: parseYmd(end), label: label);

void main() {
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('DayOffListItem golden — ${mode.name}', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 260));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: const Locale('az'),
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: const [Locale('az'), Locale('ru'), Locale('en')],
        home: Builder(
          builder: (context) => Scaffold(
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            body: Column(children: [
              DayOffListItem(
                  dayOff: _d('2026-11-20', '2027-01-05', label: 'Məzuniyyət'),
                  ongoing: true),
              DayOffListItem(dayOff: _d('2026-12-31', '2026-12-31'), ongoing: false),
              DayOffListItem(
                  dayOff: _d('2027-02-10', '2027-02-12', label: 'Toy'),
                  ongoing: false,
                  last: true),
            ]),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await expectLater(find.byType(Scaffold),
          matchesGoldenFile('goldens/day_off_list_item_${mode.name}.png'));
    });
  }
}
