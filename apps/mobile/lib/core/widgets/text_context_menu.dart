import 'package:flutter/material.dart';

/// Forces Flutter's own selection toolbar instead of the iOS system context menu.
///
/// Works around a framework race on iOS (Flutter 3.44) where the default
/// `SystemContextMenu` throws
/// `Failed assertion ... Attempted to show while another instance was still visible`
/// when a field refocuses or rebuilds while the native menu is still on screen.
Widget flutterTextContextMenu(
    BuildContext context, EditableTextState editableTextState) {
  return AdaptiveTextSelectionToolbar.editableText(
    editableTextState: editableTextState,
  );
}
