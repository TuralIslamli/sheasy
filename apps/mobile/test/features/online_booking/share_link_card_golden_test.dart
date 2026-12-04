import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/features/online_booking/presentation/widgets/share_link_card.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// ShareLinkCard golden — light + dark (UI-28 DoD).
/// Skipped by default; run with --dart-define=RUN_GOLDEN_TESTS=true
/// --update-goldens and inspect before checking in.
void main() {
  Future<void> pump(WidgetTester tester, ThemeMode mode) async {
    await tester.binding.setSurfaceSize(const Size(390, 320));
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
          body: Padding(
            padding: const EdgeInsets.all(20),
            child: ShareLinkCard(
              publicUrl: 'https://sheasy.az/ali-m',
              onCopy: () {},
              onShare: () {},
              onEdit: () {},
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('ShareLinkCard golden — ${mode.name}', (tester) async {
      await pump(tester, mode);
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/share_link_card_${mode.name}.png'),
      );
    }, skip: !_runGoldens);
  }
}

const bool _runGoldens =
    bool.fromEnvironment('RUN_GOLDEN_TESTS', defaultValue: false);
