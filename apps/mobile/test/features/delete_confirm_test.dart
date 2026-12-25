import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/core/widgets/confirm_dialog.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../core/api/fake_backend.dart';
import '../core/widgets/visual_check.dart';
import 'auth/auth_harness.dart';
import 'schedule/schedule_harness.dart';
import 'services/services_screen_test.dart' show ServicesApi, pumpServices, svc;

const _offline = 'İnternet bağlantısı yoxdur';
const _generic = 'Xəta baş verdi. Yenidən cəhd edin';
const _tooMany = 'Çox sayda sorğu. Sonra yenidən cəhd edin';

/// One place that deletes on the server (TECH-103, AC6–AC11).
class _Place {
  _Place(this.name, this.fake, this.open,
      {required this.button,
      required this.method,
      required this.stillThere,
      required this.removeOnServer});

  final String name;
  final FakeBackend fake;
  final Future<void> Function(WidgetTester t) open;

  /// The button under the form that asks.
  final String button;
  final String method;

  /// The row in the list under the form.
  final String stillThere;
  final void Function() removeOnServer;

  int get sent => fake.requests.where((r) => r.method == method).length;
  bool get isBreak => method == 'PUT';
}

_Place _break() {
  final api = ScheduleApi();
  return _Place('common break', api.fake, (t) async {
    await pumpSchedule(t, api);
    await t.ensureVisible(find.text('Ümumi fasilə'));
    await tapText(t, 'Ümumi fasilə');
  },
      button: 'Fasiləni sil',
      method: 'PUT',
      stillThere: '13:00 – 14:00 · 6 gün',
      removeOnServer: () {});
}

_Place _service() {
  final api = ServicesApi([svc('a', 'Manikür', 45, '30.00')]);
  return _Place('service', api.fake, (t) async {
    await pumpServices(t, api);
    await tapText(t, 'Manikür');
  },
      button: 'Sil',
      method: 'DELETE',
      stillThere: 'Manikür',
      removeOnServer: api.items.clear);
}

_Place _dayOff() {
  final api = ScheduleApi(daysOff: [dayOff('d2', '2026-12-31', '2026-12-31')]);
  return _Place('day off', api.fake, (t) async {
    await pumpSchedule(t, api);
    await tapText(t, '31 dekabr');
  },
      button: 'Sil',
      method: 'DELETE',
      stillThere: '31 dekabr',
      removeOnServer: api.daysOff.clear);
}

final _dialog = find.byType(ConfirmDialog);
Finder _in(String text) =>
    find.descendant(of: _dialog, matching: find.text(text));
bool _enabled(WidgetTester t, String text) =>
    t
        .widget<FilledButton>(
            find.ancestor(of: _in(text), matching: find.byType(FilledButton)))
        .onPressed !=
    null;
bool _busyDialog(WidgetTester t) => find
    .descendant(of: _dialog, matching: find.byType(CircularProgressIndicator))
    .evaluate()
    .isNotEmpty;

Future<void> _ask(WidgetTester t, _Place p) async {
  await p.open(t);
  await tapText(t, p.button);
}

/// Taps «Sil» in the dialog and answers the request.
Future<void> _confirm(WidgetTester t, _Place p,
    {(int, Object)? answer, bool offline = false}) async {
  final write = p.fake.write = Completer<(int, Object)?>();
  await t.tap(_in('Sil'));
  await settle(t, 3);
  if (offline) {
    write.completeError(DioException.connectionError(
        requestOptions: RequestOptions(), reason: 'offline'));
  } else {
    write.complete(answer);
  }
  await settle(t);
  p.fake.write = null;
}

/// As a screen reader does it: twice before the next frame, with no pointer.
void _activateTwice(WidgetTester t, Finder f) {
  final node = t.getSemantics(f);
  for (var i = 0; i < 2; i++) {
    node.owner!.performAction(node.id, SemanticsAction.tap);
  }
}

/// The dialog and the form are gone, the list no longer has the item.
void _expectDeleted(_Place p) {
  expect(_dialog, findsNothing);
  expect(find.byType(BottomSheet), findsNothing);
  expect(find.text(p.isBreak ? 'Təyin edilməyib' : p.stillThere),
      p.isBreak ? findsOneWidget : findsNothing);
}

