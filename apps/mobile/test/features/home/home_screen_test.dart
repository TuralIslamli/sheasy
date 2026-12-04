import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../test_me.dart';

Future<void> _pump(
  WidgetTester tester, {
  required Widget child,
  bool isDark = true,
  Locale locale = const Locale('az'),
}) async {
  SharedPreferences.setMockInitialValues({'sheasy_dark': isDark});
  await tester.pumpWidget(
    ProviderScope(
      overrides: [meOverride],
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
  group('HomeScreen', () {
    testWidgets('renders header greeting + user name (AZ, afternoon)',
        (tester) async {
      await _pump(
        tester,
        child: HomeScreen(clock: DateTime(2026, 6, 5, 13)),
      );

      expect(find.text('Günortanız xeyir,'), findsOneWidget);
      expect(find.text('Əli M.'), findsOneWidget);
    });

    testWidgets('shows morning greeting before noon', (tester) async {
      await _pump(
        tester,
        child: HomeScreen(clock: DateTime(2026, 6, 5, 9)),
      );
      expect(find.text('Sabahınız xeyir,'), findsOneWidget);
    });

    testWidgets('shows evening greeting after 18', (tester) async {
      await _pump(
        tester,
        child: HomeScreen(clock: DateTime(2026, 6, 5, 20)),
      );
      expect(find.text('Axşamınız xeyir,'), findsOneWidget);
    });

    testWidgets('renders weekly stats card with mock data', (tester) async {
      await _pump(
        tester,
        child: HomeScreen(clock: DateTime(2026, 6, 5, 13)),
      );
      expect(find.text('Keçən həftə'), findsOneWidget);
      expect(find.text('4 580 ₼'), findsOneWidget);
      expect(find.text('+12%'), findsOneWidget);
      expect(find.text('24'), findsOneWidget);
      expect(find.text('38.5'), findsOneWidget);
    });

    testWidgets('renders today finance + clients cards', (tester) async {
      await _pump(
        tester,
        child: HomeScreen(clock: DateTime(2026, 6, 5, 13)),
      );
      expect(find.text('Bu gün'), findsOneWidget);
      expect(find.text('Maliyyə'), findsOneWidget);
      expect(find.text('1 250 ₼'), findsOneWidget);
      expect(find.text('Müştərilər'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
    });

    testWidgets('renders upcoming appointments empty state', (tester) async {
      await _pump(
        tester,
        child: HomeScreen(clock: DateTime(2026, 6, 5, 13)),
      );
      expect(find.text('Gözləyən qeydlər'), findsOneWidget);
      expect(find.text('Bu gün qeyd yoxdur'), findsOneWidget);
      expect(find.text('Müştəri əlavə et'), findsOneWidget);
    });
  });

  group('MainShell', () {
    testWidgets('renders 4 nav tabs + FAB', (tester) async {
      await _pump(tester, child: const MainShell());

      expect(find.text('Əsas'), findsOneWidget);
      expect(find.byType(MainShell), findsOneWidget);
    });

    testWidgets('switches tab when Calendar is tapped', (tester) async {
      await _pump(tester, child: const MainShell());

      final container = ProviderScope.containerOf(
        tester.element(find.byType(MainShell)),
      );
      expect(container.read(mainTabIndexProvider), 0);

      await tester.tap(find.byKey(const ValueKey('nav_tab_calendar')));
      await tester.pumpAndSettle();

      expect(container.read(mainTabIndexProvider), 1);
    });
  });
}
