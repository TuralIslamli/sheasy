# Security

Status: draft.

## Scope

Sheasy handles PII including the master's email and contact phone, client names and phones, appointments, and (later) payment/subscription metadata.

## Required Controls

- Secrets only through environment variables or platform secret stores.
- No passwords (D-56): masters sign in by a one-time email code, Google or Apple.
- JWT access tokens expire after 15 minutes.
- Refresh tokens expire after 30 days and are stored server-side in Redis.
- Email sign-in codes expire after 10 minutes (D-56; Leyla ✅, Q-68 closed).
- Rate limiting on sign-in (codes, Google, Apple), public booking, and payment endpoints.
- PII masked in logs and Sentry.
- No stack traces returned to clients.
- Request body size (TECH-04, PROFILE-01 F-1): every JSON request body is capped at 256 KB through Jackson `StreamReadConstraints.maxDocumentLength` (`JsonLimitsConfig`), chunked bodies included; over the limit → `400 VALIDATION_ERROR` without details. Request bodies are read only through typed DTOs and the Spring JSON converter: no `@RequestBody String`/`byte[]`/`InputStream` and no filter that buffers the body (they would bypass the limit). A task that adds file upload sets its own `spring.servlet.multipart.*` limits and gets a security review; a task that adds a non-JSON body (e.g. a payment webhook with a raw body for signature checks) sets its own size limit.
- Raw length limit before Unicode normalization (TECH-61): `Normalizer` (NFC, NFD, NFKC, NFKD) takes quadratic time on a long run of combining marks (120 000 marks in a 240 KB body: 6–18 s of CPU), so user text is never normalized before its raw length in UTF-16 units is checked. Person names: `PersonName.normalize` answers `too_long` over 512 units without normalizing (60 code points take at most 240 units in NFD); the client search is limited to 60 by `@Size`; the brand check (NFKD) and the link/phone check (NFKC) run only on a name that has already passed validation. A new use of `Normalizer` on request text gets such a limit and a test with alternating combining marks (`U+0301 U+0323`).
- CORS restricted by environment.
- Mobile tokens stored in Keychain/Keystore through `flutter_secure_storage`; iOS Keychain items use `KeychainAccessibility.first_unlock_this_device`.
- Web server-side secrets must not enter the client bundle.
- Dependencies with native code (Flutter plugins with Android/iOS code, packages with install scripts) that have not been reviewed by Leyla are pinned to an exact version in `pubspec.yaml` / `package.json` (no `^` or `~`); an upgrade is a separate change with a security review. `pubspec.lock` and `pnpm-lock.yaml` are committed and CI installs only from them (`flutter pub get --enforce-lockfile`, `pnpm install --frozen-lockfile`). (FB-06 review, Leyla, 2026-12-22)

## Release Requirements

- Privacy Policy published.
- Terms published.
- Delete account flow works.
- App Store App Privacy Details and Google Play Data Safety match Privacy Policy.
- Dependency scanning reviewed.
- Lawyer's opinion on data storage outside Azerbaijan (EU hosting, US sub-processors FCM / Sentry / Vercel) received before public R1 (Q-49).
- Masters accept Terms and Privacy Policy when the account is created; accepted versions and time are stored.
- Sign in with Apple is offered on iOS next to Google (App Store 4.8); Apple tokens are revoked on account deletion (App Store 5.1.1(v)).

## R1 Requirements (from review R1-02, Leyla, 2026-11-28)

Source: `docs/security/R1-spec-review.md`. Recommended by Leyla; adoption into specs is decided by Nigar. Until the specs are updated, these apply to every R1 task.