void main() {
  for (final make in [_break, _service, _dayOff]) {
    final name = make().name;
    group(name, () {
      testWidgets(
          'TECH-103 AC6: in flight — spinner, «Geri» off, cannot be '
          'closed', (tester) async {
        final p = make();
        await _ask(tester, p);
        final write = p.fake.write = Completer<(int, Object)?>();
        await tester.tap(_in('Sil'));
        await settle(tester, 3);
        expect(_busyDialog(tester), isTrue);
        expect(_enabled(tester, 'Geri'), isFalse);
        await tester.binding.handlePopRoute();
        await tester.tapAt(const Offset(5, 5));
        await settle(tester, 6);
        expect(_dialog, findsOneWidget);
        write.complete(null);
        await settle(tester);
        _expectDeleted(p);
        expect(p.sent, 1);
        await drain(tester);
      });

      testWidgets('TECH-103 AC7: two taps on «Sil» in one frame → one request',
          (tester) async {
        final p = make();
        await _ask(tester, p);
        final write = p.fake.write = Completer<(int, Object)?>();
        await tester.tap(_in('Sil'));
        await tester.tap(_in('Sil'));
        await settle(tester, 3);
        expect(p.sent, 1);
        write.complete(null);
        await settle(tester);
        expect(p.sent, 1);
        _expectDeleted(p);
        await drain(tester);
      });

      testWidgets('TECH-103 AC7: two taps on the asking button → one dialog',
          (tester) async {
        final p = make();
        await p.open(tester);
        await tester.tap(find.text(p.button));
        await tester.tap(find.text(p.button), warnIfMissed: false);
        await settle(tester);
        expect(_dialog, findsOneWidget);
        await drain(tester);
      });

      testWidgets(
          'TECH-103 AC7: activated twice without a pointer → one dialog, '
          'one request', (tester) async {
        final semantics = tester.ensureSemantics();
        final p = make();
        await p.open(tester);
        _activateTwice(tester, find.text(p.button));
        await settle(tester);
        expect(_dialog, findsOneWidget);
        final write = p.fake.write = Completer<(int, Object)?>();
        _activateTwice(tester, _in('Sil'));
        await settle(tester, 3);
        write.complete(null);
        await settle(tester);
        expect(p.sent, 1);
        _expectDeleted(p);
        semantics.dispose();
        await drain(tester);
      });

      testWidgets(
          'TECH-103 AC8: offline → err_network in the dialog; again → '
          'deleted, two requests', (tester) async {
        final p = make();
        await _ask(tester, p);
        await _confirm(tester, p, offline: true);
        expect(_in(_offline), findsOneWidget);
        expect(find.text(_offline), findsOneWidget);
        expect(_enabled(tester, 'Sil'), isTrue);
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(find.text(p.stillThere), findsWidgets);

        final write = p.fake.write = Completer<(int, Object)?>();
        await tester.tap(_in('Sil'));
        await settle(tester, 3);
        expect(find.text(_offline), findsNothing); // gone while retrying
        write.complete(null);
        await settle(tester);
        _expectDeleted(p);
        expect(p.sent, 2);
        await drain(tester);
      });

      for (final (status, body, text) in <(int, Object, String)>[
        (500, err('INTERNAL'), _generic),
        (400, err('VALIDATION_ERROR'), _generic),
        (429, err('RATE_LIMITED'), _tooMany),
        (500, 'oops', _generic),
      ]) {
        testWidgets(
            'TECH-103 AC9: $status $text → in the dialog only; «Geri» '
            'leaves the form as it was', (tester) async {
          final p = make();
          await _ask(tester, p);
          await _confirm(tester, p, answer: (status, body));
          expect(_in(text), findsOneWidget);
          expect(find.text(text), findsOneWidget);
          await tester.tap(_in('Geri'));
          await settle(tester);
          expect(_dialog, findsNothing);
          expect(find.text(text), findsNothing);
          expect(find.byType(BottomSheet), findsOneWidget);
          expect(
              tester
                  .widget<TextButton>(find.ancestor(
                      of: find.text(p.button),
                      matching: find.bySubtype<TextButton>()))
                  .onPressed,
              isNotNull);
          expect(p.sent, 1);
          await drain(tester);
        });
      }

      testWidgets('TECH-103 AC10: the answer was lost; again → success',
          (tester) async {
        final p = make();
        await _ask(tester, p);
        p.removeOnServer();
        await _confirm(tester, p, offline: true);
        await _confirm(tester, p,
            answer: p.isBreak ? null : (404, err('NOT_FOUND')));
        _expectDeleted(p);
        expect(find.text(_generic), findsNothing);
        await drain(tester);
      });

      testWidgets('TECH-103 AC10: 404 without NOT_FOUND → error_generic',
          (tester) async {
        final p = make();
        await _ask(tester, p);
        await _confirm(tester, p, answer: (404, <String, Object>{}));
        expect(_in(_generic), findsOneWidget);
        await drain(tester);
      });

      if (name != 'common break') {
        testWidgets(
            'TECH-103: «Saxla» twice and «Sil» in one frame → one save, no '
            'question', (tester) async {
          final p = make();
          await p.open(tester);
          await tester.enterText(find.byType(TextField).first, 'Yeni ad');
          await settle(tester, 3);
          await tester.ensureVisible(find.text(p.button));
          await settle(tester, 3);
          final write = p.fake.write = Completer<(int, Object)?>();
          await tester.tap(find.widgetWithText(FilledButton, 'Saxla'));
          await tester.tap(find.widgetWithText(FilledButton, 'Saxla'));
          await tester.tap(find.text(p.button));
          await settle(tester);
          expect(_dialog, findsNothing);
          write.complete(null);
          await settle(tester);
          expect(find.byType(BottomSheet), findsNothing);
          expect(p.fake.requests.where((r) => r.method == 'PATCH'),
              hasLength(1));
          expect(p.sent, 0);
          await drain(tester);
        });

        testWidgets(
            'TECH-103 AC11: a dirty form closes without the unsaved '
            'question', (tester) async {
          final p = make();
          await p.open(tester);
          await tester.enterText(find.byType(TextField).first, 'Yeni ad');
          await settle(tester, 3);
          await tester.ensureVisible(find.text(p.button));
          await tapText(tester, p.button);
          await _confirm(tester, p);
          _expectDeleted(p);
          expect(find.byType(Dialog), findsNothing);
          await drain(tester);
        });
      }
    });
  }

  testWidgets('TECH-134: service at 320 × 568, text ×2: a finger scrolls to '
      '«Sil», «Geri» and «Sil» of the question work', (t) async {
    final api = ServicesApi([svc('a', 'Manikür', 45, '30.00')]);
    useTextScale(t, 2);
    await pumpServices(t, api);
    await loadInter(t);
    t.view
      ..physicalSize = const Size(320, 568)
      ..padding = const FakeViewPadding(top: 20)
      ..viewPadding = const FakeViewPadding(top: 20);
    await settle(t, 2);
    await tapText(t, 'Manikür');
    for (final answer in ['Geri', 'Sil']) {
      final delete = find.text('Sil').hitTestable();
      await t.dragUntilVisible(
          delete,
          find.descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(SingleChildScrollView)),
          const Offset(0, -80));
      await settle(t, 3);
      await t.tap(delete);
      await settle(t, 6);
      expect(_in(answer).hitTestable(), findsOneWidget);
      await t.tap(_in(answer));
      await settle(t, 6);
      expect(t.takeException(), isNull);
      expect(api.fake.requests.where((r) => r.method == 'DELETE'),
          hasLength(answer == 'Sil' ? 1 : 0));
    }
    expect(find.byType(BottomSheet), findsNothing);
    await drain(t);
  });

  for (final lang in ['az', 'ru', 'en']) {
    testWidgets('the service question at 320, text ×2, $lang: whole, no break '
        'inside a word', (tester) async {
      useTextScale(tester, 2);
      tester.view
        ..physicalSize = const Size(320, 568)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final l = lookupAppLocalizations(Locale(lang));
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        locale: Locale(lang),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ConfirmDialog(
            title: l.service_delete_title,
            body: l.service_delete_body,
            confirm: l.delete),
      ));
      await loadInter(tester);
      await tester.pumpAndSettle();
      expectNotCut(tester, _dialog);
      for (final text in [l.service_delete_title, l.service_delete_body]) {
        final p = tester.renderObject<RenderParagraph>(find.descendant(
            of: find.text(text), matching: find.byType(RichText)));
        expect(p.getMinIntrinsicWidth(double.infinity),
            lessThanOrEqualTo(p.constraints.maxWidth),
            reason: text);
      }
    });
  }
}
