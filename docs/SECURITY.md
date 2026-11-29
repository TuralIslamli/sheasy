# Security

Status: draft.

## Scope

Sheasy handles PII including phone number, name, email, appointments, and payment/subscription metadata.

## Required Controls

- Secrets only through environment variables or platform secret stores.
- Passwords hashed with bcrypt cost 12.
- JWT access tokens expire after 15 minutes.
- Refresh tokens expire after 30 days and are stored server-side in Redis.
- OTP codes expire after 5 minutes.
- Rate limiting on auth, OTP, public booking, and payment endpoints.
- PII masked in logs and Sentry.
- No stack traces returned to clients.
- CORS restricted by environment.
- Mobile tokens stored in Keychain/Keystore through `flutter_secure_storage`.
- Web server-side secrets must not enter the client bundle.

## Release Requirements

- Privacy Policy published.
- Terms published.
- Delete account flow works.
- App Store App Privacy Details and Google Play Data Safety match Privacy Policy.
- Dependency scanning reviewed.
- Lawyer's opinion on data storage outside Azerbaijan (EU hosting, US sub-processors FCM / Sentry / Vercel) received before public R1 (Q-49).
- Masters accept Terms and Privacy Policy at registration; accepted versions and time are stored.

## R1 Requirements (from review R1-02, Leyla, 2026-11-28)

Source: `docs/security/R1-spec-review.md`. Recommended by Leyla; adoption into specs is decided by Nigar. Until the specs are updated, these apply to every R1 task.

### Auth
- OTP: 6 digits from a CSPRNG, stored only as a hash (with pepper), TTL 300 s, max 3 wrong attempts then 300 s lock, resend cooldown 60 s, max 3 SMS per phone per 60 min, max 10 OTP requests per IP per 60 min.
- Global daily SMS cap (`SMS_DAILY_CAP`, start value 300) with an alert at 50 % and 100 %.
- Only AZ mobile prefixes may receive SMS; the prefix list is backend configuration (`ALLOWED_MOBILE_PREFIXES`), not hard-coded.
- Password: 8–64 characters and ≤ 72 bytes UTF-8 after Unicode NFC normalization; ≥ 1 letter and ≥ 1 digit (D-22); reject common passwords (built-in list) and passwords containing the 9 digits of the phone number. The same normalization is used for register, login, reset and account deletion.
- Login: 5 failed attempts per phone in 15 min → 15 min lock; 20 per IP in 15 min → `429`. Unknown phone and wrong password return identical responses and comparable timing.
- Refresh tokens: opaque 256-bit, stored as hashes, rotated on every refresh, reuse of a rotated token revokes all sessions (after a 30 s grace period for the immediately previous token); max 10 sessions per user.
- Access tokens issued before `password_changed_at` are rejected; tokens of deleted users are rejected.
- Password reset does not reveal whether a phone is registered.

### Public booking
- Limits L1–L6 as in `specs/release-1.md` §6.13, with L5 = 20 per master per 24 h and L7 = 3 successful bookings per (IP, master) per 24 h.
- Public `429 BOOKING_LIMIT_REACHED` has no `details` and one generic text; the limit type goes only to logs and metrics. Public errors never reveal another person's bookings or presence in a master's book.
- Cloudflare Turnstile is implemented in R1 behind `BOOKING_CAPTCHA_ENABLED` (default `false`).
- Client IP is derived from a per-environment `TRUSTED_PROXY_HOPS`; a test on each environment proves a spoofed `X-Forwarded-For` does not change the detected IP.
- Server-side requests from the web app use a secret internal key with their own rate limit; the key never enters the client bundle.
- IP, device id and the client phone used for limits are stored only as HMAC-SHA256; IP and device hashes are nulled after 90 days.
- Client consent: required, not pre-ticked; stored with time, Privacy Policy version and locale.

