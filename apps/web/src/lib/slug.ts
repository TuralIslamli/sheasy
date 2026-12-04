// Slug format + reserved first segments (release-1 §6.6).
// Validate before ever calling the backend (Leyla F-1).

const SLUG_RE = /^[a-z0-9-]{3,30}$/;

/** Reserved first path segments: these are site routes, not master slugs. */
export const RESERVED_SEGMENTS = new Set([
  'az',
  'ru',
  'en',
  'legal',
  'blog',
  'support',
  'api',
  'pricing',
  'qiymet',
  'tseny',
  '_next',
  'favicon.ico',
  'robots.txt',
  'sitemap.xml',
]);

export function isValidSlug(slug: string): boolean {
  return SLUG_RE.test(slug);
}

export function isReserved(segment: string): boolean {
  return RESERVED_SEGMENTS.has(segment.toLowerCase());
}
