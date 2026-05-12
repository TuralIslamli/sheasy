# ADR-0002: PostgreSQL 16 As Primary Database

Status: accepted.

## Context

The product stores relational business data: users, clients, services, appointments, transactions, subscriptions, and audit-like records.

## Decision

Use PostgreSQL 16 as the primary database.

## Consequences

- Strong relational integrity and transactions.
- Good fit for finance/payment records.
- JSONB remains available for flexible provider payloads when needed.

