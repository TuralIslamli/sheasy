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

  test('first name = first word', () {
    expect(firstNameOf('Aynur Məmmədova'), 'Aynur');
    expect(firstNameOf('  '), isNull);
    expect(firstNameOf(null), isNull);
  });
}
