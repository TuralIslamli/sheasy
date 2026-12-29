import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/features/online_booking/presentation/widgets/slug_edit_sheet.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/widgets/visual_check.dart';
import '../auth/auth_harness.dart';
import 'online_booking_harness.dart';

/// TECH-77 item 6: the title of the page address sheet.
void main() {
  Future<Finder> open(WidgetTester t,
      {required Locale locale, bool dark = false, double scale = 1}) async {
    await pumpAuth(t, bookingBackend(meInitial: readyMe),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSlugEditSheet(context, currentSlug: 'ali'),
            child: const Text('open'),
          ),
        ),
        dark: dark,
        locale: locale);
    await t.tap(find.text('open'));
    await settle(t);
    t.view.physicalSize = const Size(320, 844);
    t.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await loadInter(t);
    return find.text(lookupAppLocalizations(locale).ob_slug_edit_title);
  }

  for (final locale in AppLocalizations.supportedLocales) {
    for (final dark in [false, true]) {
      testWidgets('titleLg, one line at 320, header 52: $locale, dark: $dark', (t) async {
        final title = await open(t, locale: locale, dark: dark);
        final p = t.renderObject<RenderParagraph>(
            find.descendant(of: title, matching: find.byType(RichText)));
        expect(p.text.style!.fontSize, 18);
        expect(p.text.style!.color, Color(dark ? 0xFFF3F4F6 : 0xFF111827));
        expect(p.size.height, 28);
        final row = find.ancestor(of: title, matching: find.byType(Row)).first;
        expect(t.getSize(row).height, 52);
        final close = t.getRect(find.descendant(of: row, matching: find.byType(IconButton)));
        expect(close.right, 320 - 12);
        expect(close.center.dy, t.getCenter(row).dy);
        await drain(t);
      });
    }

    testWidgets('text ×2: not cut: $locale', (t) async {
      final title = await open(t, locale: locale, scale: 2);
      expect(t.takeException(), isNull);
      expectNotCut(t, find.ancestor(of: title, matching: find.byType(Row)).first);
      await drain(t);
    });
  }
}
