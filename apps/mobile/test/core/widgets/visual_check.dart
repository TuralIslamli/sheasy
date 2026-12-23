import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sheasy/core/widgets/confirm_dialog.dart';

/// TECH-77 checks shared by the screen tests.

/// WCAG 2.x contrast of [text] on [bg]; a translucent colour is laid over
/// [surface] first.
double contrast(Color text, Color bg, Color surface) {
  final b = Color.alphaBlend(bg, surface);
  final a = Color.alphaBlend(text, b).computeLuminance();
  final l = b.computeLuminance();
  return (max(a, l) + 0.05) / (min(a, l) + 0.05);
}

/// Colour the [text] is drawn with.
Color textColor(WidgetTester t, Finder text) => t
    .renderObject<RenderParagraph>(
        find.descendant(of: text, matching: find.byType(RichText)))
    .text
    .style!
    .color!;

/// Real Inter glyphs instead of the square test font.
Future<void> loadInter(WidgetTester t) async {
  await t.runAsync(GoogleFonts.pendingFonts);
  await t.pump();
}

/// No text inside [root] is cut: neither «…» nor a height smaller than it needs.
void expectNotCut(WidgetTester t, Finder root) {
  final texts = find.descendant(of: root, matching: find.byType(RichText));
  for (final p in t.renderObjectList<RenderParagraph>(texts)) {
    expect(p.didExceedMaxLines, isFalse, reason: p.text.toPlainText());
    expect(p.size.height, greaterThanOrEqualTo(p.getMaxIntrinsicHeight(p.size.width)),
        reason: p.text.toPlainText());
  }
}

/// The open dialog looks as TECH-77 item 1 says.
void expectConfirmDialog(WidgetTester t, {bool destructive = true}) {
  final buttons = find.descendant(
      of: find.byType(ConfirmDialog), matching: find.byType(FilledButton));
  expect(buttons, findsNWidgets(2));
  final light =
      Theme.of(t.element(buttons.first)).brightness == Brightness.light;
  Color? fill(Finder b) => t
      .widget<Material>(find.descendant(of: b, matching: find.byType(Material)).first)
      .color;
  expect(fill(buttons.first), Color(destructive ? 0xFFDC2626 : 0xFF1A56DB));
  expect(fill(buttons.last), Color(light ? 0xFFF3F4F6 : 0xFF1E2939));
  expect(
      textColor(t, find.descendant(of: buttons.last, matching: find.byType(Text))),
      Color(light ? 0xFF111827 : 0xFFF3F4F6));
  final main = t.getRect(buttons.first), back = t.getRect(buttons.last);
  expect(main.height, greaterThanOrEqualTo(56));
  expect(back.height, greaterThanOrEqualTo(56));
  expect((back.left, back.right), (main.left, main.right));
  expect(back.top - main.bottom, 8);
}
