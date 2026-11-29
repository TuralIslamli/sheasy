## 🎫 TASK: [AUTH-04] Implement «log out on all devices»

Owner: **Ilgar** (junior), review **Rufat** · Complexity: **S** · Security review: **Leyla** (required) · Created 2026-11-29 (security review F-06, `docs/security/R1-auth-passwordless-review.md`; accepted for R1 by Nigar)

### Context
Sheasy has no password (D-56), so there is no «change the password to throw everyone out». If a master's phone is stolen, the thief stays signed in for as long as the app is opened once in 30 days. The master needs a remote kill switch: sign in on another phone and revoke every session at once. Used by UI-30 («Bütün cihazlardan çıx»).

### Scope
`POST /v1/auth/logout-all`. Uses `SessionService.revokeAll(userId)` from AUTH-01 and the `devices` repository (NOTIFY-01 table, schema from PROFILE-06).

### Flow
1. `POST /v1/auth/logout-all` (Bearer, no body) → rate limit → DB: `tokens_valid_after = now()`, delete all devices of the user → after commit: revoke all refresh families → `204`.
2. Mobile (UI-30) wipes local data and opens Sign-in; other phones get `401` on their next request and open Sign-in (UI-20).

### Business Rules
1. Auth: valid Bearer access token (JWT filter rules of PROFILE-06 / release-1 §6.4 rule 2). No request body; a body, if sent, is ignored.
2. Rate limit: **5** calls per user per rolling 60 min (`logoutall:user:{userId}`) → `429 RATE_LIMITED` with `Retry-After`; `auth_rate_limited_total{reason="logout_all"}`.
3. One DB transaction: `users.tokens_valid_after = now()`; `DELETE FROM devices WHERE user_id = :userId`. Every access token of the user issued before (including the caller's) is rejected from now on (`iat` < `tokens_valid_after`, same second allowed).
4. After commit: `SessionService.revokeAll(userId)` — delete every `rt:{hash}` of every family of the user (including `superseded` children) and `rt:user:{userId}`. Redis failure → retried 3 times (100 ms, 500 ms, 2 s); still failing → `500 INTERNAL_ERROR`, logged `ERROR logout_all_revoke_failed` (user id only); `tokens_valid_after` already blocks access tokens, and a second call repeats the revocation (idempotent).
5. Response `204` without body. Idempotent: a second call with a still-valid access token (impossible after step 3 except within the same second) → `204`.
6. No email to the user, no push, no `domain_events` row in R1 (not in the event catalog, `data-models.md` §13).
7. Log `INFO sessions_revoked_all userId=… families=<count> devices=<count>`; no tokens.
8. Free and Pro: identical (R1 is Free only, D-25); no entitlement check.

### ✅ Acceptance Criteria
**Core Logic**
- [ ] Given a user with 3 sessions (A, B, C) and 3 devices, when A calls `POST /v1/auth/logout-all`, then `204`; refresh tokens of A, B, C → `401 INVALID_REFRESH_TOKEN`; access tokens of A, B, C → `401 UNAUTHORIZED` on `GET /v1/me`; `devices` has no row of the user.
- [ ] Given a `superseded` refresh token of the user exists (AUTH-01 rule 15), after logout-all it → `401 INVALID_REFRESH_TOKEN` and does **not** trigger a second revocation (key gone).
- [ ] After logout-all the user can sign in again by email code (`200`, `isNewUser = false`) and the new session works.
- [ ] Sessions and devices of another user are untouched (two-user test).

**Error Handling**
- [ ] Without Bearer, or with an access token issued before the user's `tokens_valid_after` → `401 UNAUTHORIZED`.
- [ ] When the 6th call of a user within 60 min is made (new sign-ins in between), then `429 RATE_LIMITED` with `Retry-After` and `auth_rate_limited_total{reason="logout_all"}` +1.
- [ ] When Redis is unavailable after commit (test double fails 4 times), then `500 INTERNAL_ERROR`, `tokens_valid_after` is set, and a repeated call after Redis recovers → revocation completes.

**Security**
- [ ] Logs of the call contain no access or refresh token and no email (log-capture test).

**API Contract**
- [ ] `204` has no body; errors validate against `ErrorResponse` (OpenAPI 0.5.0).

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| POST | /v1/auth/logout-all | Yes |

### 📎 Dependencies
AUTH-01 (`SessionService.revokeAll`, `RateLimitService`, metric), PROFILE-06 (`users.tokens_valid_after`, `devices` table). Not needed by any backend task on the critical path.

### 🚫 Out of Scope
List of active sessions / devices in the app; revoking one selected device remotely; email or push notice about the logout; absolute maximum session lifetime (Leyla: optional, not in R1); mobile UI (UI-30).
