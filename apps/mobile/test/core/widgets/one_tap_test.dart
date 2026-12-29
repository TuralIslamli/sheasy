// TECH-114 rules 1 and 5 for every button built on `OneTap`.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/core/widgets/primary_button.dart';

void main() {
  testWidgets('no press until the future of the last one ends; a failure too',
      (t) async {
    var calls = 0;
    var fail = false;
    final answer = Completer<void>();
    await t.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: PrimaryButton(
            label: 'Go',
            busy: false,
            onPressed: () {
              calls++;
              return fail ? Future.error(StateError('x')) : answer.future;
            })));
    Focus.of(t.element(find.text('Go'))).requestFocus();
    await t.pump();
    Future<void> enter() => t.sendKeyEvent(LogicalKeyboardKey.enter);
    await enter();
    await enter();
    await t.tap(find.text('Go'));
    await t.pump();
    await enter();
    expect(calls, 1);
    answer.complete();
    await t.pump();

    fail = true;
    final errors = <Object>[];
    runZonedGuarded(
        () => t.widget<FilledButton>(find.byType(FilledButton)).onPressed!(),
        (e, _) => errors.add(e));
    expect(calls, 2);
    await t.pump();
    expect(errors, [isStateError]);
    fail = false;
    await enter();
    expect(calls, 3);
  });
}
