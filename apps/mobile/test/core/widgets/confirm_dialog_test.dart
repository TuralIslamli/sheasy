import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/core/widgets/confirm_dialog.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import 'visual_check.dart';

/// TECH-77 item 1.
void main() {
  /// Opens [dialog]; the returned list gets what it pops.
  Future<List<bool?>> open(WidgetTester t, ConfirmDialog Function(AppLocalizations) dialog,
      {bool dark = false,
      Locale locale = const Locale('az'),
      Size size = const Size(393, 852),
      double scale = 1}) async {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    t.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final popped = <bool?>[];
    await t.pumpWidget(MaterialApp(
      theme: dark ? AppTheme.dark : AppTheme.light,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => popped.add(await showDialog<bool>(
              context: context,
              builder: (_) => dialog(AppLocalizations.of(context)))),
          child: const Text('open'),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pump(); // the dialog starts to come in
    await t.pump(const Duration(milliseconds: 400));
    await loadInter(t);
    return popped;
  }

  ConfirmDialog logoutAll(AppLocalizations l) => ConfirmDialog(
      title: l.logout_all_confirm, body: l.logout_all_body, confirm: l.logout_all);

  for (final dark in [false, true]) {
    for (final destructive in [true, false]) {
      testWidgets('look, dark: $dark, destructive: $destructive', (t) async {
        await open(t, dark: dark, (l) => ConfirmDialog(
            title: l.unsaved_confirm, confirm: l.discard, destructive: destructive));
        expectConfirmDialog(t, destructive: destructive);
      });
    }
  }

  testWidgets('main → true, «Geri» → false, outside and Back → null', (t) async {
    final popped = await open(t, logoutAll);
    for (final close in <Future<void> Function()>[
      () => t.tap(find.text('Bütün cihazlardan çıx')),
      () => t.tap(find.text('Geri')),
      () => t.tapAt(const Offset(5, 5)),
      () => t.binding.handlePopRoute(),
    ]) {
      if (find.byType(ConfirmDialog).evaluate().isEmpty) {
        await t.tap(find.text('open'));
        await t.pumpAndSettle();
      }
      await close();
      await t.pumpAndSettle();
      expect(find.byType(ConfirmDialog), findsNothing);
    }
    expect(popped, [true, false, null, null]);
  });

  testWidgets('busy: a spinner on the red button, «Geri» off, cannot be closed; '
      'the error is shown', (t) async {
    final popped = await open(t, (l) => ConfirmDialog(
        title: l.logout_confirm, confirm: l.settings_logout, busy: true, error: l.err_network));
    final buttons = find.byType(FilledButton);
    expect(
        t.widget<Material>(find.descendant(
            of: buttons.first, matching: find.byType(Material)).first).color,
        const Color(0xFFDC2626));
    expect(find.descendant(of: buttons.first, matching: find.byType(CircularProgressIndicator)),
        findsOneWidget);
    expect(t.widgetList<FilledButton>(buttons).every((b) => !b.enabled), isTrue);
    await t.tapAt(const Offset(5, 5));
    await t.binding.handlePopRoute();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(ConfirmDialog), findsOneWidget);
    expect(find.text('İnternet bağlantısı yoxdur'), findsOneWidget);
    expect(popped, isEmpty);
  });

  for (final locale in AppLocalizations.supportedLocales) {
    for (final (size, scale) in [
      (const Size(320, 568), 1.0),
      (const Size(393, 852), 1.0),
      (const Size(393, 852), 2.0),
      (const Size(320, 568), 2.0),
    ]) {
      testWidgets('nothing is cut: $locale, ${size.width}, ×$scale', (t) async {
        await open(t, logoutAll, locale: locale, size: size, scale: scale);
        expect(t.takeException(), isNull);
        expectNotCut(t, find.byType(ConfirmDialog));
        await t.ensureVisible(find.byType(FilledButton).last);
        await t.pumpAndSettle();
        await t.tap(find.byType(FilledButton).last);
        await t.pumpAndSettle();
        expect(find.byType(ConfirmDialog), findsNothing);
      });
    }
  }

  testWidgets('RU «Выйти на всех устройствах» takes a second line at 320', (t) async {
    await open(t, logoutAll, locale: const Locale('ru'), size: const Size(320, 568));
    final label = find.descendant(
        of: find.byType(FilledButton).first, matching: find.byType(RichText));
    final p = t.renderObject<RenderParagraph>(label);
    expect(p.size.height, greaterThan(p.getMaxIntrinsicHeight(double.infinity)));
    expectNotCut(t, find.byType(ConfirmDialog));
  });

  test('no AlertDialog and no showDatePicker in lib', () {
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final code = f.readAsStringSync();
      expect(code.contains('AlertDialog('), isFalse, reason: f.path);
      expect(code.contains('showDatePicker('), isFalse, reason: f.path);
    }
  });
}
