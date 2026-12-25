import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/unsaved_dialog.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';

import '../../features/calendar/appointments_harness.dart';

/// TECH-81 item 6: the dimmed background is «Bağla», not Flutter's «Kətan» of
/// a sheet or «İmtina edin» of a dialog.
void main() {
  setUpAll(initBakuTime);

  test('every sheet and dialog names its background', () {
    final call = RegExp(r'\b(showModalBottomSheet|showDialog)\b[^;]{0,60}?\(\s*'
        r'context: \w+,\s*(\S+ \S+)');
    var calls = 0;
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final code = f.readAsLinesSync()
          .where((l) => !l.trimLeft().startsWith('//'))
          .join('\n');
      final all = RegExp(r'\b(showModalBottomSheet|showDialog)\b').allMatches(code);
      final named = call.allMatches(code)
          .where((m) => m[2] == 'barrierLabel: AppLocalizations.of(context).close,');
      expect(named.length, all.length, reason: f.path);
      calls += all.length;
    }
    expect(calls, greaterThan(15));
  });

  // The background is in the semantics tree on iOS and macOS.
  final iOS = TargetPlatformVariant.only(TargetPlatform.iOS);

  testWidgets('the appointment card and a dialog over it', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpScreen(tester,
        api: AppointmentsApi([
          appt(
              id: 'a1',
              startsAt: '2026-04-23T06:00:00Z',
              endsAt: '2026-04-23T07:00:00Z'),
        ]),
        home: CalendarScreen(clock: DateTime.utc(2026, 4, 23, 8)));
    final material = MaterialLocalizations.of(tester.element(find.byType(CalendarScreen)));
    void check() {
      expect(find.semantics.byLabel('Bağla'), findsOne);
      expect(find.semantics.byLabel(material.scrimLabel), findsNothing);
      expect(find.semantics.byLabel(material.modalBarrierDismissLabel), findsNothing);
    }

    await tester.tap(find.byType(AppointmentCard));
    await tester.pumpAndSettle();
    check();
    confirmUnsaved(tester.element(find.byType(AppointmentDetailSheet))).ignore();
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    check();
    semantics.dispose();
  }, variant: iOS);
}
