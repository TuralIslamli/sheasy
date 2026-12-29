import 'dart:math';
import 'dart:ui' show BoxHeightStyle;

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

/// Fill of the nearest box around [text].
Color boxColor(WidgetTester t, Finder text) => (t
        .widget<Container>(
            find.ancestor(of: text, matching: find.byType(Container)).first)
        .decoration! as BoxDecoration)
    .color!;

/// The visible plate of the message at the bottom of the screen.
Rect messageBox(WidgetTester t) => t.getRect(find
    .descendant(of: find.byType(SnackBar), matching: find.byType(Material))
    .first);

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
    // The width of a line that just fits is rounded down.
    expect(p.size.height,
        greaterThanOrEqualTo(p.getMaxIntrinsicHeight(p.size.width + 0.01)),
        reason: p.text.toPlainText());
  }
}

/// [part] of the one [text] is drawn on one line. Needs [loadInter]: the square
/// test font is wider than any phone.
void expectOneLine(WidgetTester t, Finder text, String part) {
  final p = t.renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)));
  final start = p.text.toPlainText().indexOf(part);
  expect(start, isNonNegative, reason: part);
  final boxes = p.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: start + part.length));
  expect({for (final b in boxes) b.top.round()}, hasLength(1), reason: part);
}

/// The whole [text] is one painted line inside [within], after any scaling
/// down (TECH-81).
void expectOneLineInside(WidgetTester t, Finder text, Finder within) {
  final p = t.renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)));
  final what = '«${p.text.toPlainText()}»';
  expect(p.textSize.height, lessThanOrEqualTo(p.size.height), reason: what);
  expect(p.getMaxIntrinsicWidth(double.infinity),
      lessThanOrEqualTo(p.size.width + 0.01),
      reason: what);
  final box = t.getRect(within).inflate(0.01);
  final r = t.getRect(text);
  expect(box.contains(r.topLeft) && box.contains(r.bottomRight), isTrue,
      reason: '$what $r is outside $box');
}

/// D-302: the labels of one switch are painted at one size — the largest, up to
/// the text scale, at which all fit [segment] 4 from its sides — on one line of
/// letters. [border] is the segment's own. Returns the part of the text scale.
double expectOneLabelSize(WidgetTester t, List<Finder> labels,
    Finder Function(Finder label) segment,
    {double border = 0}) {
  final painted = <double>[], widths = <double>[], baselines = <double>[];
  for (final label in labels) {
    final p = t.renderObject<RenderParagraph>(
        find.descendant(of: label, matching: find.byType(RichText)));
    painted.add(t.getRect(label).height / p.size.height);
    widths.add(p.getMaxIntrinsicWidth(double.infinity));
    baselines.add(p
        .localToGlobal(Offset(
            0, p.getDryBaseline(p.constraints, TextBaseline.alphabetic)!))
        .dy);
  }
  final inner = t.getSize(segment(labels.first)).width - 2 * (4 + border);
  final k = min(1.0, inner / widths.reduce(max));
  for (var i = 0; i < labels.length; i++) {
    expect(painted[i], closeTo(k, 0.001), reason: '${labels[i]}');
    expect(baselines[i], closeTo(baselines.first, 0.01), reason: '${labels[i]}');
  }
  return k;
}

