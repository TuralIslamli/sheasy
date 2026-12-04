'use client';

const DEVICE_ID_KEY = 'sheasy_device_id';

function randomUuid(): string {
  if (typeof crypto !== 'undefined' && 'randomUUID' in crypto) {
    return crypto.randomUUID();
  }
  // Fallback for older browsers.
  return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (c) => {
    const r = (Math.random() * 16) | 0;
    const v = c === 'x' ? r : (r & 0x3) | 0x8;
    return v.toString(16);
  });
}

/**
 * Stable per-browser device id stored in localStorage; created on first visit.
 * Sent as X-Device-Id on booking (a weak anti-spam signal, D-48 / Privacy Q-56).
 */
export function getDeviceId(): string {
  try {
    const existing = window.localStorage.getItem(DEVICE_ID_KEY);
    if (existing) return existing;
    const id = randomUuid();
    window.localStorage.setItem(DEVICE_ID_KEY, id);
    return id;
  } catch {
    // Private mode / storage disabled: fall back to an ephemeral id.
    return randomUuid();
  }
}

/** Fresh UUID for a new booking attempt (reused on retry). */
export function newIdempotencyKey(): string {
  return randomUuid();
}
