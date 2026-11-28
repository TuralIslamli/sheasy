## 🎫 TASK: [AUTH-02] Implement registration, login, refresh rotation and logout

Owner: **Rufat** (senior) · Complexity: **M** · Security review: **Leyla** (required)

### Context
After the OTP step the master sets a password (D-22) and gets a session. Returning masters log in by phone + password. Sessions must be revocable.

### Scope
`POST /v1/auth/register`, `POST /v1/auth/login`, `POST /v1/auth/refresh`, `POST /v1/auth/logout`. Creation of `users` + `master_profiles` + initial `master_slugs` row.

### Flow
1. `register {verificationToken, password, locale}` → consume token (purpose `registration`) → create user, profile, slug `usta-xxxxxx` → issue tokens → `201`.
2. `login {phoneNumber, password}` → `200` tokens.
3. `refresh {refreshToken}` → rotate → `200` tokens.
4. `logout {refreshToken, deviceId?}` (Bearer) → `204`.

### Business Rules
1. Password policy (D-22): 8–64 chars, ≥ 1 Unicode letter, ≥ 1 digit, UTF-8 length ≤ 72 bytes; else `400 PASSWORD_POLICY_VIOLATION`. ⚠️ Assumption (Q-33).
2. bcrypt cost 12.
3. `verificationToken` invalid / expired / used / purpose ≠ `registration` → `401 VERIFICATION_TOKEN_INVALID`. Token is consumed only on success.
4. If the phone got registered meanwhile → `409 PHONE_ALREADY_REGISTERED`.
5. On register create: `users` (`locale` from request, `subscription_tier='free'`, `status='active'`), `master_profiles` (`timezone='Asia/Baku'`, `booking_enabled=true`, `buffer_minutes=0`, `sectors='{}'`, `display_name=NULL`), slug `usta-` + 6 chars `[a-z0-9]` unique in `master_slugs` (`source='random'`), all in one transaction.
6. Access token: JWT RS256, TTL 900 s, claims `sub`, `iat`, `exp`, `jti`; header `kid`.
7. Refresh token: 32 random bytes base64url; Redis hash key TTL 30 days (`refreshExpiresInSeconds = 2592000`); rotation on every refresh; old token marked rotated. Presenting a rotated token → revoke all sessions of the user → `401 INVALID_REFRESH_TOKEN`.
8. Max 10 sessions per user; 11th login revokes the oldest.
9. Login: unknown phone or wrong password → `401 INVALID_CREDENTIALS` (bcrypt is evaluated against a dummy hash for unknown phones to equalize timing).
10. 5 failed logins per phone in rolling 15 min → `429 LOGIN_LOCKED` for 15 min (`Retry-After`), even with the correct password. 20 failed per IP in 15 min → `429 RATE_LIMITED`. ⚠️ Assumption (Q-32).
11. Successful login resets the per-phone counter and sets `last_login_at`.
12. Logout: revokes the given refresh token if it belongs to the caller; if `deviceId` belongs to the caller, deletes the device; idempotent `204`.

### ✅ Acceptance Criteria
**Validation**
- [ ] When `password` = `abcdefgh` (no digit) or `12345678` (no letter) or 7 chars, then `400 PASSWORD_POLICY_VIOLATION`.
- [ ] When `password` = `Şəkər123` (Unicode letters + digits, 8 chars), then `201`.
- [ ] When `password` is 64 chars of `ə` + `1` (> 72 bytes), then `400 PASSWORD_POLICY_VIOLATION`.
- [ ] When `locale` = `tr`, then `400 VALIDATION_ERROR`.

**Core Logic**
- [ ] When register succeeds, then `201` `AuthTokensResponse`, `GET /v1/me` returns `profile.slug` matching `^usta-[a-z0-9]{6}$`, `bookingEnabled=true`, `bufferMinutes=0`, `timezone=Asia/Baku`, `subscriptionTier=free`.
- [ ] When the same `verificationToken` is used twice, then second call → `401 VERIFICATION_TOKEN_INVALID`.
- [ ] When a `password_reset` token is used for register, then `401 VERIFICATION_TOKEN_INVALID`.
- [ ] When login is correct, then `200`, `expiresInSeconds = 900`, `refreshExpiresInSeconds = 2592000`.
- [ ] When refresh is called, then a new pair is returned and the old refresh token → `401 INVALID_REFRESH_TOKEN` and all sessions of the user are revoked.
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
AUTH-00, AUTH-01. Slug auto-regeneration from name is PROFILE-02.

### 🚫 Out of Scope
Password reset (AUTH-03); account deletion (PROFILE-04); change password while logged in; phone change; social login.
