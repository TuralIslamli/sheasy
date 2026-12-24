// TECH-135 item 2: the indicator does not move anything in the row.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/features/schedule/presentation/conflict_list_item.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import 'schedule_harness.dart';

void main() {
  setUpAll(initBakuTime);

  for (final phone in [true, false]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('loading keeps the layout: phone $phone, text ×$scale',
          (t) async {
        t.view
          ..physicalSize = const Size(320, 700)
          ..devicePixelRatio = 1;
        addTearDown(t.view.reset);

        Future<List<Rect>> layout({required bool loading}) async {
          await t.pumpWidget(MaterialApp(
            locale: const Locale('az'),
            theme: AppTheme.light,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (c, child) => MediaQuery(
                data: MediaQuery.of(c)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!),
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: ConflictListItem(
                    conflict: ScheduleConflict.fromJson(conflict('a1')),
                    onOpen: () {},
                    onCall: phone ? () {} : null,
                    loading: loading),
              ),
            ),
          ));
          await t.pump();
          expect(find.byType(CircularProgressIndicator),
              loading ? findsOneWidget : findsNothing);
          final parts = find.descendant(
              of: find.byType(ConflictListItem),
              matching: find.byWidgetPredicate((w) =>
                  w is Text || w is InkWell || w is Container));
          return [
            t.getRect(find.byType(ConflictListItem)),
            for (var i = 0; i < parts.evaluate().length; i++)
              t.getRect(parts.at(i)),
          ];
        }

        final idle = await layout(loading: false);
        expect(idle.length, greaterThan(6));
        expect(await layout(loading: true), idle);
      });
    }
  }
}
