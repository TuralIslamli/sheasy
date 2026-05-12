# ADR-0003: Mobile State = Riverpod 2

Status: accepted.

## Context

Flutter state management must support feature-first architecture, testability, async data, and clear dependency injection.

## Decision

Use Riverpod 2.

## Alternatives

- Bloc
- Provider
- GetX

## Consequences

- Strong testability and composability.
- Less boilerplate than Bloc for small to medium features.
- Requires discipline around provider naming and feature boundaries.

