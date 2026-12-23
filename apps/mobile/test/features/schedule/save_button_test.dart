// TECH-117: «Saxla» of the day, break and common break sheets.
import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';
import 'package:sheasy/features/schedule/presentation/break_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/sheet_helpers.dart';

import '../../core/widgets/visual_check.dart';
import '../auth/auth_harness.dart';
import 'schedule_harness.dart';

const _put = '/v1/me/working-hours';
final _button = find.descendant(
    of: find.byType(SheetFooter), matching: find.byType(FilledButton));

/// Opens a sheet of [kind]; [blocked]: with a value that cannot be saved.
Future<ScheduleApi> openSheet(WidgetTester t, String kind,
    {bool dark = false, bool blocked = false, List<Object>? week}) async {
  final api = ScheduleApi()..weekDays = week;
  if (kind == 'break') {
    await pumpAuth(t, api.fake,
        dark: dark,
        home: Scaffold(
            body: Align(
                alignment: Alignment.bottomCenter,
                child: BreakEditorSheet(
                    initial: WorkBreak(
                        start: TimeOfDayMinutes(blocked ? 900 : 780),
                        end: TimeOfDayMinutes(840)),
                    dayStart: TimeOfDayMinutes(600),
                    dayEnd: TimeOfDayMinutes(1140)))));
    return api;
  }
  await pumpSchedule(t, api, dark: dark);
  final row = kind == 'day' ? 'Bazar ertəsi' : 'Ümumi fasilə';
  await t.ensureVisible(find.text(row));
  await tapText(t, row);
  if (!blocked) return api;
  if (kind == 'day') {
    // The start goes past the end.
    await tapText(t, 'Başlama');
    await t.drag(find.byType(CupertinoPicker).first, const Offset(0, -36.0 * 11));
    await settle(t);
    await tapText(t, 'Başlama');
  } else {
    for (final day in ['Be', 'Ça', 'Çə', 'Ca', 'Cü', 'Şə']) {
      await tapText(t, day);
    }
  }
  return api;
}

Color? _fill(WidgetTester t) => t
    .widget<Material>(
        find.descendant(of: _button, matching: find.byType(Material)).first)
    .color;

void main() {
  for (final kind in ['day', 'break', 'common']) {
    for (final dark in [false, true]) {
      testWidgets('AC4: $kind, nothing to save, dark: $dark', (t) async {
        final calls = <MethodCall>[];
        t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform, (c) async {
          calls.add(c);
          return null;
        });
        addTearDown(() => t.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null));
        final api = await openSheet(t, kind, dark: dark, blocked: true);
        final tokens = dark ? AppTokens.dark : AppTokens.light;
        expect(saveEnabled(t), isFalse);
        expect(_fill(t), tokens.accentFillDisabled);
        expect(textColor(t, find.text('Saxla')), tokens.textOnAccentDisabled);
        await t.tap(_button);
        await settle(t);
        expect(_button, findsOneWidget);
        expect(api.requests('PUT', _put), isEmpty);
        expect(calls.where((c) => c.method == 'HapticFeedback.vibrate'), isEmpty);
        await drain(t);
      });
    }

    testWidgets('AC6: $kind at 320, text ×2: the label is whole', (t) async {
      await openSheet(t, kind);
      useTextScale(t, 2);
      t.view.physicalSize = const Size(320, 568);
      await settle(t);
      await loadInter(t);
      expect(t.takeException(), isNull);
      expectNotCut(t, _button);
      final label = t.getRect(find.text('Saxla'));
      expect(t.getRect(_button).intersect(label), label);
      expect(t.getRect(_button).bottom, lessThanOrEqualTo(568));
      await drain(t);
    });
  }

  for (final kind in ['day', 'common']) {
    testWidgets('AC5: $kind, saving: blue with a white spinner, one request',
        (t) async {
      // No breaks yet: «Saxla» of the common break has something to send.
      final api = await openSheet(t, kind, week: weekW());
      api.putGate = Completer<void>();
      await t.tap(_button);
      await settle(t, 3);
      expect(_fill(t), AppTokens.light.accentFill);
      expect(
          t
              .widget<CircularProgressIndicator>(find.descendant(
                  of: _button, matching: find.byType(CircularProgressIndicator)))
              .color,
          AppTokens.light.textOnAccent);
      await t.tap(_button);
      await settle(t, 3);
      expect(api.requests('PUT', _put), hasLength(1));
      api.putGate!.complete();
      await settle(t);
      expect(_button, findsNothing);
      await drain(t);
    });

    testWidgets('$kind: two taps on «Saxla» in one frame → one request',
        (t) async {
      final api = await openSheet(t, kind, week: weekW());
      api.putGate = Completer<void>();
      await t.tap(_button);
      await t.tap(_button);
      await settle(t, 3);
      expect(api.requests('PUT', _put), hasLength(1));
      api.putGate!.complete();
      await settle(t);
      await drain(t);
    });
  }
}
