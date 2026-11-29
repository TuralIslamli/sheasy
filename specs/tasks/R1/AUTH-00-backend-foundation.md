## 🎫 TASK: [AUTH-00] Scaffold backend foundation: error contract, security filter, rate limiting

Owner: **Rufat** (senior) · Complexity: **L** · Security review: **Leyla** (required) · Updated 2026-11-29 (D-43, D-47, D-48)

> **2026-11-29 (D-56, D-59):** this task is merged. Its schema (11 tables, `master_profiles`, phone + password columns), the JWT rule on `password_changed_at` and the `SMS_*` configuration are superseded; the follow-up changes are task **PROFILE-06** (`specs/data-models.md` §16). Text below is the task as it was implemented.

### Context
No backend exists yet. Every R1 endpoint relies on the same foundation: Spring Boot project, Flyway, JWT verification, unified errors, PII-safe logging and Redis-based rate limits. Doing it once avoids 14 inconsistent implementations.

### Scope
- `apps/backend`: Java 21, Spring Boot 3.3, Maven wrapper, JPA, Flyway, PostgreSQL 16, Redis (Lettuce), Testcontainers.
- Flyway `V1__baseline.sql` with **all 11 R1 tables** from `specs/data-models.md` §1–§9 (users, master_profiles, master_slugs, working_days, working_breaks, days_off, services, clients, appointments, online_bookings, devices), all CHECKs and indexes.
- Global exception handler → `ErrorResponse {code, message, details?, traceId}`.
- JWT RS256 verification filter for authenticated routes (loads the user: deleted user or token older than `password_changed_at` → 401); public routes: `/v1/auth/**` except `/v1/auth/logout`, `/v1/public/**`, `/actuator/health`.
- Reusable Redis rate limiter (fixed-window counters with TTL) and `Retry-After` support.
- Logging: JSON logs, `traceId` in MDC, PII masking helper for phones; access log without query string for `/v1/clients`.
- Client IP resolver (trusted proxy) and security response headers.
- Config by env vars: `DB_URL`, `DB_USER`, `DB_PASSWORD`, `REDIS_URL`, `JWT_PRIVATE_KEY`, `JWT_PUBLIC_KEY`, `JWT_KID`, `HMAC_SECRET`, `OTP_PEPPER`, `WEB_DOMAIN` (prod `sheasy.az`), `API_DOMAIN` (prod `api.sheasy.az`), `CORS_ALLOWED_ORIGINS` (prod `https://sheasy.az`), `TRUSTED_PROXY_HOPS`, `TRUSTED_PROXY_CLOUDFLARE` (`true|false`, default `false`) + `CLOUDFLARE_IP_RANGES`, `ALLOWED_MOBILE_PREFIXES` (default `10,50,51,55,60,70,77,99`), `SMS_PROVIDER` (`stub` | `localsms`), `SMS_DAILY_CAP` (default `300`), `TERMS_VERSION`, `PRIVACY_POLICY_VERSION`, `WEB_INTERNAL_KEY`, `BOOKING_CAPTCHA_ENABLED` (default `false`), `TURNSTILE_SECRET_KEY`, `FCM_CREDENTIALS`.
- OpenAPI diff check in CI against `specs/api.openapi.yaml` (springdoc output vs spec — fail on breaking diff).

### Flow
Request → CORS (public only) → rate limiter (if configured for route) → JWT filter → controller → service → exception handler → `ErrorResponse`.

