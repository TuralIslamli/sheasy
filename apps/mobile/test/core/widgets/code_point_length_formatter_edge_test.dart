// TECH-16 QA: edge cases of the code-point limit (backend: codePointCount ≤ 60).
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/widgets/code_point_length_formatter.dart';

const f = CodePointLengthFormatter(60);

TextEditingValue at(String text, [int? caret]) => TextEditingValue(
    text: text, selection: TextSelection.collapsed(offset: caret ?? text.length));

TextEditingValue run(TextEditingValue oldV, TextEditingValue newV) =>
    f.formatEditUpdate(oldV, newV);

void main() {
  test('exactly 60 ASCII passes, 61 is cut to 60', () {
    expect(run(at(''), at('a' * 60)).text, 'a' * 60);
    expect(run(at(''), at('a' * 61)).text, 'a' * 60);
  });

  test('AZ letters are 1 code point each: 60 × «ə/ğ/ı/ö/ü/ç/ş» fit', () {
    final s = ('əğıöüçş' * 9).substring(0, 60);
    expect(s.runes.length, 60);
    expect(run(at(''), at(s)).text, s);
  });

  test('flag 🇦🇿 (2 code points) at 59 + flag = 61 → flag dropped whole', () {
    expect('🇦🇿'.runes.length, 2);
    expect(run(at(''), at('${'a' * 59}🇦🇿')).text, 'a' * 59);
    expect(run(at(''), at('${'a' * 58}🇦🇿')).text, '${'a' * 58}🇦🇿');
  });

  test('skin tone 👍🏽 is never split into 👍 + 🏽', () {
    expect(run(at(''), at('${'a' * 59}👍🏽')).text, 'a' * 59);
  });

  test('family emoji 👨‍👩‍👧‍👦 (7 code points) counted as 7', () {
    const fam = '👨‍👩‍👧‍👦';
    expect(fam.runes.length, 7);
    expect(run(at(''), at('${'a' * 53}$fam')).text, '${'a' * 53}$fam');
    expect(run(at(''), at('${'a' * 54}$fam')).text, 'a' * 54);
  });

  test('combining mark: e + U+0301 counts 2, cut whole', () {
    expect(run(at(''), at('${'a' * 58}e\u0301')).text, '${'a' * 58}e\u0301');
    expect(run(at(''), at('${'a' * 59}e\u0301')).text, 'a' * 59);
  });

  test('full field, paste in the middle → old text and caret kept', () {
    final full = at('a' * 60, 30);
    final pasted = at('${'a' * 30}XYZ${'a' * 30}', 33);
    expect(run(full, pasted), full);
  });

  test('not full, paste in the middle → tail cut, caret stays after paste', () {
    final old = at('b' * 50, 10);
    final newV = at('${'b' * 10}${'X' * 20}${'b' * 40}', 30);
    final out = run(old, newV);
    expect(out.text.runes.length, 60);
    expect(out.text, '${'b' * 10}${'X' * 20}${'b' * 30}');
    expect(out.selection, const TextSelection.collapsed(offset: 30));
  });

  test('long paste (1000 chars, emoji mix) into empty field → ≤ 60, caret clamped', () {
    final long = 'Salam 👋🏽 ' * 100;
    final out = run(at(''), at(long));
    expect(out.text.runes.length, lessThanOrEqualTo(60));
    expect(long.startsWith(out.text), isTrue);
    expect(out.selection.baseOffset, out.text.length);
    expect(out.selection.extentOffset, out.text.length);
  });

  test('full field with a selection replaced by longer text → truncated to 60', () {
    final old = TextEditingValue(
        text: 'c' * 60, selection: const TextSelection(baseOffset: 0, extentOffset: 5));
    final out = run(old, at('${'Z' * 10}${'c' * 55}', 10));
    expect(out.text, '${'Z' * 10}${'c' * 50}');
  });

  test('deleting from a full field is not blocked', () {
    final out = run(at('a' * 60), at('a' * 59));
    expect(out.text, 'a' * 59);
  });

  test('IME composing range is kept, clipped to the cut (like Flutter)', () {
    final out = run(
      at('a' * 58),
      TextEditingValue(
        text: '${'a' * 58}xyz',
        selection: const TextSelection.collapsed(offset: 61),
        composing: const TextRange(start: 58, end: 61),
      ),
    );
    expect(out.text, '${'a' * 58}xy');
    expect(out.composing, const TextRange(start: 58, end: 60));
    expect(run(at(''), at('a' * 61)).composing, TextRange.empty);
  });
}
