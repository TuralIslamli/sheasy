## 🎫 TASK: [PROFILE-04] Implement permanent account deletion

Owner: **Rufat** (senior) · Complexity: **S** · Security review: **Leyla** (required) · Updated 2026-11-29 (D-43, D-46, D-48)

### Context
App Store and Google Play require in-app account deletion for apps with account creation (`docs/SECURITY.md`, release requirements). The master must be able to remove all their and their clients' data.

### Scope
`DELETE /v1/me`.

### Flow
`DELETE /v1/me {password}` (Bearer) → verify password → delete → `204` → mobile clears local data and opens Login.

### Business Rules
1. Password is NFC-normalized (AUTH-02 `PasswordPolicy`) and must match → else `401 INVALID_CREDENTIALS`. Counts toward the per-phone login lockout (5 / 15 min → `429 LOGIN_LOCKED`).
2. In one transaction: delete `users` row; cascades remove `master_profiles`, `working_days`, `working_breaks`, `days_off`, `services`, `clients`, `appointments`, `online_bookings`, `devices`; `master_slugs.master_id` set to `NULL` (slugs stay reserved forever).
3. After commit: delete all refresh tokens and Redis keys of the user.
4. Phone can be registered again immediately.
5. Public endpoints for any of the master's slugs → `404 MASTER_NOT_FOUND`.
6. Log only `user_deleted` event with user id (no phone, no name).
7. Immediate and irreversible hard delete (D-46): no grace period, no restore, no data export; one confirmation in the app (UI-30).
8. Data remains only in encrypted database backups for ≤ 30 days (release-1 §8 rule 10, R1-06); the Privacy Policy states this period (Q-56).

### ✅ Acceptance Criteria
**Validation**
- [ ] When `password` is missing, then `400 VALIDATION_ERROR`.

**Core Logic**
- [ ] When deletion succeeds, then `204`; DB has no rows for the master in all 10 master-owned tables (`users`, `master_profiles`, `working_days`, `working_breaks`, `days_off`, `services`, `clients`, `appointments`, `online_bookings`, `devices`); only `master_slugs` rows with `master_id IS NULL` remain.
- [ ] When 5 wrong passwords are sent to `DELETE /v1/me` within 15 min, then the 6th → `429 LOGIN_LOCKED` and nothing is deleted.
- [ ] When deletion succeeds, then the refresh token → `401 INVALID_REFRESH_TOKEN`; the access token → `401 UNAUTHORIZED` on the next call (user not found).
- [ ] When the same phone requests OTP `registration` afterwards, then `202`.
- [ ] When `GET /v1/public/masters/{oldSlug}`, then `404 MASTER_NOT_FOUND`.

**Error Handling**
- [ ] When the password is wrong, then `401 INVALID_CREDENTIALS` and nothing is deleted.

**Security**
- [ ] A new account cannot take any slug of the deleted account (`409 SLUG_TAKEN`).
- [ ] Logs for the deletion contain no phone or names.

**API Contract**
- [ ] `204` has no body; errors validate against `ErrorResponse`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| DELETE | /v1/me | Yes |

### 📎 Dependencies
AUTH-02 (`PasswordPolicy`, lockout), PROFILE-02. Other tables exist from AUTH-00 baseline. Backup encryption and retention — R1-06 (Qabil).

### 🚫 Out of Scope
Data export; soft delete / restore; deletion requests from clients of the master; purging backups (they expire within 30 days).
