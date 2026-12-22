// Types mirror specs/api.openapi.yaml (PublicBooking). Keep in sync with the contract.

export type Sector =
  | 'manicure'
  | 'hair_cut'
  | 'hair_color'
  | 'eyelash'
  | 'cosmetology'
  | 'massage'
  | 'makeup'
  | 'barber'
  | 'tattoo'
  | 'fitness'
  | 'yoga'
  | 'pilates'
  | 'other';

export type Locale = 'az' | 'ru' | 'en';

export interface PublicService {
  id: string;
  name: string;
  durationMinutes: number;
  /** Decimal string with 2 decimals, e.g. "30.00". */
  priceAmount: string;
  currency: 'AZN';
}

export interface PublicMaster {
  slug: string;
  displayName: string | null;
  /** FB-11: only when open to everyone; missing on servers before 0.9.0. */
  address?: string | null;
  sectors: Sector[];
  timezone: 'Asia/Baku';
  bookingAvailable: boolean;
  captchaRequired: boolean;
  services: PublicService[];
}

export interface PublicSlot {
  startsAt: string;
  localTime: string;
}

export interface PublicSlotsDay {
  date: string;
  slots: PublicSlot[];
}

export interface PublicSlotsResponse {
  serviceId: string;
  timezone: 'Asia/Baku';
  horizonEndDate: string;
  days: PublicSlotsDay[];
}

export interface CreatePublicBookingRequest {
  serviceId: string;
  startsAt: string;
  clientName: string;
  clientPhone: string;
  consentAccepted: boolean;
  locale: Locale;
  website?: string;
  captchaToken?: string;
}

export interface PublicBookingConfirmation {
  bookingId: string;
  status: 'confirmed';
  master: {
    displayName: string;
    phoneNumber: string;
    /** FB-11: filled whenever the master has an address. */
    address?: string | null;
  };
  serviceName: string;
  durationMinutes: number;
  priceAmount: string;
  currency: 'AZN';
  startsAt: string;
  endsAt: string;
  localDate: string;
  localTime: string;
  clientName: string;
}

export interface ErrorResponse {
  code: string;
  message: string;
  details?: Record<string, unknown>;
  traceId: string;
}

/** Error codes the page maps to localized UI. */
export type ApiErrorCode =
  | 'MASTER_NOT_FOUND'
  | 'SERVICE_NOT_FOUND'
  | 'BOOKING_UNAVAILABLE'
  | 'SLOT_UNAVAILABLE'
  | 'BOOKING_LIMIT_REACHED'
  | 'BOOKING_REJECTED'
  | 'CONSENT_REQUIRED'
  | 'CAPTCHA_INVALID'
  | 'PHONE_NOT_ALLOWED'
  | 'VALIDATION_ERROR'
  | 'RATE_LIMITED'
  | 'IDEMPOTENCY_CONFLICT'
  | 'INTERNAL_ERROR';
