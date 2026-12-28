import {
  editNational,
  maskNational,
  normalizeNationalDigits,
  toE164,
  isValidNational,
  isValidE164,
  formatPhone,
} from '../phone';

describe('normalizeNationalDigits', () => {
  it('strips non-digits and caps at 9', () => {
    expect(normalizeNationalDigits('50 123-45-67')).toBe('501234567');
    expect(normalizeNationalDigits('5012345678999')).toBe('501234567');
  });

  // AUD-01: "+994500000001" used to become "+994994500000".
  it.each([
    '+994500000001',
    '+994 50 000 00 01',
    '994500000001',
    '00994500000001',
    '00994 50 000-00-01',
    '0500000001',
    '500000001',
    '(050) 000-00-01',
    '+994 (50) 000-00-01',
  ])('drops a country code or trunk zero: %s', (input) => {
    expect(normalizeNationalDigits(input)).toBe('500000001');
    expect(toE164(input)).toBe('+994500000001');
  });

  it('keeps a 9-digit number that starts with 99 or 0', () => {
    expect(normalizeNationalDigits('994123456')).toBe('994123456');
    expect(normalizeNationalDigits('050000000')).toBe('050000000');
  });
});

describe('maskNational', () => {
  it('applies the XX XXX-XX-XX mask progressively', () => {
    expect(maskNational('5')).toBe('5');
    expect(maskNational('50')).toBe('50');
    expect(maskNational('50123')).toBe('50 123');
    expect(maskNational('5012345')).toBe('50 123-45');
    expect(maskNational('501234567')).toBe('50 123-45-67');
  });
});

describe('toE164', () => {
  it('prepends +994 for 9 digits', () => {
    expect(toE164('50 123-45-67')).toBe('+994501234567');
  });

  it('returns null when not exactly 9 digits', () => {
    expect(toE164('5012345')).toBeNull();
    expect(toE164('')).toBeNull();
  });
});

describe('isValidNational', () => {
  it('accepts known mobile prefixes with 9 digits', () => {
    expect(isValidNational('50 123-45-67')).toBe(true);
    expect(isValidNational('99 987-65-43')).toBe(true);
  });

  it('rejects wrong length', () => {
    expect(isValidNational('12 345-67-89')).toBe(false); // 8 digits
  });

  it('rejects unknown prefixes', () => {
    expect(isValidNational('123456789')).toBe(false); // prefix 12
  });
});

describe('isValidE164', () => {
  it('matches the API pattern', () => {
    expect(isValidE164('+994501234567')).toBe(true);
    expect(isValidE164('+99450123456')).toBe(false);
    expect(isValidE164('994501234567')).toBe(false);
  });
});

describe('formatPhone', () => {
  it.each([
    ['+994501234567', '+994 50 123-45-67'],
    ['+994994123456', '+994 99 412-34-56'],
    ['+905321234567', '+905321234567'],
    ['+99450123456', '+99450123456'],
    ['', ''],
  ])('%s → %s', (phone, shown) => {
    expect(formatPhone(phone)).toBe(shown);
  });
});

// «|» marks the cursor. The cases of the app: profile_format_test.dart, TECH-84 D.
describe('editNational', () => {
  const edit = (before: string, typed: string) => {
    const old = before.replace(/\D/g, '');
    const r = editNational(old, typed.replace('|', ''), typed.indexOf('|'));
    const text = maskNational(r.digits);
    return `${text.slice(0, r.caret)}|${text.slice(r.caret)}`;
  };

  it.each([
    ['50 55|5-01-02', '50 5|5-01-02', '50 5|50-10-2'],
    ['50 5|50-10-2', '50 57|50-10-2', '50 57|5-01-02'],
    ['50|', '505|', '50 5|'],
    ['50| 123', '50789| 123', '50 789|-12-3'],
    ['50 |555', '50|555', '50| 555'],
    ['50| 555', '5| 555', '5|5 55'],
    ['50 555-01-02|', '50 555-01-023|', '50 555-01-02|'],
    ['50 5|55-01-02', '50 57|55-01-02', '50 5|55-01-02'],
    ['99 4|50-12-34', '99 47|50-12-34', '99 4|50-12-34'],
    ['|50 123-45-67', '7|50 123-45-67', '|50 123-45-67'],
    ['05 012-34-56|', '05 012-34-567|', '50 123-45-67|'],
    ['|', '+994501234567|', '50 123-45-67|'],
    ['|', '+994 (0) 50 123-45-67|', '50 123-45-67|'],
    ['|', '050|1234567', '50| 123-45-67'],
    // Not as in the app: «+994…» typed after the fixed prefix goes on.
    ['99 450-12-34|', '99 450-12-345|', '50 123-45|'],
  ])('%s, then %s → %s', (before, typed, after) => {
    expect(edit(before, typed)).toBe(after);
  });

  // TECH-160, rule 5: any dash is a separator, like the hyphen.
  it.each(['\u2012', '\u2013', '\u2014', '\u2015', '\u2212'])('a number with the dash %p replaces the field', (dash) => {
    for (const text of [`+994 50 123${dash}45${dash}67`, `050 123${dash}45${dash}67`]) {
      const value = maskNational('559998877') + text;
      expect(editNational('559998877', value, value.length, false, text)).toMatchObject({
        digits: '501234567',
        refused: false,
      });
    }
  });

  // TECH-142, rule 14: what comes in one piece goes in whole or not at all.
  it.each([
    ['', '+49 30 12345', true],
    ['', '0049 30 12345', true],
    ['', '(+49) 30 12345', true],
    ['', 'Leyla', true],
    ['', '5599988771', true],
    ['994501234', '5-', true],
    ['', '+994 55 999 88 77', false],
    ['50', '123', false],
    ['', '+', false],
    ['501234567', '+7 916 123–45–67', true],
  ])('%p, then %p at once: refused %p', (old, inserted, refused) => {
    const value = maskNational(old) + inserted;
    expect(editNational(old, value, value.length, false, inserted)).toMatchObject(
      refused ? { digits: old, refused } : { refused },
    );
  });
});
