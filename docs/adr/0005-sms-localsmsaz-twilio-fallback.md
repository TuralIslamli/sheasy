# ADR-0005: SMS Provider = LocalSMS.az Primary, Twilio Fallback

Status: proposed.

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

