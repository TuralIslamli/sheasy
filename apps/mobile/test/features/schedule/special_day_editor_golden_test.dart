import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/widgets/visual_check.dart';
import '../auth/auth_harness.dart';
import 'schedule_harness.dart';
import 'special_day_harness.dart';

/// FB-10: DayEditorSheet in the date mode, 320 pt, text ×1.3.
void main() {
  for (final dark in [false, true]) {
    for (final state in ['editor', 'edited', 'off', 'error']) {
      final name = '${state}_${dark ? 'dark' : 'light'}';
      testWidgets('date editor golden — $name', (t) async {
        final api = ScheduleApi(specialDays: [
          if (state == 'off') specialDay('2026-12-24'),
          if (state == 'error') specialDay('2026-12-24', end: '12:30'),
        ]);
        await openDate(t, api, thursday,
            dark: dark, size: const Size(320, 844), textScale: 1.3);
        if (state == 'edited') await shortenThursday(t);
        if (state == 'off') await toggleWorking(t);
        await loadInter(t);
        await expectLater(find.byType(MaterialApp),
            matchesGoldenFile('goldens/date_editor_$name.png'));
        await drain(t);
      });
    }
  }
}
