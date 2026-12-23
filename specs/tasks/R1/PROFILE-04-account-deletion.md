## 🎫 TASK: [PROFILE-04] Implement permanent account deletion confirmed by an email code or by Sign in with Apple

Owner: **Rufat** (senior) · Complexity: **M** (was S; Apple confirmation added, F-07) · Security review: **Leyla** (required) · Updated 2026-11-29 (D-46, D-56 email code + Apple revoke, D-59 business; security review F-02, F-07, F-09), 2026-12-22 (TECH-28: rule 5 as built)

### Context
App Store and Google Play require in-app account deletion for apps with account creation; with Sign in with Apple the app must also revoke the Apple tokens (App Store 5.1.1(v)). The master must be able to remove all their and their clients' data immediately (D-46). There is no password (D-56), so the deletion is confirmed by a code sent to the account email — or, for a master with a linked Apple identity, by a fresh Sign in with Apple (F-07): this also gives a fresh Apple token to revoke when the stored one is missing, and works for a relay address with forwarding turned off.

### Scope
`POST /v1/me/deletion-code`, `DELETE /v1/me` with two confirmation variants. Uses `EmailCodeService` (AUTH-01, purpose `account_deletion`, atomic verification), `AppleIdentityTokenVerifier`, `AppleTokenClient`, `AppleTokenRevoker` (AUTH-02), `SessionService` (AUTH-01).

### Flow
1. `POST /v1/me/deletion-code {locale}` (Bearer) → code to `users.email` → `202 {challengeId, expiresInSeconds: 600, resendAvailableInSeconds: 60}`.
2. `DELETE /v1/me {challengeId, code}` (Bearer) → verify → revoke Apple → delete business + user → revoke sessions → `204` → mobile clears local data and opens Sign-in.
2a. Apple variant (iOS, user with an Apple identity): mobile runs Sign in with Apple (`nonce = sha256(rawNonce)`) → `DELETE /v1/me {appleIdentityToken, authorizationCode, rawNonce}` (Bearer) → verify token, `sub` = caller's identity → exchange the fresh code → revoke that token → delete → `204`.

