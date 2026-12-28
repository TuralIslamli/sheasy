import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

/// Moves the focus of the screen reader, not of the keyboard, to the first text
/// under [context] (BOOK-04 rule 45). Nothing without a screen reader.
Future<void> focusReader(BuildContext? context) async {
  if (context == null || !MediaQuery.accessibleNavigationOf(context)) return;
  if (defaultTargetPlatform == TargetPlatform.android) {
    // As `Navigator` does: while the system puts the focus back after a window
    // has closed, Android ignores the event.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!context.mounted) return;
  }
  Element? text;
  void visit(Element e) {
    if (text != null) return;
    e.widget is Text ? text = e : e.visitChildElements(visit);
  }

  context.visitChildElements(visit);
  // The node of the text, or the button that the text is in.
  text?.renderObject?.sendSemanticsEvent(const FocusSemanticEvent());
}
