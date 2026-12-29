import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../test_me.dart';

/// Card golden — manual/online × 4 statuses and one without a client
/// (CLIENT-02), light + dark (UI-25 DoD).
/// Skipped by default; run with --dart-define=RUN_GOLDEN_TESTS=true
/// --update-goldens and inspect before checking in.
void main() {
  setUpAll(initBakuTime);

  Appointment make(AppointmentStatus status, AppointmentSource source,
          {bool deleted = false}) =>
      Appointment(
        id: '${status.name}-${source.name}',
        clientId: deleted ? null : 'c',
        clientName: deleted ? null : 'Könül Rəhimova',
        clientPhone: deleted || source == AppointmentSource.online
            ? null
            : '+994502221409',
        serviceId: null,
        serviceName: 'Manikür + gel-lak',
        durationMinutes: 90,
        priceAmount: '60.00',
        currency: 'AZN',
        startsAt: DateTime.utc(2026, 4, 23, 10),
        endsAt: DateTime.utc(2026, 4, 23, 11, 30),
        status: status,
        source: source,
        bookedName: source == AppointmentSource.online ? 'Könül R.' : null,
        notes: null,
      );

  Future<void> pump(WidgetTester tester, ThemeMode mode) async {
    await tester.binding.setSurfaceSize(const Size(390, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ProviderScope(overrides: [meOverride], child: MaterialApp(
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
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                for (final source in AppointmentSource.values)
                  for (final status in AppointmentStatus.values)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: AppointmentCard(
                        appointment: make(status, source),
                        onTap: () {},
                      ),
                    ),
                AppointmentCard(
                  appointment: make(AppointmentStatus.completed,
                      AppointmentSource.manual, deleted: true),
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    )));
    await tester.pumpAndSettle();
  }

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('AppointmentCard golden — ${mode.name}', (tester) async {
      await pump(tester, mode);
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/appointment_card_${mode.name}.png'),
      );
    }, skip: !_runGoldens);
  }
}

const bool _runGoldens =
    bool.fromEnvironment('RUN_GOLDEN_TESTS', defaultValue: false);
