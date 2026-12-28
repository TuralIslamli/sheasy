import type { Locale } from '@/i18n/config';

const NBSP = ' ';
const MANAT = '₼';

/** Between two facts on a line; when the line breaks, the dot stays at its end. */
export const DOT = `${NBSP}· `;

/**
 * Format an AZN money string ("30.00", "30.50") as "30 ₼" / "30,50 ₼".
 * No decimals when the fraction is .00; comma as decimal separator;
 * non-breaking spaces for thousands grouping and before the currency sign.
 */
export function formatMoney(amount: string): string {
  const num = Number(amount);
  const [intPart, fracPart] = num.toFixed(2).split('.');
  const grouped = intPart.replace(/\B(?=(\d{3})+(?!\d))/g, NBSP);
  const body = fracPart === '00' ? grouped : `${grouped},${fracPart}`;
  return `${body}${NBSP}${MANAT}`;
}

const DURATION_UNITS: Record<Locale, { h: string; m: string }> = {
  az: { h: 'saat', m: 'dəq' },
  ru: { h: 'ч', m: 'мин' },
  en: { h: 'h', m: 'min' },
};

/**
 * Format a duration in minutes, e.g. 45 → "45 dəq", 90 → "1 saat 30 dəq".
 * A number and its unit stay on one line; the hours and the minutes may part.
 */
export function formatDuration(minutes: number, locale: Locale): string {
  const units = DURATION_UNITS[locale];
  const h = Math.floor(minutes / 60);
  const m = minutes % 60;
  if (h === 0) return `${m}${NBSP}${units.m}`;
  if (m === 0) return `${h}${NBSP}${units.h}`;
  return `${h}${NBSP}${units.h} ${m}${NBSP}${units.m}`;
}

// Chrome/Android ship ICU without `az` data (Intl gives "M12 22, Tue"), and
// the server (full ICU) and browser would disagree, so AZ names are ours.
// Same strings as full-ICU `az-AZ` (Node, Safari).
const AZ_MONTHS = ['yanvar', 'fevral', 'mart', 'aprel', 'may', 'iyun', 'iyul', 'avqust', 'sentyabr', 'oktyabr', 'noyabr', 'dekabr'];
const AZ_WEEKDAYS = ['bazar', 'bazar ertəsi', 'çərşənbə axşamı', 'çərşənbə', 'cümə axşamı', 'cümə', 'şənbə'];
const AZ_WEEKDAYS_SHORT = ['B.', 'B.E.', 'Ç.A.', 'Ç.', 'C.A.', 'C.', 'Ş.'];

/** YYYY-MM-DD → [month index 0–11, weekday index 0 = Sunday]. */
function azParts(date: string): [number, number] {
  const [y, m, d] = date.split('-').map(Number);
  return [m - 1, new Date(Date.UTC(y, m - 1, d)).getUTCDay()];
}

const INTL_LOCALE: Record<Locale, string> = {
  az: 'az-AZ',
  ru: 'ru-RU',
  en: 'en-US',
};

/**
 * Format a local date (YYYY-MM-DD) as "1 dekabr, çərşənbə axşamı" style.
 * The date is interpreted as a calendar day; no timezone conversion is applied
 * (the backend already returns Asia/Baku local dates).
 * The day number and the month stay on one line.
 */
export function formatLongDate(date: string, locale: Locale): string {
  if (locale === 'az') {
    const [month, weekday] = azParts(date);
    return `${dayOfMonth(date)}${NBSP}${AZ_MONTHS[month]}, ${AZ_WEEKDAYS[weekday]}`;
  }
  const [y, m, d] = date.split('-').map(Number);
  const dt = new Date(Date.UTC(y, m - 1, d));
  const text = new Intl.DateTimeFormat(INTL_LOCALE[locale], {
    day: 'numeric',
    month: 'long',
    weekday: 'long',
    timeZone: 'UTC',
  }).format(dt);
  // «суббота, 26 декабря», «Saturday, December 26»: the space not after the comma.
  return text.replace(/([^,]) /, `$1${NBSP}`);
}

/** Short date for the date strip, e.g. "1 dek" / "1 Dec". */
export function formatShortDate(date: string, locale: Locale): string {
  const [y, m, d] = date.split('-').map(Number);
  const dt = new Date(Date.UTC(y, m - 1, d));
  return new Intl.DateTimeFormat(INTL_LOCALE[locale], {
    day: 'numeric',
    month: 'short',
    timeZone: 'UTC',
  }).format(dt);
}

/** Day-of-month number for a local date. */
export function dayOfMonth(date: string): number {
  return Number(date.split('-')[2]);
}

/** Short weekday label for the date strip, e.g. "çər" / "Tue". */
export function formatWeekday(date: string, locale: Locale): string {
  if (locale === 'az') return AZ_WEEKDAYS_SHORT[azParts(date)[1]];
  const [y, m, d] = date.split('-').map(Number);
  const dt = new Date(Date.UTC(y, m - 1, d));
  return new Intl.DateTimeFormat(INTL_LOCALE[locale], {
    weekday: 'short',
    timeZone: 'UTC',
  }).format(dt);
}

/** Month range header for the date strip, e.g. "Noyabr – Dekabr 2026". */
export function formatMonthRange(
  firstDate: string,
  lastDate: string,
  locale: Locale,
): string {
  const fmt = (date: string, opts: Intl.DateTimeFormatOptions) => {
    if (locale === 'az' && opts.month) return AZ_MONTHS[azParts(date)[0]];
    const [y, m, d] = date.split('-').map(Number);
    const dt = new Date(Date.UTC(y, m - 1, d));
    return new Intl.DateTimeFormat(INTL_LOCALE[locale], {
      ...opts,
      timeZone: 'UTC',
    }).format(dt);
  };
  const firstMonth = fmt(firstDate, { month: 'long' });
  const lastMonth = fmt(lastDate, { month: 'long' });
  const year = fmt(lastDate, { year: 'numeric' });
  const monthPart =
    firstMonth === lastMonth ? firstMonth : `${firstMonth} – ${lastMonth}`;
  return `${monthPart} ${year}`;
}
