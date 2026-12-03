import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../test_me.dart';

Future<void> _pumpHome(
  WidgetTester tester, {
  required ThemeMode mode,
}) async {
  SharedPreferences.setMockInitialValues(
      {'sheasy_dark': mode == ThemeMode.dark});

  await tester.binding.setSurfaceSize(const Size(390, 844));

  await tester.pumpWidget(
    ProviderScope(
      overrides: [meOverride],
      child: MaterialApp(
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
        home: Scaffold(
          backgroundColor:
              mode == ThemeMode.dark ? Colors.black : Colors.white,
          body: HomeScreen(clock: DateTime(2026, 6, 5, 13)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('HomeScreen golden — dark', (tester) async {
    await _pumpHome(tester, mode: ThemeMode.dark);
    await expectLater(
      find.byType(HomeScreen),
      matchesGoldenFile('goldens/home_screen_dark.png'),
    );
  }, skip: !_runGoldens);

  testWidgets('HomeScreen golden — light', (tester) async {
    await _pumpHome(tester, mode: ThemeMode.light);
    await expectLater(
      find.byType(HomeScreen),
      matchesGoldenFile('goldens/home_screen_light.png'),
    );
  }, skip: !_runGoldens);
}

// Golden tests rely on platform-specific font rendering. Run with:
//   flutter test --update-goldens test/features/home/home_screen_golden_test.dart
// and inspect goldens before checking in. The runs are skipped by default so
// CI on different platforms does not fail on pixel diffs.
const bool _runGoldens =
    bool.fromEnvironment('RUN_GOLDEN_TESTS', defaultValue: false);
