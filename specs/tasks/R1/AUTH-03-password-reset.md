## 🎫 TASK: [AUTH-03] Implement password reset by OTP

Owner: **Ilgar** (junior), review **Rufat** · Complexity: **S** · Security review: **Leyla** · Updated 2026-11-29 (D-48)

### Context
A master who forgot the password must regain access by confirming the phone by OTP (PRD F-02). Without it the account and the booking link are lost.

### Scope
`POST /v1/auth/password/reset`. OTP request/verify with `purpose=password_reset` already exists (AUTH-01).

### Flow
1. `POST /v1/auth/otp/request {phoneNumber, purpose: password_reset, locale}` → `202`.
2. `POST /v1/auth/verify-otp` → `verificationToken`.
3. `POST /v1/auth/password/reset {verificationToken, newPassword}` → `200` tokens.

### Business Rules
1. `verificationToken` must have purpose `password_reset`, not expired (900 s), not used → else `401 VERIFICATION_TOKEN_INVALID`.
2. `newPassword` — the shared `PasswordPolicy` from AUTH-02 (NFC normalization; 8–64 chars, ≤ 72 bytes UTF-8, ≥ 1 letter, ≥ 1 digit, not common, not containing the 9 phone digits) → else `400 PASSWORD_POLICY_VIOLATION` with `details.reason`.
3. On success, in this order: update `password_hash` (bcrypt 12 over NFC) and `password_changed_at = now()`; revoke all refresh tokens of the user; delete all `devices` of the user; reset login lockout counters for the phone; issue a new session (`200 AuthTokensResponse`). Access tokens issued before `password_changed_at` are rejected by the JWT filter (AUTH-00 rule 3).
4. The new password may equal the old one (no history check in R1).

### ✅ Acceptance Criteria
**Validation**
- [ ] When `newPassword` = `password` (no digit), then `400 PASSWORD_POLICY_VIOLATION` `reason=missing_digit`; `qwerty123` → `reason=common`; a password containing the account's 9 phone digits → `reason=contains_phone`.
- [ ] When `verificationToken` is missing, then `400 VALIDATION_ERROR`.

**Core Logic**
- [ ] When reset succeeds, then `200` with tokens; login with the new password → `200`; with the old → `401 INVALID_CREDENTIALS`.
- [ ] When reset succeeds, then refresh tokens issued before → `401 INVALID_REFRESH_TOKEN`, `devices` of the user are empty, and an access token issued before the reset → `401 UNAUTHORIZED` on the next call.
- [ ] When the phone was `LOGIN_LOCKED`, after reset login with the new password → `200`.

**Error Handling**
- [ ] When a `registration` token is used, then `401 VERIFICATION_TOKEN_INVALID`.
- [ ] When the token is used a second time, then `401 VERIFICATION_TOKEN_INVALID`.

**Security**
- [ ] `newPassword` never appears in logs (log-capture test).

**API Contract**
- [ ] Response validates against `AuthTokensResponse`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| POST | /v1/auth/password/reset | No (verificationToken) |

### 📎 Dependencies
AUTH-01, AUTH-02.

### 🚫 Out of Scope
Change password while logged in; email recovery; security notifications about the reset.
