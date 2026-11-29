## 🎫 TASK: [AUTH-02] Implement registration, login, refresh rotation and logout

Owner: **Rufat** (senior) · Complexity: **M** · Security review: **Leyla** (required) · Updated 2026-11-29 (D-48)

### Context
After the OTP step the master sets a password (D-22, hardened by D-48), accepts the Terms of Use and Privacy Policy (D-48), and gets a session. Returning masters log in by phone + password. Sessions must be revocable.

### Scope
`POST /v1/auth/register`, `POST /v1/auth/login`, `POST /v1/auth/refresh`, `POST /v1/auth/logout`. Creation of `users` (with legal acceptance) + `master_profiles` + initial `master_slugs` row. Shared `PasswordPolicy` (NFC, common list, phone digits) used also by AUTH-03 and PROFILE-04.

### Flow
1. `register {verificationToken, password, locale, acceptedTermsVersion, acceptedPrivacyPolicyVersion}` → consume token (purpose `registration`) → create user, profile, slug `usta-xxxxxx` → issue tokens → `201`.
2. `login {phoneNumber, password}` → `200` tokens.
3. `refresh {refreshToken}` → rotate → `200` tokens.
4. `logout {refreshToken, deviceId?}` (Bearer) → `204`.

### Business Rules
1. Password (release-1 §6.3): normalize with `java.text.Normalizer.normalize(pw, Normalizer.Form.NFC)` first; then check in order and return the first failure as `400 PASSWORD_POLICY_VIOLATION` with `details.reason`: < 8 chars `too_short`; > 64 chars `too_long`; > 72 bytes UTF-8 `too_many_bytes`; no `\p{L}` `missing_letter`; no `0–9` `missing_digit`; in the common list (lower-cased compare) `common`; contains the 9 digits after `+994` of the account phone `contains_phone`.
2. Common list: classpath resource `security/common-passwords.txt`, UTF-8, one per line, ≤ 1 000 entries, loaded once at startup into a set; must contain the minimum entries of release-1 §6.3 rule 3. No network call.
3. bcrypt cost 12 over the NFC-normalized password. Login and every password check (PROFILE-04) also normalize to NFC before `bcrypt.matches`; the policy (rule 1) is not applied on login.
4. Legal (D-48): `acceptedTermsVersion` = config `TERMS_VERSION` and `acceptedPrivacyPolicyVersion` = config `PRIVACY_POLICY_VERSION`; else `400 LEGAL_VERSION_MISMATCH` with `details.termsVersion`, `details.privacyPolicyVersion` (current values); the `verificationToken` is not consumed. On success store `terms_accepted_at = now()`, `terms_version`, `privacy_policy_version`.
5. `verificationToken` invalid / expired / used / purpose ≠ `registration` → `401 VERIFICATION_TOKEN_INVALID`. Token is consumed only on success.
6. If the phone got registered meanwhile → `409 PHONE_ALREADY_REGISTERED`.
7. On register create: `users` (`locale` from request, `subscription_tier='free'`, `status='active'`), `master_profiles` (`timezone='Asia/Baku'`, `booking_enabled=true`, `buffer_minutes=0`, `sectors='{}'`, `display_name=NULL`), slug `usta-` + 6 chars `[a-z0-9]` unique in `master_slugs` (`source='random'`), all in one transaction.
8. Access token: JWT RS256, TTL 900 s, claims `sub`, `iat`, `exp`, `jti`; header `kid`.
9. Refresh token: 32 random bytes base64url; Redis hash key TTL 30 days (`refreshExpiresInSeconds = 2592000`); rotation on every refresh; old token marked rotated with `rotatedAt` and the hash of the child token. Presenting a rotated token **within 30 s** of `rotatedAt` → the child token is revoked and a new pair is issued for the same family (network-retry grace, ⚠️ Assumption Q-60 a); later than 30 s → revoke all sessions of the user → `401 INVALID_REFRESH_TOKEN`.
10. Max 10 sessions per user; 11th login revokes the oldest.
11. Login: unknown phone or wrong password → `401 INVALID_CREDENTIALS` (bcrypt is evaluated against a dummy hash for unknown phones to equalize timing).
12. 5 failed logins per phone in rolling 15 min → `429 LOGIN_LOCKED` for 15 min (`Retry-After`), even with the correct password (password reset removes the lock, AUTH-03). 20 failed per IP in 15 min → `429 RATE_LIMITED` (D-48).
13. Successful login resets the per-phone counter and sets `last_login_at`.
14. Logout: revokes the given refresh token if it belongs to the caller; if `deviceId` belongs to the caller, deletes the device; idempotent `204`.

