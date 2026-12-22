import {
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
