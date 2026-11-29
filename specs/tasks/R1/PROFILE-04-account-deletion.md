## 🎫 TASK: [PROFILE-04] Implement permanent account deletion confirmed by an email code

Owner: **Rufat** (senior) · Complexity: **S** · Security review: **Leyla** (required) · Updated 2026-11-29 (D-46, D-56 email code + Apple revoke, D-59 business)

### Context
App Store and Google Play require in-app account deletion for apps with account creation; with Sign in with Apple the app must also revoke the Apple tokens (App Store 5.1.1(v)). The master must be able to remove all their and their clients' data immediately (D-46). There is no password (D-56), so the deletion is confirmed by a code sent to the account email.

### Scope
`POST /v1/me/deletion-code`, `DELETE /v1/me`. Uses `EmailCodeService` (AUTH-01, purpose `account_deletion`), `AppleTokenRevoker` (AUTH-02), `SessionService` (AUTH-01).

### Flow
1. `POST /v1/me/deletion-code {locale}` (Bearer) → code to `users.email` → `202 {challengeId, expiresInSeconds: 600, resendAvailableInSeconds: 60}`.
2. `DELETE /v1/me {challengeId, code}` (Bearer) → verify → revoke Apple → delete business + user → revoke sessions → `204` → mobile clears local data and opens Sign-in.

### Business Rules
1. `deletion-code`: code, TTL 600 s, cooldown 60 s, per-address, per-IP and global limits exactly as AUTH-01 rules 3–9 with purpose `account_deletion`; the challenge stores `userId`. Per user: **5** requests per rolling 24 h → `429 OTP_SEND_LIMIT`. Email `email_delete_subject` / `email_delete_body` (release-1 §9), `tag = "account_deletion"`, by request `locale`. Provider failure → `503 EMAIL_SEND_FAILED`.
2. `DELETE /v1/me`: challenge not found / expired / used / `userId` ≠ caller → `400 OTP_EXPIRED`; wrong code → `400 OTP_INVALID` with `details.attemptsLeft`; 3rd wrong code → challenge deleted, lock 600 s → `429 OTP_ATTEMPTS_EXCEEDED` (`Retry-After: 600`); nothing is deleted in these cases.
3. Correct code → challenge deleted → `AppleTokenRevoker.revoke(userId)` (best effort, ≤ 2 attempts × 5 s; result only logged as `apple_revoke{result}` — `revoked | no_token | failed`, no token values) — the deletion proceeds whatever the result.
4. Then in one transaction: lock and delete every business where the caller is `owner` (R1: exactly one) — FK cascades remove `working_days`, `working_breaks`, `days_off`, `services`, `clients`, `appointments`, `online_bookings`, `business_members`, `business_entitlements`, `domain_events`; `business_slugs.business_id` becomes `NULL` (slugs stay reserved forever) — then delete the `users` row (cascades `auth_identities`, `devices`, remaining memberships).
5. After commit: delete all refresh tokens (`rt:*` of the user, `rt:user:{userId}`) and the user's OTP / limit keys keyed by `userId`.
6. The same email or the same Google / Apple account can create a new account immediately (new user, new business, new random slug).
7. Public endpoints for any slug of the deleted business → `404 MASTER_NOT_FOUND`.
8. Log only `user_deleted` with user id and business id (no email, no names); no `domain_events` row (events are deleted with the business).
9. Immediate and irreversible hard delete (D-46): no grace period, no restore, no export; one confirmation in the app (UI-30).
10. Data remains only in encrypted database backups for ≤ 30 days (release-1 §8 rule 10, R1-06); the Privacy Policy states this period (Q-56).

### ✅ Acceptance Criteria
**Validation**
- [ ] When `challengeId` or `code` is missing, or `code` = `12345`, then `400 VALIDATION_ERROR` and nothing is deleted.
- [ ] When `deletion-code` has `locale` = `tr`, then `400 VALIDATION_ERROR`.

**Core Logic**
- [ ] When `deletion-code` is called, then `202` and the stub sender holds one `account_deletion` message to the account email.
- [ ] When deletion succeeds, then `204`; the DB has no rows for the user or the business in `users`, `auth_identities`, `businesses`, `business_members`, `working_days`, `working_breaks`, `days_off`, `services`, `clients`, `appointments`, `online_bookings`, `devices`, `business_entitlements`, `domain_events`; only `business_slugs` rows with `business_id IS NULL` remain.
- [ ] When the user has an Apple identity with a stored token, then the mocked Apple revoke endpoint receives one request with that token before the rows are deleted.
- [ ] When the mocked Apple revoke endpoint is down, then deletion still returns `204` and `apple_revoke{result=failed}` is logged.
- [ ] When deletion succeeds, then the refresh token → `401 INVALID_REFRESH_TOKEN`; the access token → `401 UNAUTHORIZED` on the next call (user not found).
- [ ] When the same email signs in by code afterwards, then `200` with `isNewUser = true`; `GET /v1/me` shows a new random slug.
- [ ] When `GET /v1/public/masters/{oldSlug}` is called, then `404 MASTER_NOT_FOUND`.

**Error Handling**
- [ ] When the code is wrong, then `400 OTP_INVALID` with `attemptsLeft = 2` and nothing is deleted; after the 3rd wrong code → `429 OTP_ATTEMPTS_EXCEEDED`.
- [ ] When the challenge belongs to another user (or is a `sign_in` challenge of the same email), then `400 OTP_EXPIRED` and nothing is deleted.
- [ ] When the 6th `deletion-code` request of a user within 24 h is made, then `429 OTP_SEND_LIMIT`.
- [ ] Without Bearer → `401 UNAUTHORIZED`.

**Security**
- [ ] A new account cannot take any slug of the deleted business (`409 SLUG_TAKEN`).
- [ ] Logs for the deletion contain no email, names, code or Apple token (log-capture test).

**API Contract**
- [ ] `204` has no body; `202` validates against `OtpChallengeResponse`; errors validate against `ErrorResponse`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| POST | /v1/me/deletion-code | Yes |
| DELETE | /v1/me | Yes |

### 📎 Dependencies
AUTH-01 (`EmailCodeService`, `SessionService`), AUTH-02 (`AppleTokenRevoker`), PROFILE-02 (slugs), PROFILE-06 (schema). Backup encryption and retention — R1-06 (Qabil).

### 🚫 Out of Scope
Data export; soft delete / restore; deletion requests from clients of the master; purging backups (they expire within 30 days); deletion through support (manual process, release-1 §6.15 rule 8); leaving a business as a non-owner member (salon level).
