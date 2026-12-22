## 🎫 TASK: [AUTH-03] Implement change of the account email confirmed by the current and the new address

Owner: **Ilgar** (junior), review **Rufat** · Complexity: **M** (was S; three steps + session revocation after security review F-01) · Security review: **Leyla** (required) · Created 2026-11-29 (D-56; the id was used by the archived password-reset task) · Updated 2026-11-29: F-01, F-02, F-12 (`docs/security/R1-auth-passwordless-review.md`); 2026-12-22: TECH-27 (rule 13 — separate retries of revoke and `issue`)

### Context
The email is the master's key to Sheasy (sign-in codes, account deletion). A master must be able to replace it — e.g. after leaving an old mailbox, or to move from an Apple «Hide My Email» relay address to the real one so that a later Google sign-in links to the same account. A session alone (an unlocked or stolen phone, a stolen refresh token) must not be enough to replace the key: the change is confirmed by a code from the **current** address, then by a code from the **new** address, and all other sessions end (F-01, the only critical finding of the review).

### Scope
`POST /v1/me/email/change`, `POST /v1/me/email/verify-current`, `POST /v1/me/email/resend-new`, `POST /v1/me/email/confirm`. Uses `EmailCodeService` (atomic verification, `restore`) and `EmailSender` from AUTH-01 with purposes `email_change_current` and `email_change_new`, and `SessionService.revokeAllInRedis` / `issue` from AUTH-01 (D-84).

### Flow
1. `POST /v1/me/email/change {newEmail, locale}` (Bearer) → checks → code to the **current** `users.email` → `202 {challengeId: c1, expiresInSeconds: 600, resendAvailableInSeconds: 60}`.
2. `POST /v1/me/email/verify-current {challengeId: c1, code}` (Bearer) → pre-checks for the new address → verify → code to `newEmail` → `202 {challengeId: c2, …}`.
3. (optional) `POST /v1/me/email/resend-new {challengeId: c2}` (Bearer) → new code to `newEmail` → `202 {challengeId: c3, …}`.
4. `POST /v1/me/email/confirm {challengeId: c2|c3, code, refreshToken, deviceId?}` (Bearer) → refresh-token check → verify → update email, delete other devices → notice to the old address → all sessions revoked, new token pair in a new family (D-84) → `200 {me, tokens}`.

Sequence diagram: `specs/release-1.md` §6.20.

