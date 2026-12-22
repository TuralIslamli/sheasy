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