### Business Rules
1. `deletion-code`: code, TTL 600 s, cooldown 60 s, per-address, per-IP and global limits exactly as AUTH-01 rules 3–9 with purpose `account_deletion`; the challenge stores `userId`. Per user: **5** requests per rolling 24 h → `429 OTP_SEND_LIMIT`. Email `email_delete_subject` / `email_delete_body` (release-1 §9), `tag = "account_deletion"`, by request `locale`. Provider failure → `503 EMAIL_SEND_FAILED`.
1a. Request body: exactly one variant — `{challengeId, code}` or `{appleIdentityToken, authorizationCode, rawNonce}`; fields of both, or of neither, or unknown fields → `400 VALIDATION_ERROR`. `appleIdentityToken` ≤ 4096, `authorizationCode` ≤ 1024, `rawNonce` 32–128 chars.
2. `DELETE /v1/me` (code variant): challenge not found / expired / used / `userId` ≠ caller → `400 OTP_EXPIRED`; wrong code → `400 OTP_INVALID` with `details.attemptsLeft`; 3rd wrong code → challenge deleted, lock 600 s → `429 OTP_ATTEMPTS_EXCEEDED` (`Retry-After: 600`); nothing is deleted in these cases. Verification is the atomic Lua script of AUTH-01 rule 10a.
2a. `DELETE /v1/me` (Apple variant, F-07): rate limit `SOCIAL_IP_15MIN` bucket (`social:ip:{ipHash}`) → `429 RATE_LIMITED`; caller has no Apple identity → `400 REAUTH_FAILED`; token checks exactly as AUTH-02 rule 2 (signature, `iss`, `aud`, `exp`, `nonce` = sha256(`rawNonce`)) → any failure `400 REAUTH_FAILED` (not `401`, so mobile does not treat it as an expired session); token `sub` ≠ `provider_subject` of the caller's Apple identity → `400 REAUTH_FAILED`; Apple JWKS cannot be fetched and none cached → `503 PROVIDER_UNAVAILABLE`. Nothing is deleted in these cases. The token's email is ignored. Log `WARN deletion_reauth_failed reason=<invalid_token|nonce|sub_mismatch|no_identity>` (user id only).
2b. Apple variant success → `AppleTokenClient.exchange(authorizationCode)` (AUTH-02 rule 7, timeout 5 s): success → `AppleTokenRevoker.revokeToken(fresh)`; exchange failure → `AppleTokenRevoker.revoke(userId)` with the stored token (if any). The fresh token is never stored. `apple_token_exchange_total{result}` and `apple_revoke_total{result}` are incremented as in AUTH-02.
3. Code variant: correct code → challenge deleted → `AppleTokenRevoker.revoke(userId)` (best effort, ≤ 2 attempts × 5 s; result logged as `apple_revoke{result}` and counted in `apple_revoke_total{result}` — `revoked | no_token | failed`, no token values) — the deletion proceeds whatever the result. Both variants continue with rule 4.
4. Then in one transaction: lock and delete every business where the caller is `owner` (R1: exactly one) — FK cascades remove `working_days`, `working_breaks`, `days_off`, `services`, `clients`, `appointments`, `online_bookings`, `business_members`, `business_entitlements`, `domain_events`; `business_slugs.business_id` becomes `NULL` (slugs stay reserved forever) — then delete the `users` row (cascades `auth_identities`, `devices`, remaining memberships).
5. After commit, Redis cleanup: delete `rt:user:{userId}` (every refresh family of the user is invalid from then on; the `rt:{hash}` entries are not deleted and expire by their own TTL ≤ 30 days) and the limit keys keyed by `userId`: `otp:user:account_deletion:{userId}`, `otp:user:email_change:{userId}`, `logoutall:user:{userId}`. Redis failure → 3 retries after 100 ms, 500 ms, 2 s (4 attempts); still failing → `ERROR account_deletion_redis_cleanup_failed` (user id only) and the response is still **`204`**: the `users` row is gone, so every access token (`401 UNAUTHORIZED`, release-1 §6.4 rule 2) and every refresh token (`401 INVALID_REFRESH_TOKEN`: no user → no `tokens_valid_after`, release-1 §6.4 rule 5a) is already rejected; the leftover keys expire by their TTL. Keys keyed by an email hash or IP (per-address and per-IP limits) are not deleted; they expire by their own TTL (`data-models.md` §14).
6. The same email or the same Google / Apple account can create a new account immediately (new user, new business, new random slug).
7. Public endpoints for any slug of the deleted business → `404 MASTER_NOT_FOUND`.
8. Log only `user_deleted` with user id and business id (no email, no names); no `domain_events` row (events are deleted with the business).
9. Immediate and irreversible hard delete (D-46): no grace period, no restore, no export; one confirmation in the app (UI-30): the code + button, or the Apple sheet.
10. Data remains only in encrypted database backups for ≤ 30 days (release-1 §8 rule 10, R1-06); the Privacy Policy states this period (Q-56).
11. Deletion through support (relay without forwarding on Android, lost mailbox) is a manual process under the support runbook with identity check (release-1 §6.15 rule 8, §8.2, F-09): only on a request from the account address or confirmed in the app. No API endpoint for support in R1.
12. Free and Pro: identical (R1 is Free only, D-25).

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
- [ ] Given a user with an Apple identity (`sub = S1`), when `DELETE /v1/me` is sent with a valid Apple token for `sub = S1`, the matching `rawNonce` and an `authorizationCode`, then `204`, the mocked Apple token endpoint received the code, the mocked revoke endpoint received the token returned by that exchange, and all rows are gone as in the code variant.
- [ ] Given the mocked Apple token endpoint fails for the fresh code and a stored token exists, then the revoke endpoint receives the stored token and deletion returns `204`.
- [ ] When `GET /v1/public/masters/{oldSlug}` is called, then `404 MASTER_NOT_FOUND`.

