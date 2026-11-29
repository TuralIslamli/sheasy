# ADR-0004: Auth = BCrypt + JWT RS256 + OTP In Redis

Status: accepted, partly superseded (2026-11-29) by D-56 — no passwords (bcrypt is not used for masters), OTP is sent by email (TTL 600 s) instead of SMS, Google and Apple sign-in added; JWT RS256 15 min, refresh tokens in Redis 30 days and OTP hashes in Redis stay. Current rules: `specs/release-1.md` §6.2–§6.4. Rufat may write a new ADR when implementing AUTH-01/02.

## Context

Sheasy needs mobile-first auth with phone verification, secure password handling, refresh sessions, and OTP rate limiting.

## Decision

- Password hashing: bcrypt cost 12.
- Access token: JWT RS256, 15-minute TTL.
- Refresh token: server-side Redis record, 30-day TTL.
- OTP: Redis record, 5-minute TTL.

## Consequences

- Stateless access tokens and revocable refresh sessions.
- Redis is required for auth flows.
- Key rotation must be documented before production.