### Business Rules
1. `newEmail` normalized and validated as AUTH-01 rule 1 → else `400 VALIDATION_ERROR` (`details.fields[0].field = newEmail`).
2. `newEmail` = current `users.email` → `400 VALIDATION_ERROR` with `details.fields[0] = {field: "newEmail", code: "same_as_current"}`.
3. `newEmail` belongs to another user → `409 EMAIL_TAKEN`; no email is sent; counts toward rule 5. Checked again in step 2 (rule 7) and at commit (rule 12).
4. Step 1 code: exactly AUTH-01 rules 3–10a with purpose `email_change_current`, sent to the **current** `users.email` (per-address limits, cooldown and lock on the current address); the challenge stores `userId`, `newEmail`, `locale` (`data-models.md` §14; `newEmail` in plain text ≤ 600 s, never logged). Email `email_change_current_subject` / `email_change_current_body` with `{code}` and `{newEmailMasked}` (release-1 §9), `tag = "email_change_current"`, by request `locale`. Repeating step 1 after 60 s replaces the previous `email_change_current` challenge of this address (= resend of the step-1 code).
5. Per user: **5** step-1 requests per rolling 24 h (`OTP_USER_DAILY`, key `otp:user:email_change:{userId}`) → `429 OTP_SEND_LIMIT` with `Retry-After`; rejected requests of rules 2–3 count too; format errors of rule 1 (rejected by request validation before any email is sent) are not counted.
6. Step 2 accepts only an `email_change_current` challenge whose `userId` = caller → else `400 OTP_EXPIRED`.
7. Step 2 pre-checks, **before** the code is verified and without changing the challenge: `newEmail` now belongs to another user → `409 EMAIL_TAKEN`; resend cooldown for `newEmail` + `email_change_new`, per-address limits for `newEmail`, per-IP limits and the global cap (AUTH-01 rules 4–7) → the matching `429` with `Retry-After`.
8. Step 2 verification: AUTH-01 rule 10 / 10a (atomic): wrong code → `400 OTP_INVALID` with `details.attemptsLeft`; 3rd wrong → challenge deleted, lock `otp:lock:email_change_current:{emailHash(current)}` 600 s → `429 OTP_ATTEMPTS_EXCEEDED` (`Retry-After: 600`); while locked, step 1 → `429 OTP_ATTEMPTS_EXCEEDED`.
9. Step 2 success → challenge deleted → new challenge purpose `email_change_new` (`userId`, `newEmail`, `locale`, `emailHash` = hash of `newEmail`, attempts 0, TTL 600 s) → email `email_change_subject` / `email_change_body` (release-1 §9, with the line «if this was not you, ignore this email», F-12), `tag = "email_change_new"` → `202` with the new `challengeId`. Provider error or timeout → `503 EMAIL_SEND_FAILED`, the `email_change_new` challenge is not kept and the step-1 challenge is **restored** (`EmailCodeService.restore`: same id, code hash, attempts, remaining TTL); per-address and global counters are not incremented (AUTH-01 rule 9).
10. Resend (`resend-new`): only a live `email_change_new` challenge with `userId` = caller → else `400 OTP_EXPIRED`; cooldown 60 s per `newEmail` + `email_change_new` → `429 OTP_RESEND_TOO_EARLY`; per-address, per-IP, global limits apply; success → the challenge is replaced by a new one (new id, new code, attempts 0, TTL 600 s) → `202`. While `otp:lock:email_change_new:{emailHash(new)}` exists → `429 OTP_ATTEMPTS_EXCEEDED`.
11. Confirm, in this order:
    1. challenge is a live `email_change_new` with `userId` = caller → else `400 OTP_EXPIRED`;
    2. `refreshToken` → `rt:{sha256}` exists, `userId` = caller, not rotated, not `superseded` → else `401 INVALID_REFRESH_TOKEN`; the challenge is not touched;
    3. verification AUTH-01 rule 10 / 10a (atomic): wrong → `400 OTP_INVALID` (`attemptsLeft`); 3rd wrong → lock `otp:lock:email_change_new:{emailHash(new)}` 600 s → `429 OTP_ATTEMPTS_EXCEEDED`.
