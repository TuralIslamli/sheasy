import 'package:flutter/widgets.dart' show StringCharacters;
import 'package:flutter/services.dart';

/// Limits text to [maxLength] Unicode code points — how the backend counts
/// (`String.codePointCount`). Flutter's own limit counts grapheme clusters,
/// so `👩‍👩‍👧` passes there as 1 while the API sees 5.
///
/// Cuts on a grapheme boundary, so an emoji or `s` + combining cedilla is
/// never split in half.
class CodePointLengthFormatter extends TextInputFormatter {
  const CodePointLengthFormatter(this.maxLength);

  final int maxLength;

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    if (newValue.text.runes.length <= maxLength) return newValue;
    // Full and typing at the caret: keep the old text, like Flutter's limiter.
    if (oldValue.text.runes.length == maxLength &&
        oldValue.selection.isCollapsed) {
      return oldValue;
    }
    final buf = StringBuffer();
    var count = 0;
    for (final g in newValue.text.characters) {
      count += g.runes.length;
      if (count > maxLength) break;
      buf.write(g);
    }
    final text = buf.toString();
    return TextEditingValue(
      text: text,
      selection: newValue.selection.copyWith(
        baseOffset: newValue.selection.baseOffset.clamp(0, text.length),
        extentOffset: newValue.selection.extentOffset.clamp(0, text.length),
      ),
      // Keep the IME composing range, clipped, like Flutter's truncate().
      composing: newValue.composing.isValid
          ? TextRange(
              start: newValue.composing.start.clamp(0, text.length),
              end: newValue.composing.end.clamp(0, text.length),
            )
          : TextRange.empty,
    );
  }
}
