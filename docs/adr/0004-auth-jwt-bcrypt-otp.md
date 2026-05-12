# ADR-0004: Auth = BCrypt + JWT RS256 + OTP In Redis

Status: accepted.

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

