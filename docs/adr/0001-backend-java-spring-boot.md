# ADR-0001: Backend = Java 21 + Spring Boot 4.1

Status: accepted. Updated 29.11.2026 (TECH-01, decision D-52): Spring Boot 3.3.x → 4.1.x.

## Context

Sheasy needs a reliable backend for auth, appointments, subscriptions, public booking, notifications, and local acquiring integrations.

## Decision

Use Java 21 and Spring Boot 4.1.x (4.1.3 as of 29.11.2026), with the Spring Boot 4 stack: Spring Framework 7,
Spring Security 7, Hibernate 7, Jackson 3, Flyway 12, Testcontainers 2, JUnit 6.

## Version history

| Date | Version | Why |
|---|---|---|
| AUTH-00 (11.2026) | 3.3.13 | Initial choice. |
| 29.11.2026 (TECH-01) | 4.1.3 | 3.3 lost free (OSS) security patches on 30.06.2025, 3.5 on 30.06.2026. Upgraded right after AUTH-00, while the code base is small (D-52). |

Support status checked on 29.11.2026 (spring.io release blog and [endoflife.date/spring-boot](https://endoflife.date/spring-boot),
which follows the spring.io support calendar):

| Line | Latest | OSS support ends |
|---|---|---|
| 4.2 | 4.2.0 (19.11.2026) | 31.12.2027 |
| 4.1 | 4.1.3 (19.11.2026) | 31.07.2027 |
| 4.0 | 4.0.10 | 31.12.2026 |
| 3.5 | 3.5.16 | ended 30.06.2026 |
| 3.3 | 3.3.13 | ended 30.06.2025 |

Why 4.1 and not 4.2 (the newest line):

- springdoc-openapi for Boot 4.2 (3.2.1+) moves to swagger-core 3 (Jackson 3). The OpenAPI contract test uses
  openapi-diff 2.1.7 (latest), whose swagger-parser runs on swagger-core 2: both cannot be on one classpath.
  springdoc 3.2.0 is built on Boot 4.1 with swagger-core 2.
- 4.2.0 was released 10 days before the upgrade; 4.1 has three patch releases.

Next step: move to 4.2 before 4.1 OSS support ends (31.07.2027), once openapi-diff supports swagger-core 3
(or the contract checker no longer needs it). 4.1 → 4.2 is a minor upgrade.

Dependency vulnerabilities are checked by OWASP Dependency-Check (`.github/workflows/backend-dependency-scan.yml`,
fails on CVSS ≥ 7).

## Alternatives

- Node.js + Fastify
- Kotlin + Ktor
- Go + Echo

## Consequences

- Strong ecosystem for auth, validation, persistence, scheduling, and banking-style integrations.
- Higher boilerplate than some alternatives.
- Good long-term maintainability for a solo-founder product with AI agents.
- A Spring Boot minor line gets about 13 months of OSS support: plan one minor upgrade per year.
