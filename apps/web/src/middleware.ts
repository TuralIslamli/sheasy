import { NextRequest, NextResponse } from 'next/server';
import { locales, defaultLocale, isLocale, localeCookie } from './i18n/config';
import { isReserved } from './lib/slug';

/**
 * Locale routing (D-41): `/<slug>` → 307 to `/<locale>/<slug>`.
 * Locale is picked from NEXT_LOCALE cookie → Accept-Language (az/ru/en) → az.
 * Also attaches security headers with a per-request CSP nonce (D-48).
 */
function pickLocale(req: NextRequest): string {
  const cookieLocale = req.cookies.get(localeCookie)?.value;
  if (cookieLocale && isLocale(cookieLocale)) return cookieLocale;

  const accept = req.headers.get('accept-language') ?? '';
  for (const part of accept.split(',')) {
    const tag = part.split(';')[0].trim().slice(0, 2).toLowerCase();
    if (isLocale(tag)) return tag;
  }
  return defaultLocale;
}

function buildCsp(nonce: string): string {
  const isDev = process.env.NODE_ENV !== 'production';

  // API origin for connect-src. Prefer the full base URL (carries the scheme,
  // e.g. http://localhost:8080 in dev), fall back to https + the domain.
  const apiDomain = process.env.NEXT_PUBLIC_API_DOMAIN ?? 'api.sheasy.az';
  let apiOrigin = `https://${apiDomain}`;
  try {
    const base = process.env.NEXT_PUBLIC_API_BASE_URL;
    if (base) apiOrigin = new URL(base).origin;
  } catch {
    // keep the https fallback
  }

  // Dev: Next.js HMR/React Refresh needs 'unsafe-eval'; the dev server also uses
  // a websocket for live reload. Prod stays strict (no eval, https API only).
  const scriptSrc = isDev
    ? `script-src 'self' 'unsafe-eval' 'nonce-${nonce}' https://challenges.cloudflare.com`
    : `script-src 'self' 'nonce-${nonce}' https://challenges.cloudflare.com`;
  const connectSrc = isDev
    ? `connect-src 'self' ${apiOrigin} ws://localhost:3000`
    : `connect-src 'self' ${apiOrigin}`;

  return [
    `default-src 'self'`,
    scriptSrc,
    `style-src 'self' 'unsafe-inline'`,
    `img-src 'self' data:`,
    `font-src 'self'`,
    `frame-src https://challenges.cloudflare.com`,
    connectSrc,
    `frame-ancestors 'none'`,
    `base-uri 'self'`,
    `form-action 'self'`,
  ].join('; ');
}

function withSecurityHeaders(res: NextResponse, nonce: string): NextResponse {
  res.headers.set('Content-Security-Policy', buildCsp(nonce));
  res.headers.set('Referrer-Policy', 'strict-origin-when-cross-origin');
  res.headers.set('X-Content-Type-Options', 'nosniff');
  res.headers.set(
    'Strict-Transport-Security',
    'max-age=31536000; includeSubDomains',
  );
  return res;
}

export function middleware(req: NextRequest) {
  const { pathname } = req.nextUrl;
  const nonce = crypto.randomUUID();

  // Slugs and routes are lower-case only; a printed link may not be (TECH-136).
  // A path with `%` is never a slug: left as it is.
  const path = pathname.includes('%') ? pathname : pathname.toLowerCase();
  const segments = path.split('/').filter(Boolean);
  const first = segments[0];

  // TECH-45: a path Next cannot decode (raw `%`) gets its bare 400 page.
  // Serve it as `/<locale>/_` instead: `_` is never a valid slug, so the
  // page answers with the normal 404 "not found" without calling the API.
  let undecodable = false;
  try {
    decodeURIComponent(pathname);
  } catch {
    undecodable = true;
  }

  if (path !== pathname && isReserved(first)) {
    const url = req.nextUrl.clone();
    url.pathname = path;
    return withSecurityHeaders(NextResponse.redirect(url, 307), nonce);
  }

  // Already locale-prefixed: just add headers (and nonce for the request).
  if ((first && isLocale(first)) || undecodable) {
    const csp = buildCsp(nonce);
    const requestHeaders = new Headers(req.headers);
    requestHeaders.set('x-nonce', nonce);
    // Next.js reads the nonce from the request CSP header and applies it to its
    // own <script> tags.
    requestHeaders.set('Content-Security-Policy', csp);
    // next-intl reads it where no locale param is passed (metadata of the 404 page).
    const locale = first && isLocale(first) ? first : pickLocale(req);
    requestHeaders.set('X-NEXT-INTL-LOCALE', locale);
    if (undecodable) {
      const url = req.nextUrl.clone();
      url.pathname = `/${locale}/_`;
      const res = NextResponse.rewrite(url, { request: { headers: requestHeaders } });
      return withSecurityHeaders(res, nonce);
    }
    const res = NextResponse.next({ request: { headers: requestHeaders } });
    return withSecurityHeaders(res, nonce);
  }

  // Reserved non-locale segment (e.g. /legal): leave untouched.
  if (first && isReserved(first)) {
    const res = NextResponse.next();
    return withSecurityHeaders(res, nonce);
  }

  // Bare slug (or root): redirect to the locale-prefixed URL.
  const locale = pickLocale(req);
  const url = req.nextUrl.clone();
  url.pathname = `/${locale}${path === '/' ? '' : path}`;
  const res = NextResponse.redirect(url, 307);
  return withSecurityHeaders(res, nonce);
}

export const config = {
  // Skip Next internals and static assets.
  matcher: ['/((?!_next|favicon.ico|robots.txt|sitemap.xml|.*\\..*).*)'],
};

export { locales };
