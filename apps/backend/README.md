# Backend

Java 21, Spring Boot 4.1, Maven. Package root `app.sheasy`. Foundation: task AUTH-00 (`specs/tasks/R1/AUTH-00-backend-foundation.md`).

## Structure

```text
src/main/java/app/sheasy/
  SheasyApplication.java
  config/            SheasyProperties (env config), RequiredConfigGuard (fail fast in stg/prod), TimeConfig (UTC clock, Asia/Baku zone)
  common/error/      ErrorCode, ErrorResponse {code, message, details?, traceId}, ApiException, GlobalExceptionHandler, /error controller
  common/web/        RequestLoggingFilter (traceId + access log), ClientIpResolver (trusted proxy), RequestContext
  common/logging/    PiiMasker (phones), SafeThrowable (exceptions without messages)
  common/crypto/     PiiHasher (HMAC-SHA256 pseudonyms for IP / device / phone)
  common/ratelimit/  RateLimiter (Redis fixed window), RateLimitExceededException (429 + Retry-After)
  security/          SecurityConfig, JwtKeys, JwtService (RS256), JwtAuthenticationFilter, AuthenticatedUser
  user/              UserEntity, UserRepository (minimal, for the JWT filter)
src/main/resources/
  application*.yml   profiles: dev | test | stg | prod (exactly one must be active)
  db/migration/      Flyway, forward-only (V1__baseline.sql = all 11 R1 tables)
  logback-spring.xml JSON logs, phone masking safety net
```

Feature modules (auth, profile, schedule, services, clients, appointments, booking, devices) get their own
top-level packages next to `user/` as tasks land.

## Run locally

```bash
docker compose -f infra/docker-compose.dev.yml up -d
cd apps/backend
SPRING_PROFILES_ACTIVE=dev ./mvnw spring-boot:run
curl http://localhost:8080/actuator/health
```

The `dev` profile has local, non-secret defaults and generates an in-memory JWT key pair.

## Tests

```bash
./mvnw -B clean verify                 # Testcontainers (needs Docker) — CI default
```

Without Docker, against already running PostgreSQL 16 and Redis:

```bash
SHEASY_TEST_INFRA=local \
TEST_DB_URL=jdbc:postgresql://127.0.0.1:5432/sheasy_test TEST_DB_USER=sheasy TEST_DB_PASSWORD=sheasy \
TEST_REDIS_URL=redis://127.0.0.1:6379 \
./mvnw -B clean verify
```

`OpenApiContractTest` is the OpenAPI diff gate: it fails when the springdoc output has an operation that is not in
`specs/api.openapi.yaml` or differs from it in a breaking way.

## Configuration (environment variables)

| Variable | dev/test | stg/prod |
|---|---|---|
| `DB_URL`, `DB_USER`, `DB_PASSWORD`, `REDIS_URL` | local defaults | required |
| `JWT_PRIVATE_KEY` (PKCS#8 PEM), `JWT_PUBLIC_KEY` (X.509 PEM), `JWT_KID` | generated / `dev` | required, RSA ≥ 2048 |
| `HMAC_SECRET` (≥ 32 chars), `OTP_PEPPER`, `WEB_INTERNAL_KEY` | dev values | required |
| `FCM_CREDENTIALS` (secret: the Firebase service account JSON key as text, not a path) | empty → push stub (nothing is sent) | required; an invalid key fails startup |
| `TURNSTILE_SECRET_KEY` (secret) | empty | required only when `BOOKING_CAPTCHA_ENABLED=true` (startup fails otherwise) |
| `TRUSTED_PROXY_HOPS` | `0` | required |
| `EMAIL_PROVIDER` (`stub` in dev/test), `SUPPORT_EMAIL`, `TERMS_VERSION`, `PRIVACY_POLICY_VERSION` | dev values | required |
| `EMAIL_PROVIDER_API_KEY` (secret) | empty | required unless `EMAIL_PROVIDER=stub` |
| `GOOGLE_CLIENT_IDS` (comma-separated: iOS client id, server client id) | empty | optional until AUTH-02 (Google sign-in) is in the code |
| `APPLE_BUNDLE_ID`, `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_PRIVATE_KEY` (`.p8`), `APPLE_TOKEN_ENC_KEY` (32 random bytes) | empty | secrets; optional until AUTH-02 (Apple sign-in) is in the code (D-109) |
| `EMAIL_HTTP_PROVIDER_NAME`, `EMAIL_HTTP_URL` (HTTP email adapter; `EMAIL_PROVIDER` must equal the name) | empty | required unless `EMAIL_PROVIDER=stub`; any other `EMAIL_PROVIDER` fails startup |
| `EMAIL_FROM`, `EMAIL_DAILY_CAP` | `Sheasy <no-reply@sheasy.az>`, `500` | same defaults; runtime override of the cap: Redis `cfg:email_daily_cap` (1–100000, re-read ≤ 60 s) |
| `OTP_ADDR_HOURLY`, `OTP_ADDR_DAILY`, `OTP_IP_HOURLY`, `OTP_IP_DAILY`, `OTP_VERIFY_IP_HOURLY`, `OTP_USER_DAILY`, `SOCIAL_IP_15MIN` | `5`, `10`, `10`, `30`, `30`, `5`, `20` | same defaults; each an integer ≥ 1, else startup fails naming the variable |
| `BOOKING_IP_MASTER_DAILY` (L7, bookings to one master from one network / 24 h: one person filling a master's calendar under different phones) | `8` | same default; with captcha only: `10`; lower than `BOOKING_MASTER_DAILY`; an integer ≥ 1, else startup fails naming the variable |
| `BOOKING_IP_HOURLY` (L4, booking attempts from one network / 60 min, all masters, failed ones included: scripts and bursts) | `30` | same default; with captcha only: `60`; an integer ≥ 1, else startup fails naming the variable |
| `BOOKING_IP_DAILY` (L4, the same / 24 h: slow scripts that stay under the hourly limit) | `100` | same default; with captcha only: `300`; an integer ≥ 1, else startup fails naming the variable |
| `BOOKING_PHONE_MASTER_FUTURE` (L1, future bookings of one phone with one master: one client holding many slots) | `2` | same default; an integer ≥ 1, else startup fails naming the variable |
| `BOOKING_PHONE_DAILY` (L2, bookings of one phone / 24 h, all masters: mass bookings with one (or someone else's) number) | `5` | same default; an integer ≥ 1, else startup fails naming the variable |
| `BOOKING_DEVICE_DAILY` (L3, bookings of one device id / 24 h, all masters: one browser changing phones) | `5` | same default; an integer ≥ 1, else startup fails naming the variable |
| `BOOKING_MASTER_DAILY` (L5, online bookings of one master / 24 h: flooding a calendar from many networks) | `20` | same default; an integer ≥ 1, else startup fails naming the variable |
| `TRUSTED_PROXY_CLOUDFLARE` / `CLOUDFLARE_IP_RANGES` | `false` | `false`; ranges required when `true` |
| `WEB_DOMAIN` / `API_DOMAIN` | `sheasy.az` / `api.sheasy.az` | same defaults |
| `CORS_ALLOWED_ORIGINS` | `http://localhost:3000` | `https://{WEB_DOMAIN}` |
| `ALLOWED_MOBILE_PREFIXES` (client phone of online bookings), `BOOKING_CAPTCHA_ENABLED` | `10,50,51,55,60,70,77,99`, `false` | same defaults |

Generate a key pair: `openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out jwt.pem && openssl pkey -in jwt.pem -pubout -out jwt.pub.pem`
(never commit them; `*.pem` is git-ignored).
