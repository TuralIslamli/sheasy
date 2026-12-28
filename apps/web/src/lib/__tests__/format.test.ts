import {
  formatMoney,
  formatDuration,
  formatLongDate,
  formatWeekday,
  formatMonthRange,
  dayOfMonth,
} from '../format';

describe('formatMoney', () => {
  it('drops decimals when .00', () => {
    expect(formatMoney('30.00')).toBe('30 ₼');
  });

  it('keeps decimals with a comma separator', () => {
    expect(formatMoney('30.50')).toBe('30,50 ₼');
    expect(formatMoney('70.50')).toBe('70,50 ₼');
  });

  it('groups thousands with a non-breaking space', () => {
    expect(formatMoney('6290.00')).toBe('6 290 ₼');
  });
});

// TECH-142: a number never parts from its unit; a line may break after the hours.
describe('formatDuration', () => {
  it.each([
    ['az', '45\u00A0dəq', '1\u00A0saat 30\u00A0dəq', '2\u00A0saat'],
    ['ru', '45\u00A0мин', '1\u00A0ч 30\u00A0мин', '2\u00A0ч'],
    ['en', '45\u00A0min', '1\u00A0h 30\u00A0min', '2\u00A0h'],
  ] as const)('%s: 45, 90 and 120 minutes', (locale, m45, m90, m120) => {
    expect(formatDuration(45, locale)).toBe(m45);
    expect(formatDuration(90, locale)).toBe(m90);
    expect(formatDuration(120, locale)).toBe(m120);
  });
});

describe('formatLongDate', () => {
  it.each([
    ['az', '26\u00A0dekabr, şənbə'],
    ['ru', 'суббота, 26\u00A0декабря'],
    ['en', 'Saturday, December\u00A026'],
  ] as const)('%s keeps the day number with the month (TECH-142)', (locale, text) => {
    expect(formatLongDate('2026-12-26', locale)).toBe(text);
  });

  it('is timezone-stable (no off-by-one)', () => {
    // 2026-12-01 must stay December 1 regardless of the runner timezone.
    const out = formatLongDate('2026-12-01', 'en');
    expect(out).toContain('1');
    expect(out).toContain('December');
  });
});

describe('dayOfMonth', () => {
  it('extracts the day number', () => {
    expect(dayOfMonth('2026-12-07')).toBe(7);
  });
});

// D-2: Chrome lacks ICU `az` data, so AZ names come from our tables. They must
// match full-ICU output (Node, Safari) for every day of the year.
describe('AZ dates without Intl `az` data', () => {
  const intl = (o: Intl.DateTimeFormatOptions, date: string) =>
    new Intl.DateTimeFormat('az-AZ', { ...o, timeZone: 'UTC' }).format(
      new Date(`${date}T00:00:00Z`),
    );

  it('matches full-ICU az-AZ for every day of 2026', () => {
    for (let i = 0; i < 365; i += 1) {
      const date = new Date(Date.UTC(2026, 0, 1 + i)).toISOString().slice(0, 10);
      expect(formatLongDate(date, 'az')).toBe(
        intl({ day: 'numeric', month: 'long', weekday: 'long' }, date).replace(' ', '\u00A0'),
      );
      expect(formatWeekday(date, 'az')).toBe(intl({ weekday: 'short' }, date));
    }
  });

  it('does not ask Intl for az month or weekday names', () => {
    const spy = jest.spyOn(Intl, 'DateTimeFormat');
    expect(formatLongDate('2026-12-22', 'az')).toBe('22\u00A0dekabr, çərşənbə axşamı');
    expect(formatWeekday('2026-12-22', 'az')).toBe('Ç.A.');
    expect(formatMonthRange('2026-12-22', '2027-01-21', 'az')).toBe(
      'dekabr – yanvar 2027',
    );
    const named = spy.mock.calls.filter(
      ([, o]) => o?.month !== undefined || o?.weekday !== undefined,
    );
    expect(named).toEqual([]);
    spy.mockRestore();
  });
});
