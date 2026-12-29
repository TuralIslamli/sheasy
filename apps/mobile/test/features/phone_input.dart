import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Puts [text] into [field] at the cursor in one go, as a paste or a key does;
/// [at] moves the cursor first (the end by default).
Future<void> insertAt(WidgetTester t, Finder field, String text, {int? at}) async {
  await t.ensureVisible(field);
  await t.showKeyboard(field);
  await t.pump();
  final c = t.widget<TextField>(field).controller!;
  final i = at ?? c.text.length;
  c.selection = TextSelection.collapsed(offset: i);
  await t.pump();
  t.testTextInput.updateEditingValue(TextEditingValue(
      text: c.text.replaceRange(i, i, text),
      selection: TextSelection.collapsed(offset: i + text.length)));
  await t.pump();
}

/// «50 12|3-45-67»: the text with its cursor.
String withCursor(WidgetTester t, Finder field) {
  final v = t.widget<TextField>(field).controller!.value;
  final i = v.selection.baseOffset;
  return v.text.replaceRange(i, i, '|');
}