12. Confirm success, one DB transaction: `users.email = newEmail`, `email_verified_at = now()`, `email_is_private_relay = newEmail ends with @privaterelay.appleid.com`, `tokens_valid_after = now()`; delete every `devices` row of the user except `deviceId` (kept only if it belongs to the caller; unknown or foreign `deviceId` → ignored, all devices deleted). Unique violation on `users.email` → rollback → `409 EMAIL_TAKEN` (the challenge is already consumed; the master starts again).
13. After commit (D-84): `SessionService.revokeAllInRedis(userId)` — all families of the user are removed (the members of `rt:user:{userId}`, including the caller's; the `rt:{hash}` entries expire by their TTL) — then `SessionService.issue(userId)` → a new token pair in a **new family**, created after `tokens_valid_after`, so the D-83 check of refresh passes. The old refresh token of the caller → `401 INVALID_REFRESH_TOKEN` afterwards (its family is gone); the caller's old access token → `401 UNAUTHORIZED`. New access token `iat` ≥ `tokens_valid_after` (same second allowed, PROFILE-06 filter rule). Response `200 EmailChangeConfirmResponse {me: MeResponse (new email), tokens: AuthTokensResponse}`. The caller's family cannot be rotated: it was created before `tokens_valid_after = now()`, and refresh drops such families (D-83). If Redis fails after commit → `500 INTERNAL_ERROR`; the email change stays and `tokens_valid_after` already blocks all access tokens, so each Redis step is retried 3 times (100 ms, 500 ms, 2 s) before the error is returned and logged `ERROR email_change_revoke_failed` (user id only); the master signs in again with the new email. The two steps are retried **separately**: `revokeAllInRedis` first (deleting `rt:user:{userId}` is idempotent, a retry is harmless), then `issue`. A retry of `issue` after a lost Redis reply can leave one extra, never-delivered family in `rt:user:{userId}`; it counts toward the 10-family limit (release-1 §6.4 rule 5) until it is pushed out or expires after 30 days. Accepted: the token of that family was never sent to anyone. If `issue` fails after all retries, the families are already revoked, so the caller has no valid session: `500 INTERNAL_ERROR`, sign in again.
14. After commit: notice to the **old** address — `email_changed_subject` / `email_changed_body` with `{newEmailMasked}` (`a***@domain`) and `{supportEmail}` (config `SUPPORT_EMAIL`), `tag = "email_changed"`, by `users.locale`; send failure is logged (`WARN email_changed_notice_failed`) and does not fail the request; the notice does not count toward any limit. Log `INFO email_changed userId=…` (no emails).
15. Linked `auth_identities` are unchanged (keyed by `sub`, AUTH-02 rule 5a); a later Google sign-in with the new email links automatically only if the new email is trusted.
16. No in-app path without access to the current address: the master writes to support (release-1 §8.2, support runbook). No endpoint lets support or anyone change the email without step 1.
17. Logs: emails only masked; code, `refreshToken`, `newEmail` never logged.

### ✅ Acceptance Criteria
**Validation**
- [ ] When `newEmail` = `bad@`, then `400 VALIDATION_ERROR` field `newEmail`.
- [ ] When `newEmail` = the current email in another case (`AYNUR@gmail.com`), then `400 VALIDATION_ERROR` with `code = same_as_current`.
- [ ] When confirm has no `refreshToken`, or `code` = `12345`, then `400 VALIDATION_ERROR`.

**Core Logic**
- [ ] When a free address is requested in step 1, then `202` and the stub sender holds exactly one `email_change_current` message, addressed to the **current** email, whose body contains a 6-digit code and the masked new address, and **no** message to the new address.
- [ ] When step 2 gets the correct code, then `202` with a `challengeId` different from step 1, and the stub sender holds one `email_change_new` message to the new address whose body contains «Əgər bu siz deyilsinizsə» (AZ locale).
- [ ] When the step-2 `challengeId` is sent to confirm with the correct new-address code, a valid `refreshToken` and `deviceId`, then `200`; `me.email` = new address; `tokens.refreshToken` ≠ the sent one; the stub sender holds one `email_changed` message to the old address containing the masked new address and not the full new address.
- [ ] Given the user has 3 sessions (A = caller, B, C) and 3 devices, when confirm succeeds from A, then B's and C's refresh tokens → `401 INVALID_REFRESH_TOKEN`, B's access token → `401 UNAUTHORIZED`, A's old access token → `401 UNAUTHORIZED`, A's new access token from `tokens` → `200` on `GET /v1/me`, A's new refresh token works, A's old refresh token → `401 INVALID_REFRESH_TOKEN` (D-84), and only A's device row remains.
- [ ] After the change, `POST /v1/auth/email/start` + verify with the new address signs into the same user (`isNewUser = false`); with the old address → a new account would be created (`isNewUser = true`).
- [ ] When an Apple relay user changes to `aynur@gmail.com`, then `emailIsPrivateRelay = false`, and a later Google sign-in with `aynur@gmail.com` links to this user.
- [ ] After the change the Google/Apple identities of the user still sign in to this user.
- [ ] When step 1 is called twice 61 s apart, then the first step-1 code → `400 OTP_EXPIRED` in step 2 and the second works.
- [ ] When `resend-new` is called 61 s after step 2, then `202` with a new `challengeId`; the step-2 challenge → `400 OTP_EXPIRED` in confirm; the new code works.

**Error Handling**
- [ ] When `newEmail` belongs to another user in step 1, then `409 EMAIL_TAKEN` and no email is sent.
- [ ] When another user takes the address between step 1 and step 2, then step 2 → `409 EMAIL_TAKEN`, no email is sent and the step-1 challenge still accepts its code afterwards (if the address is freed).
- [ ] When another user takes the address between step 2 and confirm, then confirm → `409 EMAIL_TAKEN`, the email is unchanged and no session is revoked.
- [ ] When step 2 is called while the new address is in its 60 s cooldown or over `OTP_ADDR_HOURLY`, then `429 OTP_RESEND_TOO_EARLY` / `429 OTP_SEND_LIMIT` and the step-1 code still works afterwards.
- [ ] When the stub sender fails in step 2, then `503 EMAIL_SEND_FAILED` and repeating step 2 with the same `challengeId` and code (sender fixed) → `202`.
- [ ] When step 2 receives 3 wrong codes, then the 3rd → `429 OTP_ATTEMPTS_EXCEEDED` with `Retry-After: 600` and step 1 for the same user → `429 OTP_ATTEMPTS_EXCEEDED`.
- [ ] When confirm uses a step-1 (`email_change_current`) challenge, a challenge of another user, or a `sign_in` challenge, then `400 OTP_EXPIRED`.
- [ ] When step 2 uses an `email_change_new` challenge, then `400 OTP_EXPIRED`.
- [ ] When confirm is sent with a rotated, superseded, unknown or another user's `refreshToken`, then `401 INVALID_REFRESH_TOKEN`, the email is unchanged, and repeating confirm with a valid `refreshToken` and the same code → `200` (challenge not consumed).
- [ ] When the 6th step-1 request of a user within 24 h is made, then `429 OTP_SEND_LIMIT`.
- [ ] When the notice to the old address fails (stub failure), then confirm still returns `200`.
- [ ] Without Bearer on any of the four endpoints → `401 UNAUTHORIZED`.

**Security**
- [ ] With only a valid session (access + refresh token) and no access to the current mailbox, the email cannot be changed: every path to `users.email` update requires a correct `email_change_current` code first (test: confirm with a fabricated `email_change_new` challenge id → `400 OTP_EXPIRED`; there is no other endpoint that writes `users.email`).
- [ ] 20 parallel wrong step-2 verifies → exactly 2 `400 OTP_INVALID`, 18 `429 OTP_ATTEMPTS_EXCEEDED` (shared `EmailCodeService` test, AUTH-01).
- [ ] Logs contain neither address unmasked, nor the code, nor `refreshToken` (log-capture test over the whole flow).
- [ ] Redis contains no `newEmail` after confirm or after both challenges expired (scan test).

**API Contract**
- [ ] Responses validate against `OtpChallengeResponse`, `EmailChangeConfirmResponse`, `ErrorResponse` (OpenAPI 0.9.0, the current contract; these schemas are unchanged since 0.5.0).

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| POST | /v1/me/email/change | Yes |
| POST | /v1/me/email/verify-current | Yes |
| POST | /v1/me/email/resend-new | Yes |
| POST | /v1/me/email/confirm | Yes (+ refreshToken in body) |

### 🔧 Notes from reviews
- Leyla F-7 (NOTIFY-01 review): devices are not tied to sessions; when other sessions are revoked on email change, also delete the other devices — by `deviceId` from the request body (keep the caller's device) or delete all and let the app re-register. Sergei decides and updates the rules.

### 📎 Dependencies
AUTH-01 (`EmailCodeService` incl. Lua verification and `restore`, `EmailSender`, `SessionService.revokeAllInRedis` / `issue`), PROFILE-01 (`MeResponse`). Support runbook (release-1 §8.2, Nigar) for masters without access to the current address.

### 🚫 Out of Scope
Undo link in the notice email; change of email by support (manual process, release-1 §8.2); merging accounts; changing the email of a linked Google/Apple account; linking a provider from Settings; log out on all devices as a separate action (AUTH-04); mobile screens (UI-30).
