// Phone handling for Azerbaijani mobile numbers (+994XXXXXXXXX).
// The server is the source of truth (PHONE_NOT_ALLOWED); the client prefix
// check is a hint only, to catch obvious mistakes before submitting.

/** Known AZ mobile operator prefixes (hint only). */
export const MOBILE_PREFIXES = ['10', '50', '51', '55', '60', '70', '77', '99'];

/** Keep only digits. */
export function digitsOnly(value: string): string {
  return value.replace(/\D/g, '');
}

/**
 * Take raw user input for the national part (after the fixed +994 prefix) and
 * return at most 9 digits. A pasted or autofilled country code (994…, 00994…) or
 * trunk zero (0…) is dropped once there are more than 9 digits, so
 * "+994 50 000 00 01" and "050 000 00 01" both give "500000001".
 * With 9 digits or fewer nothing is dropped: "99 4xx-xx-xx" is a real number.
 */
export function normalizeNationalDigits(value: string): string {
  let d = digitsOnly(value);
  if (d.length > 9) d = d.replace(/^(?:(?:00)?994|0)/, '');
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
