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

  test('phone digits: mask, never cut', () {
    expect(formatPhoneDigits(phoneDigits('501234567')), '50 123-45-67');
    expect(phoneDigits('+994 50 123 45 67'), '501234567');
    expect(phoneDigits('5012345678'), '5012345678');
    expect(phoneDigits('99 450-12-34'), '994501234');
    expect(phoneDigits('+994994501234'), '994501234');
    expect(formatPhoneDigits('50123'), '50 123');
  });

  // TECH-84 D. «|» marks the cursor.
  TextEditingValue value(String marked) => TextEditingValue(
      text: marked.replaceAll('|', ''),
      selection: TextSelection.collapsed(offset: marked.indexOf('|')));
  String edit(String before, String typed) {
    final v = AzPhoneInputFormatter(onInsert: ({required refused}) {})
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
    expect(edit('|', '050|1234567'), '50 123-45-67|'); // TECH-140
  });

  group('TECH-84 D-6: paste, replace, autofill', () {
    TextEditingValue apply(TextEditingValue old, TextEditingValue typed) =>
        AzPhoneInputFormatter(onInsert: ({required refused}) {})
            .formatEditUpdate(old, typed);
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
      expect(apply(value('50 1|'), value('50 19947012345678|')), value('50 1|'));
      expect(apply(all, value('7012345678|')), all);
    });

    test('delete: a selected part, the whole number', () {
      expect(apply(all, value('|')), value('|'));
      expect(edit('50 555-01-02|', '50 555-01-0|'), '50 555-01-0|');
    });
  });

  group('TECH-140: a pasted full number replaces the field', () {
    // In front, in the middle, at the end, a selected part.
    const cursors = [
      TextSelection.collapsed(offset: 0),
      TextSelection.collapsed(offset: 5),
      TextSelection.collapsed(offset: 12),
      TextSelection(baseOffset: 3, extentOffset: 6),
    ];
    (TextEditingValue, List<bool>) paste(
        String old, TextSelection at, String text) {
      final said = <bool>[];
      final v = AzPhoneInputFormatter(
              onInsert: ({required refused}) => said.add(refused))
          .formatEditUpdate(
              TextEditingValue(text: old, selection: at),
              TextEditingValue(
                  text: old.replaceRange(at.start, at.end, text),
                  selection:
                      TextSelection.collapsed(offset: at.start + text.length)));
      return (v, said);
    }

    for (final text in [
      '+994 55 999 88 77',
      '0559998877',
      '994559998877',
      '00994559998877',
      '+994 (0) 55 999-88-77',
      '(055) 999-88-77',
      '559998877',
      '055.999.88.77',
      '\u202A+994 55 999 88 77\u202C',
      // TECH-161: every dash and the minus sign.
      for (final dash in ['\u2012', '\u2013', '\u2014', '\u2015', '\u2212'])
        '+994 55 999${dash}88${dash}77',
      '055 999\u221288\u221277',
    ]) {
      test('«$text»', () {
        for (final old in ['50 123-45-67', '99 450-12-34', '99 450-12-345']) {
          for (final at in cursors) {
            final (v, said) = paste(old, at, text);
            expect(v, value('55 999-88-77|'), reason: '$old, $at');
            expect(said, [false]);
          }
        }
        expect(paste('50 1', const TextSelection.collapsed(offset: 2), text).$1,
            value('55 999-88-77|'));
      });
    }

    for (final text in [
      '5599988771',
      '+7 916 123 45 67',
      '+7 916 123\u201345\u201367',
      '50\u2013123\u201345\u201367\u20138',
      '+994 55 999 88 77 +994 50 123 45 67',
      '055 999 88 77, 050 123 45 67',
    ]) {
      test('«$text»: refused, the number and the cursor stay', () {
        for (final at in cursors) {
          final (v, said) = paste('50 123-45-67', at, text);
          expect(v, TextEditingValue(text: '50 123-45-67', selection: at));
          expect(said, [true]);
        }
      });
    }
  });

  group('TECH-140: the country code typed again', () {
    late AzPhoneInputFormatter f;
    late List<bool> said;
    setUp(() {
      said = [];
      f = AzPhoneInputFormatter(
          onInsert: ({required refused}) => said.add(refused));
    });
    TextEditingValue type(TextEditingValue v, String keys) {
      for (final k in keys.split('')) {
        final s = v.selection;
        v = f.formatEditUpdate(
            v,
            TextEditingValue(
                text: v.text.replaceRange(s.start, s.end, k),
                selection: TextSelection.collapsed(offset: s.start + 1)));
      }
      return v;
    }

    TextEditingValue backspace(TextEditingValue v) {
      final at = v.selection.start;
      return f.formatEditUpdate(
          v,
          TextEditingValue(
              text: v.text.replaceRange(at - 1, at, ''),
              selection: TextSelection.collapsed(offset: at - 1)));
    }

    for (final (keys, shown) in [
      ('+994501234567', '50 123-45-67|'),
      ('+994 50 123 45 67', '50 123-45-67|'),
      ('994501234567', '50 123-45-67|'),
      ('00994501234567', '50 123-45-67|'),
      ('+994 (0) 50 123-45-67', '50 123-45-67|'),
      ('0501234567', '50 123-45-67|'),
      ('501234567', '50 123-45-67|'),
      ('994501234', '99 450-12-34|'), // operator code 99
      ('0994501234', '99 450-12-34|'),
      ('+994994501234', '99 450-12-34|'),
      ('00994994501234', '99 450-12-34|'),
      // No more digits after the full number.
      ('9945012345678', '50 123-45-67|'),
      ('9949945012345', '99 450-12-34|'),
      ('09945012345', '99 450-12-34|'),
    ]) {
      test('typed «$keys»', () {
        expect(type(value('|'), keys), value(shown));
        expect(type(
            const TextEditingValue(
                text: '70 555-01-02',
                selection: TextSelection(baseOffset: 0, extentOffset: 12)),
            keys), value(shown), reason: 'over the selected number');
        expect(said, isEmpty);
      });
    }

    test('one or two digits after nine: not a full number', () {
      for (final keys in ['9945012345', '99450123456', '0099450123456']) {
        final v = type(value('|'), keys);
        expect(phoneDigits(v.text), keys);
        expect(isPhoneComplete(phoneDigits(v.text)), isFalse);
      }
    });

    test('a mistake in the tenth digit is erased and typed again', () {
      var v = type(value('|'), '9945012349');
      v = backspace(v);
      expect(v, value('99 450-12-34|'));
      v = type(v, '567');
      expect(v, value('50 123-45-67|'));
      for (var i = 0; i < 9; i++) {
        v = backspace(v);
      }
      expect(v.text, '');
      expect(type(v, '994701234567'), value('70 123-45-67|'));
    });

    test('a 99 number that came whole takes no digits', () {
      // Saved or from a contact; pasted.
      expect(type(value('99 450-12-34|'), '567'), value('99 450-12-34|'));
      final pasted = f.formatEditUpdate(value('|'), value('994501234|'));
      expect(type(pasted, '567'), value('99 450-12-34|'));
      expect(type(backspace(pasted), '4567'), value('99 450-12-34|'));
    });

    test('typed, a digit not at the end is refused', () {
      type(value('|'), '994501234');
      expect(type(value('99 4|50-12-34'), '7'), value('99 4|50-12-34'));
    });
  });

  group('TECH-75: one phone rule', () {
    const n = '501234567';
    for (final (raw, field, strict) in <(String, String?, String?)>[
      // full
      (n, n, n),
      ('050 123-45-67', n, n),
      ('994501234567', n, n),
      ('+994 (50) 123.45.67', n, n),
      ('00994501234567', n, n),
      ('00994 50 123 45 67', n, n),
      ('\u202A+994\u00A050 123 45 67\u202C', n, n),
      ('994501234', '994501234', '994501234'), // operator code 99
      ('+994994501234', '994501234', '994501234'),
      ('0994501234', '994501234', '994501234'),
      ('+994 (0) 50 123 45 67', n, null), // only the fields take it
      // unfinished: as typed
      ('', '', ''),
      ('50 123', '50123', '50123'),
      ('0', '0', '0'),
      ('994', '994', '994'),
      ('050123456', '050123456', '050123456'),
      // not Azerbaijani: never cut
      ('5012345678', null, null),
      ('+994 50 123', null, null),
      ('99450123456', null, null),
      ('+7 912 345 67 89', null, null),
      ('+90 532 123 45 67', null, null),
      ('+49 30 12345', null, null),
      ('0049 30 12345', null, null),
      ('00', null, null),
      ('+', null, null),
      ('0050123456', null, null),
      ('0050123456789', null, null),
      ('50 123 45 67 ext', null, null),
      ('Leyla', null, null),
    ]) {
      test('«$raw»', () {
        expect(parseAzPhone(raw, trunkZero: true), field);
        expect(parseAzPhone(raw), strict);
      });
    }

    test('a search text is a number from 3 digits, without letters', () {
      for (final yes in ['501', '+7 912 345', '(050)-1.2', '00994501234567']) {
        expect(looksLikePhone(yes), isTrue, reason: yes);
      }
      for (final no in ['12', 'Kamran 2', '+', '50 123 a', '']) {
        expect(looksLikePhone(no), isFalse, reason: no);
      }
    });

    /// [text] goes in at [at]; what the formatter said about it.
    (TextEditingValue, bool?) insert(String old, int at, String text) {
      bool? said;
      final before = TextEditingValue(
          text: old, selection: TextSelection.collapsed(offset: at));
      final after = AzPhoneInputFormatter(
              onInsert: ({required bool refused}) => said = refused)
          .formatEditUpdate(
              before,
              TextEditingValue(
                  text: old.replaceRange(at, at, text),
                  selection: TextSelection.collapsed(offset: at + text.length)));
      return (after, said);
    }

    test('a digit at any place of a full number is refused silently', () {
      for (final full in ['50 123-45-67', '99 450-12-34', '99 499-49-94', '10 000-00-00']) {
        for (var at = 0; at <= full.length; at++) {
          for (var d = 0; d <= 9; d++) {
            final (v, refused) = insert(full, at, '$d');
            expect(v.text, full, reason: '$d at $at');
            expect(v.selection.baseOffset, at);
            expect(refused, isNull);
          }
          for (final paste in ['56', '567', '994', '+994']) {
            final (v, refused) = insert(full, at, paste);
            expect((v.text, v.selection.baseOffset, refused), (full, at, true),
                reason: '«$paste» at $at');
          }
        }
      }
    });

    test('into an unfinished number: whole or not at all', () {
      expect(insert('50 12', 5, '34567').$1.text, '50 123-45-67');
      expect(insert('50 12', 2, '99').$1.text, '50 991-2');
      for (final bad in ['345678', '+994 50', ' ', 'ab', '--']) {
        final (v, refused) = insert('50 12', 2, bad);
        if (bad.length == 1) {
          expect((v.text, refused), ('50 12', null));
        } else {
          expect((v.text, v.selection.baseOffset, refused), ('50 12', 2, true),
              reason: bad);
        }
      }
      expect(insert('50 12', 5, '🌸').$2, isNull); // one key
    });

    test('deleting always works, also to a text no paste could give', () {
      final v = AzPhoneInputFormatter(onInsert: ({required refused}) => fail('x'))
          .formatEditUpdate(value('1|0 05'), value('|0 05'));
      expect(v.text, '00 5');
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
