import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/widgets/code_point_length_formatter.dart';

TextEditingValue v(String text) =>
    TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));

String format(String oldText, String newText) =>
    const CodePointLengthFormatter(60).formatEditUpdate(v(oldText), v(newText)).text;

void main() {
  test('60 code points pass, the backend count (codePointCount)', () {
    final s = '${'ə' * 58}👍🏽'; // 59 graphemes, 60 code points
    expect(format('', s), s);
  });

  test('over 60: cut on a grapheme boundary, never half an emoji', () {
    expect(format('', '${'ş' * 59}👩‍👩‍👧'), 'ş' * 59);
    // «ş» as s + U+0327 is one grapheme of two code points.
    expect(format('', '${'a' * 59}s\u0327'), 'a' * 59);
  });

  test('full field: typing more keeps the old text', () {
    final full = 'ğ' * 60;
    expect(format(full, '${full}x'), full);
  });
}
