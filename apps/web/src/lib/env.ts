// Config, never hard-coded (D-47). Domains and API base come from env.

/** Browser-facing API base, e.g. https://api.sheasy.az/v1. */
export const API_BASE_URL =
  process.env.NEXT_PUBLIC_API_BASE_URL ?? 'https://api.sheasy.az/v1';

export const API_DOMAIN = process.env.NEXT_PUBLIC_API_DOMAIN ?? 'api.sheasy.az';

export const WEB_DOMAIN = process.env.WEB_DOMAIN ?? 'sheasy.az';

export const TURNSTILE_SITE_KEY =
  process.env.NEXT_PUBLIC_TURNSTILE_SITE_KEY ?? '';
