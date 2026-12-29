// Phone handling for Azerbaijani mobile numbers (+994XXXXXXXXX).
// The server is the source of truth (PHONE_NOT_ALLOWED); the client prefix
// check is a hint only, to catch obvious mistakes before submitting.

/** Known AZ mobile operator prefixes (hint only). */
export const MOBILE_PREFIXES = ['10', '50', '51', '55', '60', '70', '77', '99'];

/** Keep only digits. */
export function digitsOnly(value: string): string {
  return value.replace(/\D/g, '');
}

/** Country code (also "+994 (0) 50 …") or trunk zero. */
const dropPrefix = (d: string) => d.replace(/^(?:(?:00)?9940?|0)/, '');

/**
 * Take raw user input for the national part (after the fixed +994 prefix) and
 * return at most 9 digits. A pasted or autofilled country code (994…, 00994…) or
 * trunk zero (0…) is dropped once there are more than 9 digits, so
 * "+994 50 000 00 01" and "050 000 00 01" both give "500000001".
 * With 9 digits or fewer nothing is dropped: "99 4xx-xx-xx" is a real number.
 */
export function normalizeNationalDigits(value: string): string {
  let d = digitsOnly(value);
  if (d.length > 9) d = dropPrefix(d);
  return d.slice(0, 9);
}

/**
 * Apply the display mask "XX XXX-XX-XX" to up to 9 national digits.
 */
export function maskNational(value: string): string {
  const d = normalizeNationalDigits(value);
  const parts: string[] = [];
  if (d.length > 0) parts.push(d.slice(0, 2));
  if (d.length > 2) parts.push(' ' + d.slice(2, 5));
  if (d.length > 5) parts.push('-' + d.slice(5, 7));
  if (d.length > 7) parts.push('-' + d.slice(7, 9));
  return parts.join('');
}

/** Text without what does not count in a number: spaces, dashes, brackets, dots, direction marks. */
const compact = (text: string) =>
  text.replace(/[\s\-\u2010-\u2015\u2212().\u061C\u200E\u200F\u202A-\u202E\u2066-\u2069]/g, '');

/**
 * The 9 national digits when the text is one complete number (spaces, dashes,
 * brackets, dots and the direction marks iOS adds do not count), else null.
 */
export function completeNational(text: string): string | null {
  return /^(?:(?:\+|00)?9940?|0)?([1-9]\d{8})$/.exec(compact(text))?.[1] ?? null;
}

/**
 * One edit of the masked phone field: the digits after it and where the cursor
 * goes. As in the app (`AzPhoneInputFormatter`): the cursor stays at the edit, a
 * number goes in whole or not at all, a full number takes no more digits.
 * Exception: digits typed at the end of `994501234` go on, it may be `+994…`.
 * `inserted` is the text of this edit. More than one character (paste, autofill,
 * drop) is also refused with another country code or without a digit, and a
 * complete number replaces the whole field (TECH-142).
 */
export function editNational(
  old: string,
  value: string,
  caret: number,
  forwardDelete = false,
  inserted = '',
): { digits: string; caret: number; refused: boolean } {
  const atOnce = inserted.length > 1;
  const complete = atOnce && completeNational(inserted);
  if (complete) {
    return { digits: complete, caret: maskNational(complete).length, refused: false };
  }
  const notAz =
    atOnce && (!/\d/.test(inserted) || /^(?:\+|00)(?!994)/.test(compact(inserted)));

  const raw = digitsOnly(value);
  const before = digitsOnly(value.slice(0, caret)).length;
  const digits = raw.length > 9 ? dropPrefix(raw) : raw;

  // Digits were only added to a full number, `at` = how many stand before them.
  const at = before - (raw.length - 9);
  const addedToFull =
    /^[1-9]\d{8}$/.test(old) &&
    raw.length > 9 &&
    at >= 0 &&
    raw.slice(0, at) + raw.slice(before) === old;
  const typedAtEnd = !atOnce && at === 9 && raw.length === 10;
  if (notAz || digits.length > 9 || (addedToFull && !typedAtEnd)) {
    const shift = value.length - maskNational(old).length;
    return { digits: old, caret: Math.max(0, caret - shift), refused: true };
  }

  // A dropped prefix stood in front of the cursor.
  const kept = Math.max(0, before - (raw.length - digits.length));
  const offset = maskNational(digits.slice(0, kept)).length;
  // Forward delete ends up behind a separator, or the next press would hit it.
  const step = forwardDelete && /\D/.test(maskNational(digits)[offset] ?? '0') ? 1 : 0;
  return {
    digits,
    caret: offset + step,
    refused: false,
  };
}

/**
 * Build the E.164 phone value the API expects: "+994" + 9 national digits.
 * Returns null when there are not exactly 9 national digits.
 */
export function toE164(national: string): string | null {
  const d = normalizeNationalDigits(national);
  if (d.length !== 9) return null;
  return `+994${d}`;
}

/**
 * Client-side validity hint: 9 digits and a recognised mobile prefix.
 * Mirrors the format the API accepts; the server makes the final decision.
 */
export function isValidNational(national: string): boolean {
  const d = normalizeNationalDigits(national);
  if (d.length !== 9) return false;
  return MOBILE_PREFIXES.includes(d.slice(0, 2));
}

/** Validate a full E.164 AZ number against the API pattern ^\+994[0-9]{9}$. */
export function isValidE164(phone: string): boolean {
  return /^\+994[0-9]{9}$/.test(phone);
}

/** Display form "+994 XX XXX-XX-XX", as in the app; any other number as it came. */
export function formatPhone(phone: string): string {
  return isValidE164(phone) ? `+994 ${maskNational(phone.slice(4))}` : phone;
}