### ✅ Acceptance Criteria
**Validation**
- [ ] When `password` = `abcdefgh`, then `400 PASSWORD_POLICY_VIOLATION` `reason=missing_digit`; `12345678` → `missing_letter`; 7 chars → `too_short`; 65 chars → `too_long`.
- [ ] When `password` = `Şəkər123` (Unicode letters + digits, 8 chars), then `201`.
- [ ] When `password` is 40 × `ə` + `1` (41 chars, 81 bytes), then `reason=too_many_bytes`.
- [ ] When `password` = `Qwerty123` or `sheasy123`, then `reason=common`.
- [ ] When the phone is `+994501234567` and `password` = `a501234567`, then `reason=contains_phone`.
- [ ] When `acceptedTermsVersion` differs from `TERMS_VERSION`, then `400 LEGAL_VERSION_MISMATCH` with current `details.termsVersion`, and the same `verificationToken` still works with the correct version.
- [ ] When either `accepted*Version` field is missing, then `400 VALIDATION_ERROR`.
- [ ] When `locale` = `tr`, then `400 VALIDATION_ERROR`.

**Core Logic**
- [ ] When register succeeds, then `201` `AuthTokensResponse`, `GET /v1/me` returns `profile.slug` matching `^usta-[a-z0-9]{6}$`, `bookingEnabled=true`, `bufferMinutes=0`, `timezone=Asia/Baku`, `subscriptionTier=free`; DB row has `terms_accepted_at` ≈ now and both versions equal config.
- [ ] When registering with password `Ə` written as NFD (`E` + combining mark) + `bc12345` and logging in with the NFC form, then login `200` (and vice versa).
- [ ] When the same `verificationToken` is used twice, then second call → `401 VERIFICATION_TOKEN_INVALID`.
- [ ] When a `password_reset` token is used for register, then `401 VERIFICATION_TOKEN_INVALID`.
- [ ] When login is correct, then `200`, `expiresInSeconds = 900`, `refreshExpiresInSeconds = 2592000`.
- [ ] When refresh is called and the old refresh token is presented again 31 s later, then `401 INVALID_REFRESH_TOKEN` and all sessions of the user are revoked.
- [ ] When the old refresh token is presented again 5 s after rotation, then `200` with a new pair, the pair from the first rotation → `401 INVALID_REFRESH_TOKEN`, and other sessions of the user stay valid.
- [ ] When an 11th login happens, then the refresh token of the 1st session → `401 INVALID_REFRESH_TOKEN`.
- [ ] When logout is called, then the refresh token → `401 INVALID_REFRESH_TOKEN` on refresh, and the device with `deviceId` is deleted.

**Error Handling**
- [ ] When the phone is unknown or the password is wrong, then `401 INVALID_CREDENTIALS` with identical body (except `traceId`).
- [ ] When 5 wrong passwords are sent within 15 min, then the 6th attempt (even correct) → `429 LOGIN_LOCKED` with `Retry-After` ≤ 900.
- [ ] When logout is called without Bearer, then `401 UNAUTHORIZED`.

**Security**
- [ ] `password_hash` starts with `$2a$12$` or `$2b$12$`.
- [ ] JWT header `alg = RS256` and has `kid`; payload has no phone.
- [ ] Refresh tokens are stored only as SHA-256 hashes in Redis.
- [ ] Logs contain no password, tokens, or unmasked phone (log-capture test).
- [ ] The common-password check never calls the network (test runs with network disabled).

**API Contract**
- [ ] Responses validate against `AuthTokensResponse` / `ErrorResponse`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| POST | /v1/auth/register | No (verificationToken) |
| POST | /v1/auth/login | No |
| POST | /v1/auth/refresh | No (refreshToken) |
| POST | /v1/auth/logout | Yes |

### 📎 Dependencies
AUTH-00, AUTH-01. Slug auto-regeneration from name is PROFILE-02. Legal document versions and texts (Q-56) — dev uses config value `2026-12-01`.

### 🚫 Out of Scope
Password reset (AUTH-03); account deletion (PROFILE-04); change password while logged in; phone change; social login; re-acceptance of updated Terms/Privacy by existing users.
