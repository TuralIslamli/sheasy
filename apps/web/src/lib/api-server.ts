import 'server-only';
import { API_BASE_URL } from './env';
import { isValidSlug } from './slug';
import type { PublicMaster } from './types';

export type ProfileResult =
  | { status: 'ok'; master: PublicMaster }
  | { status: 'not_found' }
  | { status: 'rate_limited' }
  | { status: 'error' };

/**
 * Server-side fetch of the public master profile (SSR for SEO).
 * - Sends X-Internal-Key from the server env (never NEXT_PUBLIC, never logged).
 * - no-store: Next keeps the old copy when the API answers 404, so a cached
 *   page would outlive a deleted or blocked master (TECH-62).
 * - Validates slug format before calling the backend — Leyla F-1.
 * Client name/phone never pass through the server; this call returns no PII.
 */
export async function fetchPublicMaster(slug: string): Promise<ProfileResult> {
  if (!isValidSlug(slug)) {
    return { status: 'not_found' };
  }

  const headers: Record<string, string> = { Accept: 'application/json' };
  const internalKey = process.env.SHEASY_INTERNAL_API_KEY;
  if (internalKey) {
    headers['X-Internal-Key'] = internalKey;
  }

  let res: Response;
  try {
    res = await fetch(
      `${API_BASE_URL}/public/masters/${encodeURIComponent(slug)}`,
      { headers, cache: 'no-store' },
    );
  } catch {
    return { status: 'error' };
  }

  // 400 here can only mean a slug the backend refused, often before Spring
  // (Tomcat / security firewall, e.g. `%`), with a non-JSON body (TECH-18).
  if (res.status === 404 || res.status === 400) return { status: 'not_found' };
  if (res.status === 429) return { status: 'rate_limited' };
  if (!res.ok) return { status: 'error' };

  try {
    const master = (await res.json()) as PublicMaster;
    return { status: 'ok', master };
  } catch {
    return { status: 'error' };
  }
}
