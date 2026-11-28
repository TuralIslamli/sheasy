## 🎫 TASK: [AUTH-00] Scaffold backend foundation: error contract, security filter, rate limiting

Owner: **Rufat** (senior) · Complexity: **L** · Security review: **Leyla** (required)

### Context
No backend exists yet. Every R1 endpoint relies on the same foundation: Spring Boot project, Flyway, JWT verification, unified errors, PII-safe logging and Redis-based rate limits. Doing it once avoids 14 inconsistent implementations.

### Scope
- `apps/backend`: Java 21, Spring Boot 3.3, Maven wrapper, JPA, Flyway, PostgreSQL 16, Redis (Lettuce), Testcontainers.
- Flyway `V1__baseline.sql` with **all R1 tables** from `specs/data-models.md` §1–§9 (users, master_profiles, master_slugs, working_hours, services, clients, appointments, online_bookings, devices), all CHECKs and indexes.
- Global exception handler → `ErrorResponse {code, message, details?, traceId}`.
- JWT RS256 verification filter for authenticated routes; public routes: `/v1/auth/**` except `/v1/auth/logout`, `/v1/public/**`, `/actuator/health`.
- Reusable Redis rate limiter (fixed-window counters with TTL) and `Retry-After` support.
- Logging: JSON logs, `traceId` in MDC, PII masking helper for phones.
- Config by env vars: `DB_URL`, `DB_USER`, `DB_PASSWORD`, `REDIS_URL`, `JWT_PRIVATE_KEY`, `JWT_PUBLIC_KEY`, `JWT_KID`, `HMAC_SECRET`, `OTP_PEPPER`, `WEB_DOMAIN`, `API_DOMAIN`, `CORS_ALLOWED_ORIGINS`, `SMS_PROVIDER` (`stub` | `localsms`), `FCM_CREDENTIALS`.
- OpenAPI diff check in CI against `specs/api.openapi.yaml` (springdoc output vs spec — fail on breaking diff).

### Flow
Request → CORS (public only) → rate limiter (if configured for route) → JWT filter → controller → service → exception handler → `ErrorResponse`.

### Business Rules
1. Error JSON always has `code` (from the list in `ErrorResponse.code` description), `message` (EN, technical), `traceId` (32 hex chars, W3C trace id); `details` optional.
2. Bean-validation failures → `400 VALIDATION_ERROR` with `details.fields = [{field, code}]`, `code ∈ {required, too_short, too_long, pattern, min, max, enum, format}`.
3. Missing / malformed / expired / bad-signature JWT → `401 UNAUTHORIZED`. Accepted alg: RS256 only; `kid` must match configured key.
4. Unknown route → `404 NOT_FOUND`; unhandled exception → `500 INTERNAL_ERROR` without stack trace or exception class.
5. `429` responses include `Retry-After` (integer seconds ≥ 1).
6. CORS only for `/v1/public/**`; origins from `CORS_ALLOWED_ORIGINS` (prod: `https://{WEB_DOMAIN}`); methods `GET, POST, OPTIONS`; headers `Content-Type, Idempotency-Key, X-Device-Id`.
7. Logs never contain: request bodies of `/v1/auth/**`, `password`, `newPassword`, `code`, `accessToken`, `refreshToken`, `verificationToken`, `fcmToken`, `notes`, `clientName`, `Authorization` header. Phones masked `+99450***4567`.
8. Client IP = first untrusted hop of `X-Forwarded-For` behind the configured proxy count (`TRUSTED_PROXY_HOPS`, default 1).
9. All timestamps serialized as UTC `Z`; `Asia/Baku` `ZoneId` bean for local computations.
10. Defaults: `language = az`, `timezone = Asia/Baku`, `subscription_tier = free`.

### ✅ Acceptance Criteria
**Validation**
- [ ] When a request body violates a schema constraint, then `400 VALIDATION_ERROR` with `details.fields[].field` naming the JSON field.
- [ ] When JSON is malformed, then `400 VALIDATION_ERROR`.

**Core Logic**
- [ ] When the app starts on an empty DB, Flyway creates all 9 R1 tables with constraints from `specs/data-models.md` (verified by a schema test).
- [ ] When the rate limiter for a key reaches its limit, the next call returns `429 RATE_LIMITED` with `Retry-After`.
- [ ] `GET /actuator/health` returns `200` without auth.

**Error Handling**
- [ ] When an unhandled exception occurs, then `500 INTERNAL_ERROR`, body has `traceId`, no stack trace.
- [ ] When a route does not exist, then `404 NOT_FOUND`.

**Security**
- [ ] When an authenticated route is called without `Authorization`, with an HS256 token, an expired token, or a wrong `kid`, then `401 UNAUTHORIZED`.
- [ ] A log-capture test for a login request with password `Secret123` and phone `+994501234567` finds neither `Secret123` nor `501234567` in logs; finds `+99450***4567`.
- [ ] `OPTIONS /v1/public/masters/x` from a non-allowed origin gets no `Access-Control-Allow-Origin`; from the allowed origin gets it.
- [ ] No secret has a default value in `application.yml` for `prod` profile (app fails to start without them).

**API Contract**
- [ ] Every error body validates against `ErrorResponse` in `specs/api.openapi.yaml`.
- [ ] CI step fails when the generated OpenAPI differs breakingly from `specs/api.openapi.yaml`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| GET | /actuator/health | No |

### 📎 Dependencies
- R1-06 (Qabil): Postgres + Redis in `infra/docker-compose.dev.yml` and dev environment.
- ADR-0001, ADR-0002, ADR-0004.

### 🚫 Out of Scope
- Auth endpoints (AUTH-01, AUTH-02, AUTH-03).
- Deployment and CI pipeline infrastructure beyond the OpenAPI diff step (R1-06).
- Monitoring / Sentry setup (R1-06).
