# ADR-0005: SMS Provider = LocalSMS.az Primary, Twilio Fallback

Status: superseded (2026-11-29) by D-56 — masters sign in by email code, Google or Apple; Sheasy sends no SMS in R1. Kept for history; see `specs/release-1.md` §6.2 (email sending abstraction).

## Context

Sheasy targets Azerbaijan and needs reliable OTP delivery to local phone numbers.

## Decision

Use a provider abstraction:

- LocalSMS.az as primary.
- Twilio as fallback where feasible.

## Consequences

- Provider outages can be mitigated by switching implementation.
- Contract and API access are external blockers.
- OTP delivery must be observable without logging OTP values.

