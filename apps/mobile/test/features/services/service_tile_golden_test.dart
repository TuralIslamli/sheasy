import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/features/services/presentation/widgets/service_tile.dart';
import 'package:sheasy/l10n/app_localizations.dart';

Service _s(String name, {required bool visible}) => Service(
      id: name,
      name: name,
      durationMinutes: 45,
      priceAmount: '30.50',
      currency: 'AZN',
      isActive: true,
      publicVisible: visible,
      createdAt: DateTime.utc(2026, 12, 1),
      updatedAt: DateTime.utc(2026, 12, 1),
    );

Future<void> _pump(WidgetTester tester, ThemeMode mode) async {
  await tester.binding.setSurfaceSize(const Size(390, 200));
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
          ServiceTile(service: _s('Manikür', visible: true), onTap: () {}),
          ServiceTile(service: _s('Gel-lak örtük', visible: false), onTap: () {}, last: true),
        ]),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('ServiceTile golden — ${mode.name}', (tester) async {
      await _pump(tester, mode);
      await expectLater(find.byType(Scaffold),
          matchesGoldenFile('goldens/service_tile_${mode.name}.png'));
    });
  }
}
