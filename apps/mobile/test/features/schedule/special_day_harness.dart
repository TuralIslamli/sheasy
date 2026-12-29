import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/presentation/special_day_editor.dart';

import '../auth/auth_harness.dart';
import 'schedule_harness.dart';

/// Thursday 24.12.2026: 10:00–19:00, break 13:00–14:00 by the week.
final thursday = DateTime(2026, 12, 24);

/// Sunday 27.12.2026: closed by the week.
final sunday = DateTime(2026, 12, 27);

/// The editor of [date] opened from a bare screen, whatever the entry point.
Future<void> openDate(
  WidgetTester tester,
  ScheduleApi api,
  DateTime date, {
  bool dark = true,
  Size size = const Size(390, 1200),
  double textScale = 1,
  Locale locale = const Locale('az'),
  MeResponse? me,
  List<Override> overrides = const [],
}) async {
  await pumpAuth(
    tester,
    api.fake,
    dark: dark,
    size: size,
    locale: locale,
    me: me,
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        // The sheet is a route of this navigator, so it gets the scale too.
        child: Navigator(
          onGenerateRoute: (_) => MaterialPageRoute(
            builder: (_) => Scaffold(
              body: Consumer(builder: (context, ref, _) {
                ref.watch(dateScheduleProvider(date));
                return TextButton(
                  onPressed: () => showSpecialDayEditor(context, ref, date),
                  child: const Text('open'),
                );
              }),
            ),
          ),
        ),
      ),
    ),
    overrides: [
      bakuTodayProvider.overrideWithValue(testToday),
      secureCacheProvider.overrideWithValue(NoCache()),
      ...overrides,
    ],
  );
  await tapText(tester, 'open');
}

/// Opens the wheel of [field] and moves the hours by [hours].
Future<void> moveHour(WidgetTester tester, String field, int hours) async {
  await tester.tap(find.text(field).last);
  await settle(tester, 3);
  await tester.drag(
      find.byType(CupertinoPicker).first, Offset(0, -36.0 * hours));
  await settle(tester, 8);
  await tester.tap(find.text(field).last);
  await settle(tester, 3);
}

/// 10:00–17:00 with the break 13:00–15:00, as in the spec's flow.
Future<void> shortenThursday(WidgetTester tester) async {
  await moveHour(tester, 'Bitmə', -2);
  await tester.tap(find.text('13:00\u00a0–\u2060\u00a014:00').first);
  await settle(tester);
  await moveHour(tester, 'Bitmə', 1);
  await tester.tap(find.widgetWithText(FilledButton, 'Saxla').last);
  await settle(tester);
}

Future<void> toggleWorking(WidgetTester tester) async {
  await tester.tap(find.byType(Switch));
  await settle(tester, 4);
}
