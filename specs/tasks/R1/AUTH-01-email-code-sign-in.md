## 🎫 TASK: [AUTH-01] Implement sign-in by email code, account creation, sessions, refresh and logout

Owner: **Rufat** (senior) · Complexity: **M** · Security review: **Leyla** (required) · Created 2026-11-29 (D-56; replaces the archived SMS AUTH-01 and the session part of the archived AUTH-02)

### Context
Masters get into Sheasy without a password (D-56): one flow for sign-up and sign-in — a 6-digit code goes to the email, the correct code signs in an existing user or creates the account (user + business + owner membership, D-59). This task also owns the session machinery (access/refresh tokens, rotation, logout) used by Google/Apple sign-in (AUTH-02). Until this is merged no other R1 endpoint can be called with a real user.

### Scope
- `GET /v1/public/legal`, `POST /v1/auth/email/start`, `POST /v1/auth/email/verify`, `POST /v1/auth/refresh`, `POST /v1/auth/logout`.
- `EmailSender` abstraction: `stub` (dev/test) + one production adapter selected by `EMAIL_PROVIDER` (provider chosen by Qabil in R1-06; until then only `stub` exists and the adapter is added in a follow-up PR by Rufat with Qabil's choice).
- `EmailCodeService` (challenges, limits, verification) reused by AUTH-03 (purpose `email_change`) and PROFILE-04 (purpose `account_deletion`).
- `AccountCreationService` (user + business + owner membership + random slug + events) reused by AUTH-02.
- `SessionService` (issue, rotate, revoke) reused by AUTH-02 and PROFILE-04.
- Redis keys per `specs/data-models.md` §14.

### Flow
1. `GET /v1/public/legal` → `200 {termsVersion, privacyPolicyVersion}`.
2. `POST /v1/auth/email/start {email, locale}` → normalize → limits → generate code → store hash → send email → `202 {challengeId, expiresInSeconds: 600, resendAvailableInSeconds: 60}`.
3. `POST /v1/auth/email/verify {challengeId, code, locale, acceptedTermsVersion, acceptedPrivacyPolicyVersion}` → compare → existing user: session; new: legal check → create account → session → `200 AuthSessionResponse {…, isNewUser}`.
4. `POST /v1/auth/refresh {refreshToken}` → rotate → `200 AuthTokensResponse`.
5. `POST /v1/auth/logout {refreshToken, deviceId?}` (Bearer) → `204`.

### Business Rules
1. Email normalization: trim, lower-case; ASCII only; ≤ 254 chars; must match `^[a-z0-9._%+-]{1,64}@[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,}$` → else `400 VALIDATION_ERROR` (`details.fields[0].field = email`). No Gmail dot or `+tag` folding.
2. `start` answers `202` for every valid address, whether a user exists or not; the response body and timing do not depend on it (no enumeration).
3. Code: 6 digits from `SecureRandom`, leading zeros allowed; stored as SHA-256(code + `OTP_PEPPER` + challengeId) in `otp:ch:{challengeId}` with `{emailHash, purpose: sign_in, codeHash, attempts: 0}`, TTL **600 s** (⚠️ Assumption Q-68 a).
4. Resend cooldown **60 s** per address + purpose → `429 OTP_RESEND_TOO_EARLY` with `Retry-After` = remaining seconds. A new challenge invalidates the previous one of the same address + purpose.
5. Per address (all purposes): **5** emails per rolling 60 min and **10** per rolling 24 h → `429 OTP_SEND_LIMIT` with `Retry-After`.
6. Per IP (all purposes): **10** requests per rolling 60 min and **30** per rolling 24 h → `429 RATE_LIMITED`; every request counts, including rejected ones.
7. Global daily cap: counter `otp:mail:global:{yyyy-MM-dd}` (local date Asia/Baku, TTL 48 h), incremented only after the provider accepted the email. If the counter ≥ `EMAIL_DAILY_CAP` (default **500**) before sending → `429 RATE_LIMITED`, `Retry-After` = seconds until the next local midnight (≥ 1); no email; no challenge created.
8. Alerts: when the counter first reaches `ceil(EMAIL_DAILY_CAP × 0.5)` on a day → log `WARN email_daily_cap level=50`; when it reaches `EMAIL_DAILY_CAP` → `ERROR email_daily_cap level=100`; each at most once per local day (flags `otp:mail:global:alert:{date}:{level}`).
9. Email: `EmailSender.send(EmailMessage{to, subject, textBody, htmlBody, tag="sign_in"})`, texts `email_code_subject` / `email_code_body` (release-1 §9) by request `locale`; from `EMAIL_FROM`; the code only in the body. Timeout 5 s, no retry. Provider error or timeout → `503 EMAIL_SEND_FAILED`, the challenge is deleted, counters of rules 5 and 7 are not incremented (rule 6 is).
10. Verify: challenge unknown / expired / used → `400 OTP_EXPIRED`. Wrong code → `400 OTP_INVALID` with `details.attemptsLeft` (2, 1). 3rd wrong code → challenge deleted, lock `otp:lock:sign_in:{emailHash}` 600 s → `429 OTP_ATTEMPTS_EXCEEDED`, `Retry-After: 600`. While locked: `start` and `verify` for this address → `429 OTP_ATTEMPTS_EXCEEDED`. **30** wrong codes per IP per rolling 60 min → `429 RATE_LIMITED`. Constant-time hash comparison.
11. Correct code → challenge deleted (single use) → user with `users.email` = challenge email:
    - exists → `last_login_at = now()`; accepted versions ignored; `isNewUser = false`;
    - not exists → `acceptedTermsVersion = TERMS_VERSION` and `acceptedPrivacyPolicyVersion = PRIVACY_POLICY_VERSION`, else `400 LEGAL_VERSION_MISMATCH` with `details.termsVersion`, `details.privacyPolicyVersion` (current) — in this case the challenge is **restored** (same id, same code, same attempts, remaining TTL) so the master can repeat; then `AccountCreationService.create(email, locale, versions, method=email)` → `isNewUser = true`.
12. `AccountCreationService` (one transaction, release-1 §6.18 rule 2): `users` (`email`, `email_verified_at = now()`, `email_is_private_relay = email ends with @privaterelay.appleid.com`, `locale`, `status='active'`, `tokens_valid_after = now()`, `terms_accepted_at = now()`, versions, `last_login_at = now()`) → `businesses` (`timezone='Asia/Baku'`, `booking_enabled=true`, `buffer_minutes=0`, `sectors='{}'`, `display_name=NULL`, `contact_phone=NULL`, `subscription_tier='free'`, slug `usta-` + 6 chars `[a-z0-9]` unique in `business_slugs`, `source='random'`) → `business_members (role='owner')` → `domain_events` `account.created {method}`. Unique violation on `users.email` (parallel sign-up) → re-read and sign in the existing user.
13. Every successful sign-in writes `domain_events` `user.signed_in {method: email, isNewUser}` in the same transaction as the user update/creation.
14. Access token: JWT RS256, TTL 900 s, claims `sub`, `iat`, `exp`, `jti`; header `kid`; no email in claims.
15. Refresh token: 32 random bytes base64url; Redis `rt:{sha256}` TTL 30 days (`refreshExpiresInSeconds = 2592000`); rotated on every refresh (the new token gets a new 30-day TTL). Rotated token presented **within 30 s** of `rotatedAt` → the child token is revoked and a new pair is issued for the same family (⚠️ Q-60 a); later than 30 s → revoke all sessions of the user, set `users.tokens_valid_after = now()` → `401 INVALID_REFRESH_TOKEN`. Unknown / expired → `401 INVALID_REFRESH_TOKEN`.
16. Max 10 sessions (families) per user (`rt:user:{userId}`); the 11th sign-in revokes the oldest.
17. Logout: revokes the given refresh token if it belongs to the caller; if `deviceId` belongs to the caller, deletes the device; idempotent `204`.
18. `GET /v1/public/legal`: values from config; `Cache-Control: public, max-age=300`; rate limit L6 (120 / min / IP).
19. Metric `auth_code_request_total{purpose, result}`, `result ∈ {sent, rejected, send_failed}`.
20. Logs: never the code, tokens or the raw email; emails only masked `a***@gmail.com`.

### ✅ Acceptance Criteria
**Validation**
- [ ] When `email` = `aynur@`, `aynur@gmail`, `ayn ur@gmail.com`, `aynur@gmaıl.com` (non-ASCII) or a 255-char address, then `400 VALIDATION_ERROR` with `details.fields[0].field = email`.
- [ ] When `email` = `  Aynur@Gmail.COM `, then `202` and the challenge is bound to `aynur@gmail.com` (a later verify creates/uses `users.email = aynur@gmail.com`).
- [ ] When `locale` = `tr`, then `400 VALIDATION_ERROR`.
- [ ] When `code` = `12a456` or 5 digits, then `400 VALIDATION_ERROR`.
- [ ] When `acceptedTermsVersion` is missing in verify, then `400 VALIDATION_ERROR` (also for an existing user).

**Core Logic**
- [ ] When an address without an account requests a code, then `202` with `expiresInSeconds = 600`, `resendAvailableInSeconds = 60`, and the stub sender holds exactly one message to that address whose body contains a 6-digit code and whose subject does not.
- [ ] When an address with an account requests a code, then the response has the same status, same field set and the stub sender also holds exactly one message (no enumeration).
- [ ] When the correct code is verified for a new address with current versions, then `200`, `isNewUser = true`; `GET /v1/me` returns `email`, `profile.slug` matching `^usta-[a-z0-9]{6}$`, `profile.contactPhone = null`, `bookingEnabled = true`, `bufferMinutes = 0`, `timezone = Asia/Baku`, `subscriptionTier = free`, `signInMethods = ["email"]`; DB has 1 `users`, 1 `businesses`, 1 `business_members` row with `role = owner`, `terms_accepted_at` ≈ now and both versions equal config.
- [ ] When the correct code is verified for an existing address, then `200`, `isNewUser = false`, no new rows in `users` / `businesses`, `last_login_at` updated.
- [ ] When a new account is created, then `domain_events` has `account.created {method: "email"}` and `user.signed_in {method: "email", isNewUser: true}` for that business, and `properties` contain no email.
- [ ] When the same challenge is verified a second time with the correct code, then `400 OTP_EXPIRED`.
- [ ] When the code is verified after 600 s, then `400 OTP_EXPIRED`.
- [ ] When a second code is requested 61 s after the first, then the first code → `400 OTP_EXPIRED` and the second works.
- [ ] When verify for a new address has `acceptedTermsVersion` ≠ `TERMS_VERSION`, then `400 LEGAL_VERSION_MISMATCH` with current `details.termsVersion`; repeating with the same `challengeId`, the same code and the correct versions → `200` `isNewUser = true`.
- [ ] When verify for an existing address has outdated versions, then `200` (versions ignored).
- [ ] When sign-in succeeds, then `expiresInSeconds = 900`, `refreshExpiresInSeconds = 2592000`; the JWT header has `alg = RS256` and `kid`; the payload has no email.
- [ ] When refresh is called, then a new pair is returned and the old refresh token presented 31 s later → `401 INVALID_REFRESH_TOKEN`, all sessions of the user revoked, and the access token issued before → `401 UNAUTHORIZED` on the next call (`tokens_valid_after`).
- [ ] When the old refresh token is presented again 5 s after rotation, then `200` with a new pair, the pair from the first rotation → `401 INVALID_REFRESH_TOKEN`, other sessions stay valid.
- [ ] When an 11th sign-in happens, then the refresh token of the 1st session → `401 INVALID_REFRESH_TOKEN`.
- [ ] When logout is called with `deviceId`, then that refresh token → `401 INVALID_REFRESH_TOKEN` and the device row is deleted.
- [ ] When two verifies for the same new address run in parallel (two challenges are impossible — use a test hook that creates the user between code check and insert), then exactly one `users` row exists and both calls return `200`.
- [ ] `GET /v1/public/legal` returns both config versions and `Cache-Control: public, max-age=300`.

**Error Handling**
- [ ] When a code is requested again within 60 s, then `429 OTP_RESEND_TOO_EARLY` with `Retry-After` ≤ 60.
- [ ] When a 6th email is requested for one address within 60 min (cooldowns waited), then `429 OTP_SEND_LIMIT`; an 11th within 24 h → `429 OTP_SEND_LIMIT`.
- [ ] When an 11th request comes from one IP within 60 min (different addresses), then `429 RATE_LIMITED`; the 31st within 24 h → `429 RATE_LIMITED`.
- [ ] When wrong codes are sent: 1st → `400 OTP_INVALID` `attemptsLeft=2`; 2nd → `attemptsLeft=1`; 3rd → `429 OTP_ATTEMPTS_EXCEEDED` `Retry-After: 600`; then `start` for the same address → `429 OTP_ATTEMPTS_EXCEEDED`.
- [ ] When 30 wrong codes come from one IP within 60 min (different challenges), then the 31st verify → `429 RATE_LIMITED`.
- [ ] When the stub sender is configured to fail, then `503 EMAIL_SEND_FAILED`, verify with that `challengeId` → `400 OTP_EXPIRED`, and neither the per-address nor the global counter increased.
- [ ] With `EMAIL_DAILY_CAP=4` and 4 emails already sent today (different addresses and IPs), the 5th request → `429 RATE_LIMITED` with `Retry-After` = seconds to local midnight, and the stub sender receives nothing.
- [ ] With `EMAIL_DAILY_CAP=4`, sending the 2nd email of the day logs exactly one `email_daily_cap level=50`, the 4th exactly one `level=100`; further requests that day log no new alert.
- [ ] When logout is called without Bearer, then `401 UNAUTHORIZED`.
- [ ] When refresh is called with an unknown token, then `401 INVALID_REFRESH_TOKEN`.

**Security**
- [ ] The code is present in no log line, Redis value or API response (log-capture + Redis scan test); the raw email is present in no log line and no Redis key or value (only `a***@gmail.com` in logs, HMAC in keys).
- [ ] Refresh tokens are stored only as SHA-256 hashes.
- [ ] `start` for an existing and a non-existing address: response bodies differ only in `challengeId`; median latency differs by < 50 ms over 50 calls each (stub sender).
- [ ] `domain_events.properties` of both events contain only the catalog keys (`data-models.md` §13).

**API Contract**
- [ ] Responses validate against `LegalVersions`, `OtpChallengeResponse`, `AuthSessionResponse`, `AuthTokensResponse`, `ErrorResponse`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| GET | /v1/public/legal | No |
| POST | /v1/auth/email/start | No |
| POST | /v1/auth/email/verify | No |
| POST | /v1/auth/refresh | No (refreshToken) |
| POST | /v1/auth/logout | Yes |

### 📎 Dependencies
- PROFILE-06 (schema: `users.email`, `businesses`, `business_members`, `domain_events`; `tokens_valid_after`; `EMAIL_*` config).
- Email provider choice and account (Qabil, R1-06) for staging/prod only; dev and CI use `stub`. Sending real emails to people outside the team needs Tural's consent (CLAUDE.md, external obligations).
- Legal document versions (Q-56): dev uses config value `2026-12-01`.

### 🚫 Out of Scope
- Google and Apple sign-in, account linking (AUTH-02).
- Change of email (AUTH-03); account deletion (PROFILE-04).
- Passwords, SMS, phone verification (D-56).
- Magic links (sign-in by tapping a link in the email); email autofill formats; delivery webhooks / bounce handling.
- Alert delivery channel (R1-06).
