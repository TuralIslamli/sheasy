# ADR-0006: Web = Next.js 14 App Router + Vercel

Status: accepted.

## Context

The web app needs SEO pages, localized content, blog, public booking pages, and fast preview deployments.

## Decision

Use Next.js 14 App Router and Vercel hosting.

## Alternatives

- Astro
- Remix
- Hugo plus custom API layer

## Consequences

- Good SSR/SSG support and preview deploys.
- Strong fit for localized SEO and dynamic master pages.
- Some vendor coupling to Vercel.

