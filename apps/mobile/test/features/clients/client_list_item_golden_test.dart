import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/clients/presentation/widgets/client_list_item.dart';
import 'package:sheasy/l10n/app_localizations.dart';

Client _c(String name, {String? phone, int visits = 0, DateTime? last}) => Client(
      id: name,
      name: name,
      phoneNumber: phone,
      visitsCount: visits,
      lastVisitAt: last,
      totalSpentAmount: '0.00',
      currency: 'AZN',
      createdAt: DateTime.utc(2026, 11, 1),
      updatedAt: DateTime.utc(2026, 11, 1),
    );

void main() {
  setUpAll(initBakuTime);

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('ClientListItem golden — ${mode.name}', (tester) async {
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
              ClientListItem(
                  client: _c('Leyla Məmmədova',
                      phone: '+994559876543', visits: 8, last: DateTime.utc(2026, 11, 26)),
                  onTap: () {}),
              ClientListItem(client: _c('Aysel Hüseynova'), onTap: () {}, last: true),
            ]),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await expectLater(find.byType(Scaffold),
          matchesGoldenFile('goldens/client_list_item_${mode.name}.png'));
    });
  }
}