### Business Rules
1. Error JSON always has `code` (from the list in `ErrorResponse.code` description), `message` (EN, technical), `traceId` (32 hex chars, W3C trace id); `details` optional.
2. Bean-validation failures → `400 VALIDATION_ERROR` with `details.fields = [{field, code}]`, `code ∈ {required, too_short, too_long, pattern, min, max, enum, format}`.
3. Missing / malformed / expired / bad-signature JWT → `401 UNAUTHORIZED`. Accepted alg: RS256 only; `kid` must match configured key. The filter loads the user by `sub`: not found (deleted) → `401 UNAUTHORIZED`; `iat` < `users.password_changed_at` truncated to seconds → `401 UNAUTHORIZED` (D-48).
4. Unknown route → `404 NOT_FOUND`; unhandled exception → `500 INTERNAL_ERROR` without stack trace or exception class.
5. `429` responses include `Retry-After` (integer seconds ≥ 1).
6. CORS only for `/v1/public/**`; origins from `CORS_ALLOWED_ORIGINS` (prod: `https://{WEB_DOMAIN}`); methods `GET, POST, OPTIONS`; headers `Content-Type, Idempotency-Key, X-Device-Id`.
7. Logs never contain: request bodies of `/v1/auth/**` and `/v1/public/**/bookings`, `password`, `newPassword`, `code`, `accessToken`, `refreshToken`, `verificationToken`, `fcmToken`, `captchaToken`, `notes`, `label`, `clientName`, `clientPhone`, `phoneNumber` (only masked), headers `Authorization`, `X-Internal-Key`, `X-Device-Id`, `Idempotency-Key`, raw client IP (only `ipHash`). Phones masked `+99450***4567`. Access logs record the path of `GET /v1/clients` without the query string (D-48).
8. Client IP (D-48): `TRUSTED_PROXY_HOPS` is required in `stg` and `prod` profiles (no default; startup fails without it); `dev`/`test` default `0` (use the socket address). IP = entry of `X-Forwarded-For` at index (entries − `TRUSTED_PROXY_HOPS`); if `X-Forwarded-For` has fewer entries than `TRUSTED_PROXY_HOPS`, the socket address is used. If `TRUSTED_PROXY_CLOUDFLARE=true`, `CF-Connecting-IP` is used only when the hop that added it is inside `CLOUDFLARE_IP_RANGES`; otherwise it is ignored.
9. All timestamps serialized as UTC `Z`; `Asia/Baku` `ZoneId` bean for local computations.
10. Defaults: `language = az`, `timezone = Asia/Baku`, `subscription_tier = free`.
11. Security headers on every API response: `Strict-Transport-Security: max-age=31536000; includeSubDomains` (stg/prod), `X-Content-Type-Options: nosniff`; on every authenticated response also `Cache-Control: no-store`.
12. Configuration values listed in Scope that are secrets (`*_KEY`, `*_SECRET`, `*_PEPPER`, `DB_PASSWORD`, `FCM_CREDENTIALS`) have no default in `prod`/`stg` profiles.

### ✅ Acceptance Criteria
**Validation**
- [ ] When a request body violates a schema constraint, then `400 VALIDATION_ERROR` with `details.fields[].field` naming the JSON field.
- [ ] When JSON is malformed, then `400 VALIDATION_ERROR`.

**Core Logic**
- [ ] When the app starts on an empty DB, Flyway creates all 11 R1 tables with constraints from `specs/data-models.md` (verified by a schema test), incl. `users.terms_*` columns and `online_bookings.client_phone_hash` (no `client_phone` column).
- [ ] When the rate limiter for a key reaches its limit, the next call returns `429 RATE_LIMITED` with `Retry-After`.
- [ ] `GET /actuator/health` returns `200` without auth.

**Error Handling**
- [ ] When an unhandled exception occurs, then `500 INTERNAL_ERROR`, body has `traceId`, no stack trace.
- [ ] When a route does not exist, then `404 NOT_FOUND`.

**Security**
- [ ] When an authenticated route is called without `Authorization`, with an HS256 token, an expired token, or a wrong `kid`, then `401 UNAUTHORIZED`.
- [ ] When a valid token's user is deleted, or its `iat` is earlier than the user's `password_changed_at`, then `401 UNAUTHORIZED`.
- [ ] With `TRUSTED_PROXY_HOPS=1` and request `X-Forwarded-For: 1.2.3.4, 5.6.7.8`, the resolved IP is `5.6.7.8` (spoofed first entry ignored); with `TRUSTED_PROXY_HOPS=2` it is `1.2.3.4`.
- [ ] With `TRUSTED_PROXY_CLOUDFLARE=true`, `CF-Connecting-IP` from a hop outside `CLOUDFLARE_IP_RANGES` is ignored.
- [ ] When the `prod` profile starts without `TRUSTED_PROXY_HOPS`, the app fails to start.
- [ ] Every API response has `X-Content-Type-Options: nosniff`; authenticated responses have `Cache-Control: no-store`; `stg`/`prod` responses have HSTS.
- [ ] A log-capture test for `GET /v1/clients?query=Aysel` finds no `Aysel` in access or application logs.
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
- Monitoring / Sentry setup, alert routing, per-environment proxy values and the spoofed-IP check on real hosting (R1-06, checklist in `specs/release-1.md` §8.1).
