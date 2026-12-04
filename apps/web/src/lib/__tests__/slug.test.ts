import { isValidSlug, isReserved } from '../slug';

describe('isValidSlug', () => {
  it('accepts lowercase letters, digits and hyphens, 3-30 chars', () => {
    expect(isValidSlug('aynur-nails')).toBe(true);
    expect(isValidSlug('abc')).toBe(true);
  });

  it('rejects too short, uppercase, spaces and bad chars', () => {
    expect(isValidSlug('ab')).toBe(false);
    expect(isValidSlug('Aynur')).toBe(false);
    expect(isValidSlug('a b')).toBe(false);
    expect(isValidSlug('a'.repeat(31))).toBe(false);
    expect(isValidSlug('../etc')).toBe(false);
  });
});

describe('isReserved', () => {
  it('flags site route segments', () => {
    expect(isReserved('az')).toBe(true);
    expect(isReserved('legal')).toBe(true);
    expect(isReserved('EN')).toBe(true);
  });

  it('does not flag ordinary slugs', () => {
    expect(isReserved('aynur-nails')).toBe(false);
  });
});
