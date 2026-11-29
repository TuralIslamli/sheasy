## 🎫 TASK: [AUTH-03] Implement change of the account email

Owner: **Ilgar** (junior), review **Rufat** · Complexity: **S** · Security review: **Leyla** · Created 2026-11-29 (D-56; the id was used by the archived password-reset task)

### Context
The email is the master's key to Sheasy (sign-in codes, account deletion). A master must be able to replace it — e.g. after leaving an old mailbox, or to move from an Apple «Hide My Email» relay address to the real one so that a later Google sign-in links to the same account.

### Scope
`POST /v1/me/email/change`, `POST /v1/me/email/confirm`. Uses `EmailCodeService` and `EmailSender` from AUTH-01 with purpose `email_change`.

### Flow
1. `POST /v1/me/email/change {newEmail, locale}` (Bearer) → checks → code to the new address → `202 {challengeId, expiresInSeconds: 600, resendAvailableInSeconds: 60}`.
2. `POST /v1/me/email/confirm {challengeId, code}` (Bearer) → verify → update → notice to the old address → `200 MeResponse`.

### Business Rules
1. `newEmail` normalized and validated as AUTH-01 rule 1 → else `400 VALIDATION_ERROR` (`field = newEmail`).
2. `newEmail` = current `users.email` → `400 VALIDATION_ERROR` with `details.fields[0] = {field: "newEmail", code: "same_as_current"}`.
3. `newEmail` belongs to another user → `409 EMAIL_TAKEN`; no email is sent; counts toward rule 5.
4. Code, TTL 600 s, cooldown, per-address, per-IP, global cap, attempts and lock: exactly AUTH-01 rules 3–10 with purpose `email_change`; the challenge stores `userId` and `newEmail`.
5. Per user: **5** `change` requests per rolling 24 h (`otp:user:email_change:{userId}`) → `429 OTP_SEND_LIMIT` with `Retry-After`.
6. Email to the new address: `email_change_subject` / `email_change_body` (release-1 §9), `tag = "email_change"`.
7. Confirm: challenge not found, expired, used, or `userId` ≠ caller → `400 OTP_EXPIRED`; wrong code → `400 OTP_INVALID` with `attemptsLeft`; 3rd wrong → `429 OTP_ATTEMPTS_EXCEEDED`.
8. On success (one transaction): `users.email = newEmail`, `email_verified_at = now()`, `email_is_private_relay = newEmail ends with @privaterelay.appleid.com`. Unique violation → `409 EMAIL_TAKEN`.
9. After commit: notice to the **old** address — `email_changed_subject` / `email_changed_body` with `{newEmailMasked}` (`a***@domain`) and `{supportEmail}` (config `SUPPORT_EMAIL`), `tag = "email_changed"`, by `users.locale`; send failure is logged (`WARN email_changed_notice_failed`) and does not fail the request; the notice does not count toward any limit.
10. Sessions and `auth_identities` are unchanged (⚠️ Q-68 g).
11. Logs: emails only masked; code never logged.

### ✅ Acceptance Criteria
**Validation**
- [ ] When `newEmail` = `bad@`, then `400 VALIDATION_ERROR` field `newEmail`.
- [ ] When `newEmail` = the current email in another case (`AYNUR@gmail.com`), then `400 VALIDATION_ERROR` with `code = same_as_current`.

**Core Logic**
- [ ] When a free address is requested, then `202` and the stub sender holds one `email_change` message to the new address and none to the old one.
- [ ] When the correct code is confirmed, then `200`, `MeResponse.email` = new address, the stub sender holds one `email_changed` message to the old address whose body contains the masked new address and not the full new address.
- [ ] After the change, `POST /v1/auth/email/start` + verify with the new address signs into the same user (`isNewUser = false`); with the old address → a new account would be created (`isNewUser = true`).
- [ ] When an Apple relay user changes to `aynur@gmail.com`, then `emailIsPrivateRelay = false`, and a later Google sign-in with `aynur@gmail.com` links to this user.
- [ ] After the change, the existing refresh token still works and the Google/Apple identities still sign in to this user.

**Error Handling**
- [ ] When `newEmail` belongs to another user, then `409 EMAIL_TAKEN` and no email is sent.
- [ ] When another user takes the address between change and confirm, then confirm → `409 EMAIL_TAKEN` and the email is unchanged.
- [ ] When confirm uses a challenge of another user, then `400 OTP_EXPIRED`.
- [ ] When the 6th change request of a user within 24 h is made, then `429 OTP_SEND_LIMIT`.
- [ ] When the notice to the old address fails (stub failure), then confirm still returns `200`.
- [ ] Without Bearer → `401 UNAUTHORIZED`.

**Security**
- [ ] Logs contain neither address unmasked nor the code (log-capture test).

**API Contract**
- [ ] Responses validate against `OtpChallengeResponse`, `MeResponse`, `ErrorResponse`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| POST | /v1/me/email/change | Yes |
| POST | /v1/me/email/confirm | Yes |

### 📎 Dependencies
AUTH-01 (`EmailCodeService`, `EmailSender`), PROFILE-01 (`MeResponse`).

### 🚫 Out of Scope
Undo link in the notice email; second-factor confirmation from the old address; merging accounts; changing the email of a linked Google/Apple account.
