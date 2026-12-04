// Client-side validation that mirrors the API (CreatePublicBookingRequest).

import { isValidNational } from './phone';

// Name: 2–60 chars, letters (incl. Azerbaijani), spaces, hyphen, apostrophe, dot.
// The server is authoritative; this catches obvious mistakes early.
const NAME_RE = /^[\p{L}][\p{L} \-'.]{0,58}[\p{L}.]$|^[\p{L}]{2}$/u;

export function isValidName(name: string): boolean {
  const trimmed = name.trim();
  if (trimmed.length < 2 || trimmed.length > 60) return false;
  return NAME_RE.test(trimmed);
}

export interface BookingFormValues {
  name: string;
  national: string;
  consent: boolean;
}

export interface BookingFormErrors {
  name?: 'err_name';
  phone?: 'err_phone';
  consent?: 'err_consent';
}

/**
 * Validate the booking form. Name is optional per product (D-34 keeps the flow
 * short), but if provided it must be valid. Phone and consent are required.
 */
export function validateBookingForm(values: BookingFormValues): BookingFormErrors {
  const errors: BookingFormErrors = {};
  if (values.name.trim().length > 0 && !isValidName(values.name)) {
    errors.name = 'err_name';
  }
  if (!isValidNational(values.national)) {
    errors.phone = 'err_phone';
  }
  if (!values.consent) {
    errors.consent = 'err_consent';
  }
  return errors;
}

export function isBookingFormValid(values: BookingFormValues): boolean {
  return Object.keys(validateBookingForm(values)).length === 0;
}