**Error Handling**
- [ ] When the code is wrong, then `400 OTP_INVALID` with `attemptsLeft = 2` and nothing is deleted; after the 3rd wrong code → `429 OTP_ATTEMPTS_EXCEEDED`.
- [ ] When the challenge belongs to another user (or is a `sign_in` challenge of the same email), then `400 OTP_EXPIRED` and nothing is deleted.
- [ ] When the 6th `deletion-code` request of a user within 24 h is made, then `429 OTP_SEND_LIMIT`.
- [ ] When the Apple variant has a token with `sub = S2` (another Apple account), then `400 REAUTH_FAILED` and nothing is deleted.
- [ ] When the Apple variant has a nonce mismatch, an expired token or a token signed by an unknown key, then `400 REAUTH_FAILED` and nothing is deleted.
- [ ] When the caller has no Apple identity and sends the Apple variant, then `400 REAUTH_FAILED`.
- [ ] When the body contains both `challengeId` + `code` and `appleIdentityToken`, or neither, then `400 VALIDATION_ERROR`.
- [ ] When Apple JWKS cannot be fetched and nothing is cached, then the Apple variant → `503 PROVIDER_UNAVAILABLE` and nothing is deleted.
- [ ] When the 21st Apple-variant or Google/Apple sign-in attempt from one IP within 15 min is made, then `429 RATE_LIMITED`.
- [ ] 2 parallel `DELETE /v1/me` with the correct code → exactly one `204`, the other `400 OTP_EXPIRED` or `401 UNAUTHORIZED` (user gone); 20 parallel wrong codes → exactly 2 `400 OTP_INVALID`, 18 `429 OTP_ATTEMPTS_EXCEEDED` (shared test, AUTH-01).
- [ ] Without Bearer → `401 UNAUTHORIZED`.

**Security**
- [ ] A new account cannot take any slug of the deleted business (`409 SLUG_TAKEN`).
- [ ] Logs for the deletion contain no email, names, code, Apple identity token, authorization code, nonce or Apple token (log-capture test, both variants).
- [ ] The fresh Apple refresh token from the Apple variant is never written to the DB or Redis.

**API Contract**
- [ ] `204` has no body; `202` validates against `OtpChallengeResponse`; request bodies of both variants validate against `DeleteAccountRequest` (OpenAPI 0.9.1, the current contract); errors validate against `ErrorResponse`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| POST | /v1/me/deletion-code | Yes |
| DELETE | /v1/me | Yes (+ code or Apple re-authentication) |

### ↪️ Moved to AUTH-02 (D-85)
Implemented in PR #91 without AUTH-02: request format, `SOCIAL_IP_15MIN` limit, `REAUTH_FAILED` without an Apple identity, fail-closed `503 PROVIDER_UNAVAILABLE` when an Apple identity exists. Moved to AUTH-02 (code points marked `shortcut:` in `AccountDeletionService.revokeStoredAppleTokens` / `deleteByApple`): AC C3, C4 (revoke of the stored Apple token on code deletion, `apple_revoke{result}`), C7, C8 (Apple variant: exchange → revoke fresh → 204; exchange failure → stored token), E4, E5 (`sub`, nonce, expired, unknown key → `REAUTH_FAILED`), E8 JWKS scenario, S3 (fresh Apple token never stored), the Apple part of S2 (logs), and the mixed E9 counter shared with Google/Apple sign-in. Redis failure after commit → `204` + `ERROR account_deletion_redis_cleanup_failed` (Leyla ✅).

### 📎 Dependencies
AUTH-01 (`EmailCodeService`, `SessionService`), AUTH-02 (`AppleIdentityTokenVerifier`, `AppleTokenClient`, `AppleTokenRevoker`), PROFILE-02 (slugs), PROFILE-06 (schema). Backup encryption and retention — R1-06 (Qabil).

### 🚫 Out of Scope
Data export; soft delete / restore; deletion requests from clients of the master; purging backups (they expire within 30 days); deletion through support (manual process, release-1 §6.15 rule 8, runbook §8.2 — Nigar); confirmation by Google re-authentication (Google tokens need no revocation; the code covers Google users); leaving a business as a non-owner member (salon level).
