'use client';

import { API_BASE_URL } from './env';
import { getDeviceId } from './device';
import type {
  CreatePublicBookingRequest,
  ErrorResponse,
  PublicBookingConfirmation,
  PublicMaster,
  PublicSlotsResponse,
} from './types';

export class ApiError extends Error {
  readonly httpStatus: number;
  readonly code: string;
  readonly details?: Record<string, unknown>;

  constructor(
    httpStatus: number,
    code: string,
    message?: string,
    details?: Record<string, unknown>,
  ) {
    super(message ?? code);
    this.name = 'ApiError';
    this.httpStatus = httpStatus;
    this.code = code;
    this.details = details;
  }
}

async function parseError(res: Response): Promise<ApiError> {
  try {
    const body = (await res.json()) as ErrorResponse;
    return new ApiError(
      res.status,
      body.code ?? 'INTERNAL_ERROR',
      body.message,
      body.details,
    );
  } catch {
    return new ApiError(res.status, 'INTERNAL_ERROR');
  }
}

/** How long a request may take, from its start to the end of the answer. */
export const REQUEST_LIMIT_MS = 20_000;

/** fetch + JSON. Past the limit it is aborted and rejects like a network error. */
async function request<T>(url: string, init: RequestInit): Promise<T> {
  // By hand: AbortSignal.timeout needs Safari 16 and AbortSignal.any 17.4.
  const controller = new AbortController();
  const abort = () => controller.abort();
  const timer = setTimeout(abort, REQUEST_LIMIT_MS);
  if (init.signal?.aborted) abort();
  init.signal?.addEventListener('abort', abort);
  try {
    const res = await fetch(url, { ...init, signal: controller.signal });
    if (!res.ok) {
      const error = await parseError(res);
      // Cut off inside the error body: that is no answer, not a refusal.
      throw controller.signal.aborted ? new Error('aborted') : error;
    }
    return (await res.json()) as T;
  } finally {
    clearTimeout(timer);
  }
}

/** Browser → API. Current profile and services, past the 60 s cache of the profile. */
export async function fetchMaster(slug: string): Promise<PublicMaster> {
  return request(`${API_BASE_URL}/public/masters/${slug}`, {
    headers: { Accept: 'application/json' },
    cache: 'no-store',
  });
}

/** Browser → API. Fetch free slots for a service over a date window (≤ 7 days). */
export async function fetchSlots(
  slug: string,
  serviceId: string,
  from: string,
  to: string,
  signal?: AbortSignal,
): Promise<PublicSlotsResponse> {
  const url = new URL(`${API_BASE_URL}/public/masters/${slug}/slots`);
  url.searchParams.set('serviceId', serviceId);
  url.searchParams.set('from', from);
  url.searchParams.set('to', to);

  return request(url.toString(), {
    headers: { Accept: 'application/json' },
    cache: 'no-store',
    signal,
  });
}

/**
 * Browser → API. Create a booking. Name and phone go straight to the API,
 * never through the Next.js server. `idempotencyKey` is reused on retry.
 */
export async function createBooking(
  slug: string,
  body: CreatePublicBookingRequest,
  idempotencyKey: string,
): Promise<PublicBookingConfirmation> {
  return request(`${API_BASE_URL}/public/masters/${slug}/bookings`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Accept: 'application/json',
      'Idempotency-Key': idempotencyKey,
      'X-Device-Id': getDeviceId(),
    },
    body: JSON.stringify(body),
  });
}
