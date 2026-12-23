import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/features/onboarding/domain/onboarding_providers.dart';
import 'package:sheasy/features/onboarding/domain/profile_format.dart';

void main() {
  test('name: 2–60, letters, space, -\'.', () {
    for (final ok in ['Aynur', 'Aynur Məmmədova', "O'Neil", 'Ana-Mariya', 'Айнур', 'Dr. Leyla']) {
      expect(isNameValid(ok), isTrue, reason: ok);
    }
    for (final bad in ['A', '  A  ', 'Aynur1', 'a' * 61, 'Aynur!']) {
      expect(isNameValid(bad), isFalse, reason: bad);
    }
  });

  test('phone digits: mask, paste with 994 / 0, max 9', () {
    expect(formatPhoneDigits(phoneDigits('501234567')), '50 123-45-67');
    expect(phoneDigits('+994 50 123 45 67'), '501234567');
    expect(phoneDigits('050 123 45 67'), '501234567');
    expect(phoneDigits('5012345678'), '501234567');
    expect(formatPhoneDigits('50123'), '50 123');
  });

  // TECH-84 D. «|» marks the cursor.
  TextEditingValue value(String marked) => TextEditingValue(
      text: marked.replaceAll('|', ''),
      selection: TextSelection.collapsed(offset: marked.indexOf('|')));
  String edit(String before, String typed) {
    final v = AzPhoneInputFormatter()
        .formatEditUpdate(value(before), value(typed));
    final at = v.selection.baseOffset;
    return '${v.text.substring(0, at)}|${v.text.substring(at)}';
  }

  test('TECH-84 D: the cursor stays where the edit was', () {
    // D-1, D-2
    expect(edit('50 55|5-01-02', '50 5|5-01-02'), '50 5|50-10-2');
    expect(edit('50 5|50-10-2', '50 57|50-10-2'), '50 57|5-01-02');
    // D-3
    expect(edit('50|', '505|'), '50 5|');
    // D-4
    expect(edit('50| 123', '50789| 123'), '50 789|-12-3');
    // D-5: over the separator, then the digit.
    expect(edit('50 |555', '50|555'), '50| 555');
    expect(edit('50| 555', '5| 555'), '5|5 55');
    // D-6
    expect(edit('50 555-01-02|', '50 555-01-023|'), '50 555-01-02|');
    expect(edit('50 5|55-01-02', '50 57|55-01-02'), '50 5|55-01-02');
    expect(edit('99 4|50-12-34', '99 47|50-12-34'), '99 4|50-12-34');
    // 99 is an operator code too: a stray digit must not turn a full number
    // into «994» + 7 digits.
    expect(edit('99 450-12-34|', '99 450-12-345|'), '99 450-12-34|');
    expect(edit('|50 123-45-67', '7|50 123-45-67'), '|50 123-45-67');
    // A full number typed by hand with its «0».
    expect(edit('05 012-34-56|', '05 012-34-567|'), '50 123-45-67|');
    // A pasted prefix is dropped in front of the cursor.
    expect(edit('|', '+994501234567|'), '50 123-45-67|');
    expect(edit('|', '050|1234567'), '50| 123-45-67');
  });

  group('TECH-84 D-6: paste, replace, autofill', () {
    TextEditingValue apply(TextEditingValue old, TextEditingValue typed) =>
        AzPhoneInputFormatter().formatEditUpdate(old, typed);
    const all = TextEditingValue(
        text: '50 555-01-02',
        selection: TextSelection(baseOffset: 0, extentOffset: 12));

    for (final full in [
      '+994 70 123 45 67',
      '994701234567',
      '+994 (0) 70 123-45-67',
      '070 123 45 67',
      '701234567',
    ]) {
      test('«$full» into the empty field, over the selected number, autofill', () {
        expect(apply(value('|'), value('$full|')), value('70 123-45-67|'));
        expect(apply(all, value('$full|')), value('70 123-45-67|'));
        // Autofill replaces the text and may give no cursor.
        expect(apply(value('50 5|'), TextEditingValue(text: full)),
            value('70 123-45-67|'));
      });
    }

    test('a selected part is replaced; an overflow keeps the selection', () {
      const part = TextEditingValue(
          text: '50 555-01-02',
          selection: TextSelection(baseOffset: 3, extentOffset: 6));
      expect(apply(part, value('50 777|-01-02')), value('50 777|-01-02'));
      expect(apply(part, value('50 7|-01-02')), value('50 7|01-02'));
      expect(apply(part, value('50 7777|-01-02')), part);
      expect(apply(part, value('50 |-01-02')), value('50| 010-2'));
    });

    test('too many digits pasted: refused, not cut to a wrong number', () {
      expect(apply(value('|'), value('+7 912 345 67 89|')), value('|'));
      expect(apply(value('50 1|'), value('50 1994701234567|')), value('50 1|'));
      expect(apply(all, value('7012345678|')), all);
    });

    test('delete: a selected part, the whole number', () {
      expect(apply(all, value('|')), value('|'));
      expect(edit('50 555-01-02|', '50 555-01-0|'), '50 555-01-0|');
    });
  });

  test('FB-06 contact phone: +994 forms → 9 digits (AC-V1, V2b)', () {
    for (final ok in [
      '+994 55 111 22 33',
      '+994(55)111-22-33',
      '00994551112233',
      '994551112233',
      '055 111 22 33',
      '551112233',
      '\u202A+994 55 111 22 33\u202C', // iOS wraps numbers in direction marks
      '+994\u00A055.111.22.33',
    ]) {
      expect(azPhoneFromContact(ok), '551112233', reason: ok);
    }
    expect(azPhoneFromContact('012 345 67 89'), '123456789');
  });

  test('FB-06 contact phone: foreign, wrong length, extras → null, never cut '
      '(AC-V2, V3)', () {
    for (final bad in [
      '+7 916 123 45 67',
      '+90 532 123 45 67',
      '55111223',
      '05511122334',
      '+9945511122334',
      '+994 055 111 22 33',
      '55 111 22 33 ext. 5',
      '*100#',
      '551112233;1',
      '',
      '+',
      '+551112233',
      '012345678',
    ]) {
      expect(azPhoneFromContact(bad), isNull, reason: bad);
    }
  });

  test('first name = first word', () {
    expect(firstNameOf('Aynur Məmmədova'), 'Aynur');
    expect(firstNameOf('  '), isNull);
    expect(firstNameOf(null), isNull);
  });
}
