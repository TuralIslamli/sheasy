# Sheasy Web

Public booking page `sheasy.az/<slug>` (UI-10) and, later, the landing, legal
and SEO pages. Next.js 14 (App Router), TypeScript strict, Tailwind, next-intl.

## Run locally

```bash
pnpm install
cp .env.example .env.local   # set NEXT_PUBLIC_API_BASE_URL + SHEASY_INTERNAL_API_KEY
pnpm dev                     # http://localhost:3000
```

Open `http://localhost:3000/aynur-nails` — you are redirected to
`/<locale>/aynur-nails` (locale from the `NEXT_LOCALE` cookie, then
`Accept-Language`, else `az`). Switch language with the AZ / RU / EN buttons.

## Scripts

- `pnpm dev` — dev server
- `pnpm lint` — ESLint (next/core-web-vitals)
- `pnpm test` — Jest + React Testing Library (unit + component)
- `pnpm build` — production build

## Architecture (UI-10)

- `src/middleware.ts` — locale redirect (D-41) + security headers with a
  per-request CSP nonce (D-48).
- `src/app/[locale]/[slug]/page.tsx` — SSR: fetches the master profile with
  `X-Internal-Key` (server-only secret) and `revalidate: 60`; handles
  404 / unavailable / old-slug 308.
- `src/components/booking/*` — client flow: 3 steps (service → time → details,
  variant B, D-53), slot fetching, booking submit, confirmation.
- `src/lib/*` — API clients (server + browser), formatters, phone/name
  validation, device id, slug rules.
- `messages/{az,ru,en}.json` — all user-facing strings (no hard-coded text).

Client name and phone go straight from the browser to the API — never through
the Next.js server, never into logs, analytics or the URL.
