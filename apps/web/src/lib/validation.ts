// Client-side validation that mirrors the API (CreatePublicBookingRequest).

import { isValidNational } from './phone';

// Name (Tural, 22.12): required, any visible characters (digits, brackets,
// emoji), 2–60 after trim. The server is authoritative.
export function isValidName(name: string): boolean {
  // Code points, like the server: an emoji counts as one character.
  const length = Array.from(name.trim()).length;
  return length >= 2 && length <= 60;
}

/**
 * A link, @ or phone number in a name (PO 22.12, D-140): the cases the
 * server's `format` for clientName gets the err_name_format text for.
 * NFKC first like the server (＠, ｗｗｗ．, full-width digits). A phone number
 * is 7+ digits with only spaces or dashes between them (same pattern as the
 * server); dots, brackets, colons and letters break the run.
 */
export function hasContactInName(name: string): boolean {
  return /:\/\/|www\.|@|\p{Nd}(?:[\s\p{Pd}]*\p{Nd}){6,}/iu.test(
    name.normalize('NFKC'),
  );
}

export interface BookingFormValues {
  name: string;
  national: string;
  consent: boolean;
}

export interface BookingFormErrors {
  name?: 'err_name' | 'err_name_required';
  phone?: 'err_phone';
  consent?: 'err_consent';
}

/** Validate the booking form. Name, phone and consent are required. */
export function validateBookingForm(values: BookingFormValues): BookingFormErrors {
  const errors: BookingFormErrors = {};
  if (values.name.trim().length === 0) {
    errors.name = 'err_name_required';
  } else if (!isValidName(values.name)) {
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
