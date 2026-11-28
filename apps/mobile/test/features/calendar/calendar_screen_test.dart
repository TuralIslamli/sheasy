import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/week_strip.dart';
import 'package:sheasy/l10n/app_localizations.dart';

Future<void> _pump(
  WidgetTester tester, {
  required Widget child,
  bool isDark = true,
  Locale locale = const Locale('az'),
}) async {
  SharedPreferences.setMockInitialValues({'sheasy_dark': isDark});
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        locale: locale,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: const [Locale('az'), Locale('ru'), Locale('en')],
        home: child,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  // 23 Apr 2026 (Thursday) — matches the Figma frame: 3 scheduled today.
  final clock = DateTime(2026, 4, 23, 10);

  group('CalendarScreen', () {
    testWidgets('renders today summary + today appointments', (tester) async {
      await _pump(tester, child: CalendarScreen(clock: clock));

      expect(find.text('Bu gün'), findsOneWidget);
      expect(find.text('Könül Rəhimova'), findsOneWidget);
      expect(find.text('Murad Əliyev'), findsOneWidget);
      expect(find.text('Leyla Məmmədova'), findsOneWidget);
    });

    testWidgets('tapping another day updates the list', (tester) async {
      await _pump(tester, child: CalendarScreen(clock: clock));

      // Day 24 (Friday) holds different appointments than today (23).
      await tester.tap(
        find.descendant(
          of: find.byType(WeekStrip),
          matching: find.text('24'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tural İsmayılov'), findsOneWidget);
      expect(find.text('Könül Rəhimova'), findsNothing);
    });

    testWidgets('status filter narrows the list', (tester) async {
      await _pump(tester, child: CalendarScreen(clock: clock));

      // Today's three appointments are all "scheduled" → filtering by
      // "Tamamlandı" (completed) leaves the day empty.
      await tester.tap(find.text('Tamamlandı'));
      await tester.pumpAndSettle();

      expect(find.text('Qeyd yoxdur'), findsOneWidget);
      expect(find.text('Könül Rəhimova'), findsNothing);
    });

    testWidgets('switches to month view', (tester) async {
      await _pump(tester, child: CalendarScreen(clock: clock));

      expect(find.text('Ayı göstər'), findsOneWidget);
      await tester.tap(find.text('Ayı göstər'));
      await tester.pumpAndSettle();

      expect(find.text('Yığ'), findsOneWidget);
    });
  });
}
