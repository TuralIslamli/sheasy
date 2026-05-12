# ADR-0001: Backend = Java 21 + Spring Boot 3.3

Status: accepted.

## Context

Sheasy needs a reliable backend for auth, appointments, subscriptions, public booking, notifications, and local acquiring integrations.

## Decision

Use Java 21 and Spring Boot 3.3.x.

## Alternatives

- Node.js + Fastify
- Kotlin + Ktor
- Go + Echo

## Consequences

- Strong ecosystem for auth, validation, persistence, scheduling, and banking-style integrations.
- Higher boilerplate than some alternatives.
- Good long-term maintainability for a solo-founder product with AI agents.

