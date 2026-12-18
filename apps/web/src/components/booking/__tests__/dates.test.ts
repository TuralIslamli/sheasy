import { addDays, daysBetween, partOfDay, todayInBaku } from '../dates';

describe('addDays', () => {
  it('adds days across month boundaries', () => {
    expect(addDays('2026-11-29', 2)).toBe('2026-12-01');
    expect(addDays('2026-12-31', 1)).toBe('2027-01-01');
  });
});

describe('daysBetween', () => {
  it('returns inclusive day difference', () => {
    expect(daysBetween('2026-12-01', '2026-12-07')).toBe(6);
    expect(daysBetween('2026-12-07', '2026-12-01')).toBe(-6);
  });
});

describe('todayInBaku', () => {
  it('returns Asia/Baku local date regardless of input instant', () => {
    // 2026-12-01T22:30Z is already 02:30 next day in Baku (UTC+4).
    const d = todayInBaku(new Date('2026-12-01T22:30:00Z'));
    expect(d).toBe('2026-12-02');
  });

  it('returns YYYY-MM-DD shape', () => {
    expect(todayInBaku()).toMatch(/^\d{4}-\d{2}-\d{2}$/);
  });
});

describe('partOfDay', () => {
  it('splits at 12:00 and 17:00', () => {
    expect(partOfDay('00:00')).toBe('morning');
    expect(partOfDay('11:45')).toBe('morning');
    expect(partOfDay('12:00')).toBe('afternoon');
    expect(partOfDay('16:59')).toBe('afternoon');
    expect(partOfDay('17:00')).toBe('evening');
    expect(partOfDay('23:30')).toBe('evening');
  });
});
