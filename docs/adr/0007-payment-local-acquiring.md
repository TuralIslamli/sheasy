# ADR-0007: Payment = Local AZ Acquiring

Status: proposed.

## Context

Stripe is not available for Azerbaijan merchants in the target setup. Sheasy needs subscription payments for Pro.

## Decision

Choose a local acquiring provider after Phase 0/1 negotiations.

Candidate providers:

- eManat
- Azericard
- PASHA Bank acquiring

## Consequences

- Payment implementation depends on provider contract and API documentation.
- Fallback for MVP may be manual Pro activation after invoice/card transfer.
- Legal and privacy documents must match actual payment flow.

