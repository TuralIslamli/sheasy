import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/features/schedule/presentation/conflict_list_item.dart';
import 'package:sheasy/l10n/app_localizations.dart';

ScheduleConflict _c(String reason, {String? phone, bool deleted = false}) => ScheduleConflict.fromJson({
      'appointmentId': 'a1',
      'startsAt': '2026-12-15T08:00:00Z',
      'endsAt': '2026-12-15T08:45:00Z',
      'localDate': '2026-12-15',
      'localTime': '12:00',
      'serviceName': 'Manikür + gel-lak',
      'source': 'manual',
      'client': deleted
          ? null
          : {'id': 'c1', 'name': 'Səbinə Quliyeva', 'phoneNumber': phone},
      'reason': reason,
    });

void main() {
  setUpAll(initBakuTime);

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('ConflictListItem golden — ${mode.name}', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 480));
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
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(children: [
                ConflictListItem(
                    conflict: _c('day_off', phone: '+994502221409'),
                    onOpen: () {},
                    onCall: () {}),
                ConflictListItem(
                    conflict: _c('outside_working_hours'), onOpen: () {}),
                ConflictListItem(
                    conflict: _c('day_off', deleted: true), onOpen: () {}, last: true),
              ]),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await expectLater(find.byType(Scaffold),
          matchesGoldenFile('goldens/conflict_list_item_${mode.name}.png'));
    });
  }
}