void useTextScale(WidgetTester t, double scale) {
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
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

/// [text] and its box have exactly these colours and enough contrast.
void expectPill(WidgetTester t, Finder text, Color color, Color bg,
    {required bool dark, double atLeast = 4.5}) {
  final what = '$text';
  expect(textColor(t, text), color, reason: what);
  expect(boxColor(t, text), bg, reason: what);
  final surface = Color(dark ? 0xFF101828 : 0xFFFFFFFF);
  expect(contrast(color, bg, surface), greaterThanOrEqualTo(atLeast), reason: what);
}

/// [icon] and its [size] circle have exactly these colours and at least 3:1.
void expectIconCircle(WidgetTester t, Finder icon, Color color, Color bg,
    {required bool dark, required double size, required double iconSize}) {
  final circle = find.ancestor(of: icon, matching: find.byType(Container)).first;
  expect(t.getSize(circle), Size.square(size));
  expect(t.widget<Icon>(icon).size, iconSize);
  expect(t.widget<Icon>(icon).color, color);
  expect(boxColor(t, icon), bg);
  final surface = Color(dark ? 0xFF101828 : 0xFFFFFFFF);
  expect(contrast(color, bg, surface), greaterThanOrEqualTo(3));
}

/// «Today» in the date grid (TECH-77 item 10): the ring, or the filled circle
/// without a ring when the day is [selected]. [inStrip]: inside a day-off range.
void expectToday(WidgetTester t, Finder number,
    {required bool dark, bool selected = false, bool inStrip = false}) {
  final boxes = find.ancestor(of: number, matching: find.byType(Container));
  final circle = t.widget<Container>(boxes.first).decoration! as BoxDecoration;
  if (selected) {
    expect(circle.border, isNull);
    expect(circle.color, const Color(0xFF1A56DB));
    return;
  }
  final ring = (circle.border! as Border).top;
  expect(ring.color, Color(dark ? 0xFF51A2FF : 0xFF1A56DB));
  expect(ring.width, 1.5);
  expect(circle.color, isNull);
  final strip = t.widget<Container>(boxes.at(1)).color;
  expect(strip, inStrip ? Color(dark ? 0x4D1C398E : 0xFFDBEAFE) : isNull);
  final surface = Color(dark ? 0xFF101828 : 0xFFFFFFFF);
  expect(contrast(ring.color, strip ?? surface, surface), greaterThanOrEqualTo(3));
}

const statusLabels = {
  'scheduled': 'Gözlənilir',
  'completed': 'Tamamlandı',
  'no_show': 'Gəlmədi',
  'cancelled': 'Ləğv edildi',
};

/// Every status pill (or [only] one) as in the TECH-77 table.
void expectStatusPills(WidgetTester t, {required bool dark, String? only}) {
  final (Color, Color) Function(String) pair = dark
      ? (s) => switch (s) {
            'scheduled' => (const Color(0xFF51A2FF), const Color(0x331C398E)),
            'completed' => (const Color(0xFF10B981), const Color(0x33004F3B)),
            'no_show' => (const Color(0xFFF59E0B), const Color(0x26F59E0B)),
            _ => (const Color(0xFFFF6467), const Color(0x33FB2C36)),
          }
      : (s) => switch (s) {
            'scheduled' => (const Color(0xFF1A56DB), const Color(0xFFDBEAFE)),
            'completed' => (const Color(0xFF047857), const Color(0xFFD1FAE5)),
            'no_show' => (const Color(0xFFB45309), const Color(0xFFFEF3C7)),
            _ => (const Color(0xFFB91C1C), const Color(0xFFFEE2E2)),
          };
  for (final MapEntry(:key, :value) in statusLabels.entries) {
    if (only != null && key != only) continue;
    final (color, bg) = pair(key);
    // On the detail sheet a button may have the same text: the pill is first.
    expectPill(t, find.text(value).first, color, bg, dark: dark);
  }
}

/// TECH-153: the icon of an error or note line grows with the text and its
/// middle is the middle of the first line of [text].
void expectIconOnFirstLine(WidgetTester t, Finder icon, Finder text,
    {required double size, double tolerance = .5}) {
  expect(t.getSize(icon), Size(size, size));
  final p = t.renderObject<RenderParagraph>(
      find.descendant(of: text, matching: find.byType(RichText)));
  final first = p
      .getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: 1),
          boxHeightStyle: BoxHeightStyle.max)
      .single;
  final middle = p.localToGlobal(Offset(0, (first.top + first.bottom) / 2)).dy;
  expect(t.getCenter(icon).dy, closeTo(middle, tolerance),
      reason: '«${p.text.toPlainText()}»');
}