### Auth (updated 2026-11-29 for D-56; SMS and password rules of R1-02 no longer apply)
- Email codes: 6 digits from a CSPRNG, stored only as a hash (with pepper and challenge id), TTL 600 s, single use, max 3 wrong attempts then 600 s lock per address, 30 wrong codes per IP per hour, resend cooldown 60 s, max 5 emails per address per hour and 10 per day, max 10 code requests per IP per hour and 30 per day.
- Global daily email cap (`EMAIL_DAILY_CAP`, start value 500) with an alert at 50 % and 100 %.
- No enumeration: the code request answers the same for existing and new addresses.
- Google / Apple ID tokens are verified locally (provider JWKS, issuer, audience, expiry; Apple nonce); email must be verified by the provider; automatic linking only by verified email; one Google and one Apple account per user.
- Apple refresh tokens are stored only encrypted (AES-256-GCM, `APPLE_TOKEN_ENC_KEY`) and used only for revocation on account deletion.
- Refresh tokens: opaque 256-bit, stored as hashes, rotated on every refresh, reuse of a rotated token revokes all sessions (after a 30 s grace period for the immediately previous token) and sets `tokens_valid_after`; max 10 sessions per user.
- Access tokens issued before `tokens_valid_after` are rejected; tokens of deleted users are rejected.
- A refresh token whose session (family) started before `tokens_valid_after` is rejected (`401 INVALID_REFRESH_TOKEN`) and its family is dropped, without revoking the user's newer sessions (D-83). The start time is the family's score in `rt:user:{userId}` (ms); `tokens_valid_after` is read from the database on every refresh; the comparison is strict `<` in ms. So a failed Redis cleanup after «log out on all devices», a support revocation or an email change never leaves a working old refresh token.
- Account deletion is confirmed by a code sent by email, or (Apple users on iOS) by a fresh Sign in with Apple whose `sub` matches the linked identity.
- Email change is confirmed by a code to the **current** address and then a code to the **new** address; after the change all other sessions and devices are revoked and a notice goes to the old address. Without access to the current address — only through support with identity check (support runbook, `specs/release-1.md` §8.2).
- Every confirmed email change (in-app or by support SQL) writes a row to `email_change_log` in the same transaction: user id, time, HMAC-SHA256 (`HMAC_SECRET`) of the old and new lower-cased address, never the address itself; rows kept 90 days and deleted with the account (SUP-T7, PR #169 review).
- Account deletion is refused for 7 days after the last email change: `409 DELETE_LOCKED_RECENT_EMAIL_CHANGE` with `details.lockedUntil` on `POST /v1/me/deletion-code` and both variants of `DELETE /v1/me`, checked before a code is sent or spent (SUP-T8). Support deletes manually (runbook §6.4) only after checking the same table. Rotating `HMAC_SECRET` makes the existing rows uncomparable — rotate only together with a plan for them.
- Code verification is atomic (one Redis Lua script: lock check, comparison, attempt counter, single use, lock) — parallel requests cannot bypass the 3-attempt limit or use a code twice.
- Automatic linking of Google / Apple to an existing account by email only for trusted addresses (Gmail, Google Workspace with `hd`, iCloud / me / mac, Apple private relay); otherwise `409 EMAIL_SIGN_IN_REQUIRED`. Identities are keyed by provider `sub`, never by email. Google `azp` is checked.
- «Log out on all devices» revokes every session and device of the user (`POST /v1/auth/logout-all`).
- A refresh token replaced inside the 30 s grace is kept as `superseded`; presenting it is reuse and revokes all sessions.
- All auth limits are configuration; every 429 is counted in `auth_rate_limited_total{reason}`; the global email cap can be raised without deploy (runbook R1-06).
- Apple refresh tokens: AES-256-GCM with AAD = identity id, versioned format `v1:`, key length checked at startup.
- Mock adapters and fake tokens exist only in debug builds; no backend profile bypasses provider token verification.
- Emails are logged only masked (`a***@gmail.com`); tokens of any provider, codes and nonces are never logged.
- Email provider: SPF, DKIM, DMARC; no click/open tracking on auth emails; DPA; sending domain registered with Apple's private relay.

### Public booking
- Limits L1–L7 as in `specs/release-1.md` §6.13. Defaults (TECH-137): L4 = 30 booking attempts per IP per hour and 100 per 24 h, all masters, failed attempts included; an attempt refused by the hourly limit does not spend the daily one; L5 = 20 successful bookings per master per 24 h; L7 = 8 successful bookings per (IP, master) per 24 h. L1–L5 and L7 are configuration (`BOOKING_*`, `docs/ops/runbook.md`): a value that is not an integer ≥ 1, or L7 not lower than L5, fails startup naming the variable, never its value. L7 = 10 and L4 = 60 / 300 are allowed only while `BOOKING_CAPTCHA_ENABLED=true`; when the captcha is switched off, they must be set back to the defaults (a manual step, see the runbook).
- Public `429 BOOKING_LIMIT_REACHED` has no `details` and one generic text; the limit type goes only to logs and metrics. Public errors never reveal another person's bookings or presence in a master's book.
- Cloudflare Turnstile is implemented in R1 behind `BOOKING_CAPTCHA_ENABLED` (default `false`).
- Client IP is derived from a per-environment `TRUSTED_PROXY_HOPS`; a test on each environment proves a spoofed `X-Forwarded-For` does not change the detected IP.
- Server-side requests from the web app use a secret internal key with their own rate limit; the key never enters the client bundle.
- IP, device id and the client phone used for limits are stored only as HMAC-SHA256; IP and device hashes are nulled after 90 days.
- Client consent: required, not pre-ticked; stored with time, Privacy Policy version and locale.

### Push
- Push payload: no phone, notes, price or tokens; client name and service name only, each at most 30 visible characters + `…` (TECH-69 B-1). Android notifications use `visibility = PRIVATE`.

### Data on the device (mobile)
- Hive boxes with client or appointment data are encrypted (`HiveAesCipher`, key in `flutter_secure_storage`) and deleted on logout, session expiry and account deletion.
- Android app data backup is disabled or excludes Hive and preferences.
- Network logging only in debug builds, never `/auth/**` bodies, `Authorization`, tokens.
- API models with tokens or personal data print only their class name and `***` in `toString()`: `AuthTokensResponse`, `AuthSessionResponse`, `MeResponse`, `MasterProfile`, `ClientRef`, `Client`, `ClientPage`, `Appointment` (TECH-67). A model in a log, an exception text or `debugPrint` shows no token, email, name, phone, address or notes. A new model with such fields gets the same `toString()` and a test.

### Logs, URLs, monitoring
- Never logged: sign-in codes, any tokens (incl. Google / Apple tokens and codes), FCM tokens, notes, client names, raw IPs, `X-Device-Id`; phones only masked (`+99450***4567`); emails only masked (`a***@gmail.com`).
- Access logs do not record the query string of `/v1/clients` (search by name/phone), or search moves to a request body.
- Sentry: `sendDefaultPii=false`, request and response bodies are never sent (`max-request-body-size: never`), `beforeSend` masks the same field list as the logs, EU region if available. Sentry is connected only with a security review (PROFILE-01 review, 2026-12-02).

### Web and API headers
- Web: CSP with nonces (no `unsafe-inline` scripts), `frame-ancestors 'none'`, `Referrer-Policy: strict-origin-when-cross-origin`, `X-Content-Type-Options: nosniff`, HSTS; no third-party scripts or analytics collecting name or phone.
- API: HSTS, `nosniff`, `Cache-Control: no-store` on authenticated responses.

### Backups and deletion
- Account deletion is immediate and irreversible; slugs stay reserved.
- External database dumps are encrypted before upload, never stored as CI artifacts or printed to logs, kept in the EU for ≤ 30 days; backup retention is stated in the Privacy Policy.


## Public slug (PROFILE-02 review, Leyla, 2026-12-02)

Source: `docs/security/PROFILE-02-review.md`.

- **Brand tokens (D-78, D-79, updated 2026-12-02, TECH-15).** The slug is split at `-` into words, and each word is normalized: `0→o`, `3→e`, `4→a`, `5→s`; `1` is tried both as `i` and as `l` (in the whole slug at once). A slug is reserved if `sheasy`, `birbank`, `kapitalbank` or `birpay` is **inside one word**, or if **two or more adjacent whole words joined together are exactly the token** (the token starts at the start of a word and ends at the end of a word), or if **two or more adjacent whole words joined together are the token with one extra character at the start or at the end** (length = token + 1, starts or ends with the token; D-79, Leyla's TECH-15 review). Blocked: `official-sheasy`, `sheasyaz`, `she-asy`, `sh-e-asy`, `kapital-bank`, `bir-bank`, `bi-rp-ay`, `she4sy`, `kap1talbank`, `kapital-banka`, `akapital-bank`, `ashe-asy`, `she-asya`, `kapital-bank1`. Allowed: `lash-easy`, `lash-easy-2`, `polish-easy`, `ayshe-asya`, `sabir-payizova`, `sabir-bank`, `sabir-pay`, `kebir-bank`. Not covered by the rule (accepted risk, D-79): a token with extra letters on both sides across words (`akapital-banka`), and a slug where one `1` reads as `i` and another as `l`. The tokens are a constant in code (`SlugService.BRAND_TOKENS`) and cannot be removed by configuration. The same check applies to slugs generated from the name (`Lash Easy` → `lash-easy`).
- **Display name (TECH-17).** The master's `displayName` is shown on the public booking page, so the same brand-token rule applies to it: the name is folded with `TextFold` (AZ and RU letters to Latin), then NFKD with combining marks removed (`Shéasy`, fullwidth `Ｓｈｅａｓｙ`), split into words at every character other than `[a-z0-9]`, and checked with `SlugService.containsBrandToken` (the code the slug uses). A match → `400 VALIDATION_ERROR` `{field: displayName, code: reserved}`. Checked only when the name is set; names saved before TECH-17 are not changed. Not covered (accepted risk): look-alike letters of other scripts that `TextFold` and NFKD do not map (e.g. Cyrillic `ѕ`, Greek letters), and words such as «Support» or other banks' names without a token.
- **Reserved list is configuration with a guard.** `SLUG_RESERVED` and `SLUG_RESERVED_PREFIXES` replace the whole default list. Entries are stripped and lower-cased at startup. Startup fails if the reserved list is empty or lacks `sheasy, birbank, kapitalbank, birpay, admin, api, support`, or if the prefix list is empty. New reserved words do not apply to slugs already taken, so they are added before the slug can be claimed.
- **Slugs are never re-assigned, also in the database.** A `business_slugs` row is inserted with its `business_id`; trigger `business_slugs_guard_trg` forbids changing `slug` and allows `business_id` to change only to `NULL` (account deletion). Rows of deleted accounts stay and keep the slug taken. Pending (Low): forbid `DELETE` on `business_slugs` too.
- **Slug of a deleted account is kept** to prevent link hijacking; the Privacy Policy states this.

## Per-user request limit (TECH-09, 2026-12-22)

- Every authenticated request counts in `rl:api:{userId}`: 300 per fixed 60 s window → `429 RATE_LIMITED` without details, with `Retry-After`. Counted before endpoint limits and body validation; requests without a valid token are not counted.
- **Fail open, only this limit** (Leyla F-1): if Redis is unavailable the request is served, the metric `sheasy.ratelimit.api.fail_open` is incremented and a warning is logged (no user id or token). Every other limiter stays fail closed (`500`).
- Large list export signal (TECH-44): items of `GET /v1/clients`, `/v1/clients/{id}/appointments`, `/v1/appointments` summed per user in `rl:export:{userId}` (60 min fixed window); at 10 000 one `WARN list_export_large` (user id only) and metric `sheasy.list.export.large`. Not a limit; Redis errors skip the count.
- Future appointments cap (TECH-44, Leyla PROFILE-05 F-1): 2000 `scheduled` with `startsAt > now` per master → manual `422 APPOINTMENT_LIMIT`, online `429 BOOKING_LIMIT_REACHED` (limit `future`).
- Follow-ups (not done):
  - runbook for renaming or hiding a master by hand after an impersonation complaint (TECH-17 F-4);
  - one-off check of existing `display_name` values against the brand rule before the beta (TECH-17 F-4);
  - confusable letters across scripts (ICU `SpoofChecker`) for display names, after R1 (TECH-17 F-4).

## Days off and schedule conflicts (PROFILE-05 review, Leyla, 2026-12-02)

Source: `docs/security/PROFILE-05-review.md`.

- **Day-off `label` is private free text** of the master: visible only to the owner, masked in logs (`label` in the field list), never in `domain_events` properties, never in public responses.
- **Lists built from all rows of a period are not held in memory.** An endpoint that scans many rows to return a few (e.g. `GET /v1/me/schedule-conflicts`, up to a year of appointments) reads only the needed columns and streams rows, keeping the count and the returned page only.
- **Date parameters are bounded before date arithmetic**, so extreme ISO dates (`+999999999-12-31`) give `400`, not `500`.
- **BOOKING-02:** creating an online booking takes the per-business lock (`SELECT … FROM businesses WHERE id = ? FOR UPDATE`) before checking the slot and calls `effectiveIntervals` after the lock in the same transaction. Test: a day off and a booking for the same date in parallel never leave a booking that the slot check would reject without it showing as a conflict.
- **BOOKING-01:** public responses (`PublicMaster`, `PublicSlotsResponse`) never expose day-off dates, labels or why a date has no slots; a day off looks like any non-working day. Schema test.
- **UI-31:** conflict items carry client name and phone; if cached on the device, only in the encrypted Hive box, cleared on logout. Labels and phones never in network logs or analytics.

## Public booking endpoints (BOOKING-01 review, Leyla, 2026-12-02)

Source: `docs/security/BOOKING-01-review.md`.

- Every response under `/v1/public/masters/**` (profile, slots, booking, errors) is `no-store` (TECH-65, test): a deleted or blocked page and an address the master has hidden must not live on in a shared cache. The only public response with `Cache-Control: public` is `GET /v1/public/legal` (document versions, no personal data); `404` and `429` on `/v1/public/**` never carry it.
- IP-based limits aggregate IPv6 to the `/64` prefix; IPv4-mapped IPv6 counts as IPv4 (test).
- `WEB_INTERNAL_KEY` is at least 32 bytes in `stg`/`prod` (startup fails otherwise), compared in constant time, never logged; it only selects the shared SSR bucket. Its rotation is described in the R1-06 runbook.
- Web SSR (UI-10) must not let one visitor exhaust the shared SSR bucket: validate the slug format before calling the backend, apply its own per-client-IP limit (TECH-63, before public launch) and show a page for `429`. Every `fetch` of a master profile, slots or a booking uses `cache: 'no-store'`, `404` included (TECH-62): a cached copy would outlive a deleted or blocked page or a hidden address.

## Online booking creation (BOOKING-02 review, Leyla, 2026-12-02)

Source: `docs/security/BOOKING-02-review.md`.

- Once the booking transaction has committed, a later failure (event listener, storing the idempotent response in Redis) never changes the `201`; it is logged without key, body or PII.
- L2/L3 are counted under the per-master lock; parallel bookings of one phone or device at different masters may exceed them by the number of masters booked in parallel. Accepted: L4, L5 and L7 still apply.
- Redis keys of the flow hold no raw PII in the key: `idem:booking:{uuid}` (value holds the 201 body with client name and master phone, TTL ≤ 24 h, never logged), `rl:public:post:{ipHash}:h|d`, `booking:l5:alert:{businessId}` (TTL 24 h).
- `HMAC_SECRET` is 32 random bytes (64 hex), kept only in the secret store and never next to database backups (phone hashes are brute-forceable with the secret). Rotation resets the hash-based limit windows for ≤ 24 h; the procedure is in the R1-06 runbook.
- `TURNSTILE_SECRET_KEY` comes only from env and is required only when `BOOKING_CAPTCHA_ENABLED=true` (startup fails otherwise).
- The daily job that nulls `online_bookings.ip_hash` and `device_hash` after 90 days must exist before beta.

## Push devices (NOTIFY-01 review, Leyla, 2026-12-02)

Source: `docs/security/NOTIFY-01-review.md`.

- Revoking all sessions of a user (refresh-token reuse, logout-all AUTH-04, email change AUTH-03) also deletes all of the user's `devices` rows. Devices are not bound to sessions, so a device registered during a stolen session would otherwise keep receiving push.
- Reassigning an FCM token to another user (NOTIFY-01 rule 2) is counted in the metric `device_reassigned_total` and logged without the token.
- Tapping a push opens only an in-app appointment screen, and only for an appointment of the current user; the push payload carries no URL.

## Push sending (NOTIFY-02 review, Leyla, 2026-12-02)

Source: `docs/security/NOTIFY-02-review.md`. F-1 and F-3 are implemented in `apps/backend` (`FcmPushSender`, `PushSenderConfig`) and covered by tests (`BookingPushTest`, `PushSenderConfigTest`); F-2 is done by devops in R1-06.

- **Device removal only on a token error (F-1).** A device row is deleted only when FCM answers `UNREGISTERED`, or `INVALID_ARGUMENT` with a `google.rpc.BadRequest` detail whose `fieldViolations[].field` is `message.token`. Any other `INVALID_ARGUMENT` or 400 (for example, a bug in our payload) ends with `push_failed` and keeps the device: a payload bug must never unregister every master.
- **FCM service account key `FCM_CREDENTIALS` (F-2, devops, R1-06).**
  - A separate Firebase/GCP project and key for each of dev, stg and prod; a key of one environment does not work in another.
  - A dedicated service account for the backend, not the auto-created `firebase-adminsdk-…` account. Role: `roles/firebasecloudmessaging.admin` (Firebase Cloud Messaging API Admin) on the project, or a custom role with only `cloudmessaging.messages.create`. No Editor, Owner or Firebase Admin.
  - The value lives only in the hosting/CI secret store (masked): never in the repository, a Docker image, build args or CI logs. Developers do not hold the prod key; dev uses the stub or the dev key.
  - Rotation: immediately on a suspected leak or when a person with access leaves; planned every 90 days. Order: create the new key → update the secret → restart the backend (the key is read only at startup) → confirm `push_sent` → delete the old key in IAM. No unused keys are kept on the service account.
  - An alert on a spike of `push_failed`; `code=OAUTH_FAILED` means the key was refused (revoked or rotated), not that Google is unreachable.
- **Push endpoints are pinned in stg/prod (F-3).** In `stg` and `prod` startup fails unless the bound property `sheasy.push.fcm-credentials` is non-blank (no override can bring the stub back), `sheasy.push.token-url` is `https://oauth2.googleapis.com/…` and `sheasy.push.fcm-url` is `https://fcm.googleapis.com`, with no other port and no user info. The token endpoint is never taken from the key's `token_uri`; redirects are not followed.

## Logs (backend, agreed in AUTH-00 reviews, 2026-11-29)

Source: `docs/security/AUTH-00-code-review.md` (Leyla), `docs/qa/AUTH-00-qa.md` (Idrak). Implemented in `apps/backend` (`logback-spring.xml`, `application.yml`) and covered by tests.

- **Tenant isolation in the schema (APPT-01 review, 2026-12-02).** Every foreign key between business-owned tables is composite `(business_id, <ref>_id) → <table> (business_id, id)`, so the database itself refuses a row that links two businesses. `ON DELETE SET NULL` on such a key names the nullable column only (`SET NULL (service_id)`), never `business_id`. Each such key has a test in `SchemaMigrationTest`.
- **Database errors.** The Hibernate logger `org.hibernate.engine.jdbc.spi.SqlExceptionHelper` is off, and the PostgreSQL driver runs with `logServerErrorDetail=false`. Exception messages then do not carry `Failing row contains (…)` / `Key (…)=(…)`, which hold names, notes and phones. Unhandled exceptions are logged only as exception classes and stack frames with a `traceId`, never with messages (`SafeThrowable`). Test: `DatabaseErrorLoggingTest`.
- **PostgreSQL server log (CLIENT-01 review, 2026-12-02).** The database server must not write row values or query parameters to its own log, because unique and CHECK violations put names, phones and emails into `DETAIL`. In `stg` and `prod`: `log_error_verbosity = terse`, `log_parameter_max_length = 0`, `log_parameter_max_length_on_error = 0`, `log_statement` is `none` or `ddl`; if `auto_explain` or `pgaudit` is enabled, they log no parameters. The JDBC driver keeps the extended protocol (no `preferQueryMode=simple`), so statement text holds only `$n` placeholders. The settings are checked on `stg` after each change of database configuration or hosting: a forced unique violation leaves no phone or email in the server log. Server logs are kept ≤ 30 days and readable only by devops.
- **Redis.** Command and connect timeout is 2 s. The rate limiter is fail-closed: when Redis is down or hung, a rate-limited request ends with `500 INTERNAL_ERROR` (ErrorResponse, no details) within the timeout. Routes that do not use Redis keep working. Test: `RedisUnavailableTest`.
Updated 2026-11-29 for PROFILE-06 (email instead of the master's phone): Leyla's code review of PROFILE-06 (PR #27).

- **Phone masking safety net.** In every logged string value, AZ phone numbers are masked to the prefix and the last 4 digits: `+99450***4567`, `99450***4567`, `050***4567`. Digit runs inside identifiers (UUIDs, trace ids, hex) are not touched. Numbers with spaces or dashes (`050 123 45 67`) are **not** covered, so code must log phones only through `PiiMasker`. Tests: `PiiLoggingTest`.
- **Email masking (PROFILE-06 review, 2026-11-29).** Code logs an address only through `PiiMasker.maskEmail` → `a***@gmail.com` (first character of the local part + `***` + `@` + domain; a value that is not an address → `***`). As a safety net the JSON encoder masks addresses in every logged string value the same way. The safety net must also cover local parts that start with `.`, `_`, `%`, `+` or `-` (they pass the `Email` pattern). It does **not** cover URL-encoded (`%40`) or obfuscated addresses (`a @ b.az`), so explicit masking in code stays mandatory. Tests: `PiiMaskerTest`, `PiiLoggingTest`.
- **Masking regexes are safe on hostile input.** Every `valueMask` regex runs on attacker-controlled strings (the access log records the request path of anonymous requests). A regex must not contain a repeated group (`(…)*`, `(…)+`): `java.util.regex` matches such groups recursively and throws `StackOverflowError` on a few kilobytes of input. Each `valueMask` has a test with an 8 KB+ adversarial value (for email: `a@` + `a.` × 4000 + `1`) logged on a thread with a 256 KB stack: the log line is written and masked.
- **Sensitive field names** are always logged as `***`, both in their JSON field and inside the formatted message (`kv("clientName", …)` in a `{}` placeholder): password, newPassword, code, otp, accessToken, refreshToken, verificationToken, fcmToken, captchaToken, idToken, identityToken, authorizationCode, rawNonce, appleRefreshToken, appleRefreshTokenEnc, apple_refresh_token_enc, notes, label, name, clientName, clientPhone, phone, phoneNumber, contactPhone, displayName, email, newEmail, query, Authorization, X-Internal-Key, X-Device-Id, deviceId, Idempotency-Key, X-Forwarded-For, CF-Connecting-IP, ip. The list lives in `logback-spring.xml` and `MaskingMessageJsonProvider` and must be kept in sync (test: `LogbackConfigurationTest`). A new request or response field that carries a token, a code, a nonce, an email, a phone or a name is added to the list in the same task.
- **Email provider stub.** `EMAIL_PROVIDER=stub` is forbidden in `prod` (startup fails, D-66). In `stg` it is allowed only while `stg` holds synthetic data; the stub never logs or returns a code or the full address, and no endpoint or profile in production code reads the stub's messages. The provider value is matched exactly (`stub`); an unknown value fails startup (AUTH-01).
- **Local mailbox (D-72).** Profile `mailpit` sends every email to Mailpit at the fixed loopback URL `http://127.0.0.1:8025`; it is allowed only together with `dev` (any other profile fails startup in `RequiredConfigGuard`). It adds no endpoint and logs nothing about the message. Docs: `docs/infra/local-mailbox.md`.
- **Free-text display (CLIENT-01 review).** Client notes and other free text are rendered on web and mobile only as plain text: no `dangerouslySetInnerHTML`, Markdown or MDX. A future CSV export guards every text cell (names, notes, phones, addresses, service names) against formula injection: if the cell starts with a tab (U+0009), CR (U+000D) or LF (U+000A), or if its first character after leading whitespace and invisible characters is `=`, `+`, `-`, `@` or a full-width form (`＝`, `＋`, `－`, `＠`), it is written with a leading `'`. Every text cell is wrapped in double quotes and inner `"` are doubled, so a separator or a line break in the text cannot start a new cell. Amounts are written as numbers from the database, not as user text. An XLSX export writes such cells with the string type instead of the `'` prefix.
- **Names and notes cannot be detected automatically.** The master's `displayName`, client names and notes are never logged. Masking of names works only by JSON key: the master's `displayName` and client names must never be put into the text of a log message or of an exception message (PROFILE-01 review, 2026-11-30). Records, DTOs and classes that carry a name, a phone or an email override `toString()` to `Type[***]` (or keep `Object.toString()`); Lombok `@Data` / `@ToString` on them is forbidden; a unit test with a marker value checks `toString()`. Every task that handles the master's name, client names or notes (PROFILE, CLIENTS, APPOINTMENTS, BOOKING, …) includes a log-capture test with a name marker in its acceptance criteria.
- **Auth implementation (AUTH-01 code review, Leyla, 2026-11-29; source `docs/security/` AUTH-01 review).**
  - Code verification runs only in the Redis Lua script of `CodeChallengeStore` for every purpose; no Java path reads `attempts` and writes it back. `restore` after `LEGAL_VERSION_MISMATCH` re-creates a challenge that was already deleted (create-if-absent), it is not a read-modify-write of a live challenge.
  - The code hash is compared with `==` inside Lua. This is accepted instead of a constant-time comparison: the compared value is SHA-256 over a secret pepper, so timing reveals nothing usable, and the 3-attempt limit applies.
  - Auth Lua scripts touch keys derived inside the script (lock, child token, user family set). Redis must run standalone (not Cluster mode), or the keys get a common hash tag before switching to Cluster.
  - Send limits that are checked before the email and recorded after it (resend cooldown, per-address limits, global cap) must not be bypassable by parallel requests: the resend cooldown is claimed atomically before sending and released on a send error.
  - The production email adapter accepts only an `https` URL in `stg`/`prod` (the API key travels in the `Authorization` header).
  - The mobile app runs one refresh at a time (single-flight). Presenting a `superseded` refresh token signs the user out on every device, so two parallel refreshes from the same app must not happen.
- **No framework default credentials.** Spring Boot's in-memory user is disabled, so no "generated security password" is logged in any profile. Test: `DeployedProfileStartupTest`.

## Accepted risks (22.12.2026)

- **Email-change challenge after account deletion (TECH-28).** Deleting an account does not delete a live email-change challenge (`otp:ch:{id}`). It is keyed by the email hash, not the user. Accepted: TTL 600 s, the address inside is encrypted, `/v1/me/email/*` need a Bearer of an existing user (`JwtAuthenticationFilter` checks the user exists), and `confirm` also needs a live refresh token. Leyla, Rufat; revisit if a user index for challenges appears.
- **Unbounded `conflicts()` (TECH-49).** Overlap check and public `busy()` load all overlapping rows; only the master can inflate them (allowOverlap, past rows). Low; fix after beta (LIMIT 20 + `maxItems`, `range_agg`).