### Push
- Push payload: no phone, notes, price or tokens; client name ≤ 30 chars and service name only. Android notifications use `visibility = PRIVATE`.

### Data on the device (mobile)
- Hive boxes with client or appointment data are encrypted (`HiveAesCipher`, key in `flutter_secure_storage`) and deleted on logout, session expiry and account deletion.
- Android app data backup is disabled or excludes Hive and preferences.
- Network logging only in debug builds, never `/auth/**` bodies, `Authorization`, tokens.

### Logs, URLs, monitoring
- Never logged: passwords, OTP codes, any tokens, FCM tokens, notes, client names, raw IPs, `X-Device-Id`; phones only masked (`+99450***4567`).
- Access logs do not record the query string of `/v1/clients` (search by name/phone), or search moves to a request body.
- Sentry: `sendDefaultPii=false`, scrubbing of the fields above, EU region if available.

### Web and API headers
- Web: CSP with nonces (no `unsafe-inline` scripts), `frame-ancestors 'none'`, `Referrer-Policy: strict-origin-when-cross-origin`, `X-Content-Type-Options: nosniff`, HSTS; no third-party scripts or analytics collecting name or phone.
- API: HSTS, `nosniff`, `Cache-Control: no-store` on authenticated responses.

### Backups and deletion
- Account deletion is immediate and irreversible; slugs stay reserved.
- External database dumps are encrypted before upload, never stored as CI artifacts or printed to logs, kept in the EU for ≤ 30 days; backup retention is stated in the Privacy Policy.


## Logs (backend, agreed in AUTH-00 reviews, 2026-11-29)

Source: `docs/security/AUTH-00-code-review.md` (Leyla), `docs/qa/AUTH-00-qa.md` (Idrak). Implemented in `apps/backend` (`logback-spring.xml`, `application.yml`) and covered by tests.

- **Database errors.** The Hibernate logger `org.hibernate.engine.jdbc.spi.SqlExceptionHelper` is off, and the PostgreSQL driver runs with `logServerErrorDetail=false`. Exception messages then do not carry `Failing row contains (…)` / `Key (…)=(…)`, which hold names, notes and phones. Unhandled exceptions are logged only as exception classes and stack frames with a `traceId`, never with messages (`SafeThrowable`). Test: `DatabaseErrorLoggingTest`.
- **Redis.** Command and connect timeout is 2 s. The rate limiter is fail-closed: when Redis is down or hung, a rate-limited request ends with `500 INTERNAL_ERROR` (ErrorResponse, no details) within the timeout. Routes that do not use Redis keep working. Test: `RedisUnavailableTest`.
- **Phone masking safety net.** In every logged string value, AZ phone numbers are masked to the prefix and the last 4 digits: `+99450***4567`, `99450***4567`, `050***4567`. Digit runs inside identifiers (UUIDs, trace ids, hex) are not touched. Numbers with spaces or dashes (`050 123 45 67`) are **not** covered, so code must log phones only through `PiiMasker`. Tests: `PiiLoggingTest`.
- **Sensitive field names** are always logged as `***`, both in their JSON field and inside the formatted message (`kv("clientName", …)` in a `{}` placeholder): password, newPassword, code, otp, accessToken, refreshToken, verificationToken, fcmToken, captchaToken, notes, label, name, clientName, clientPhone, phone, phoneNumber, email, query, Authorization, X-Internal-Key, X-Device-Id, Idempotency-Key, X-Forwarded-For, CF-Connecting-IP, ip. The list lives in `logback-spring.xml` and `MaskingMessageJsonProvider` and must be kept in sync.
- **Names and notes cannot be detected automatically.** Never log them. Every task that handles client names or notes (CLIENTS, APPOINTMENTS, BOOKING, …) includes a log-capture test with a name marker in its acceptance criteria.
- **No framework default credentials.** Spring Boot's in-memory user is disabled, so no "generated security password" is logged in any profile. Test: `DeployedProfileStartupTest`.
