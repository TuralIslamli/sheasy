## 🎫 TASK: [PROFILE-01] Implement current master, profile update and booking readiness

Owner: **Ilgar** (junior), review **Rufat** · Complexity: **M** · Updated 2026-11-29 (D-43, D-47)

### Context
Mobile needs one call to know who the master is, whether onboarding is done (D-20), and whether the public booking page is ready. Onboarding steps and Settings write the same profile.

### Scope
`GET /v1/me`, `PATCH /v1/me` (locale), `PATCH /v1/me/profile` (displayName, sectors, bookingEnabled, bufferMinutes, onboardingCompleted), computation of `bookingReadiness` and `publicUrl`.

### Flow
Onboarding: `PATCH /v1/me/profile {sectors}` → `PATCH {displayName}` → `PUT /v1/me/working-hours` (PROFILE-03) → `PATCH {onboardingCompleted: true}`. Each step may be skipped.

### Business Rules
1. `displayName`: trim, collapse internal spaces; `""` or `null` → stored `NULL`; otherwise 2–60 chars, regex `^[\p{L}][\p{L} .'-]*$`; else `400 VALIDATION_ERROR` (`field=displayName`).
2. `sectors`: 0–10 unique values from `manicure, hair_cut, hair_color, eyelash, cosmetology, massage, makeup, barber, tattoo, other`; duplicates or unknown → `400 VALIDATION_ERROR`. Replaces the whole set.
3. `bufferMinutes` ∈ {0, 5, 10, 15, 20, 30}; `bookingEnabled` boolean.
4. `onboardingCompleted`: only `true` accepted; first call sets `onboardingCompletedAt = now()`; later calls keep the original value; `false` → `400 VALIDATION_ERROR`.
5. `locale` (PATCH /v1/me) ∈ {az, ru, en}.
6. Empty body `{}` → `400 VALIDATION_ERROR`.
7. Setting `displayName` triggers slug auto-regeneration (implemented in PROFILE-02) — call the slug service in the same transaction.
8. `bookingReadiness.missing` in fixed order: `display_name` (name null), `services` (0 active non-deleted services), `working_hours` (no `working_days` row = no weekday with `isWorking=true`), `booking_disabled` (`bookingEnabled=false`); `ready = missing is empty`. Days off do not affect readiness (D-43).
9. `publicUrl = "https://" + WEB_DOMAIN + "/" + slug`; `WEB_DOMAIN` from config, production `sheasy.az` (D-47), e.g. `https://sheasy.az/aynur-nails`.
10. `subscriptionTier` is always `free` (D-25); no feature is limited by tier (D-45).

### ✅ Acceptance Criteria
**Validation**
- [ ] When `displayName` = `A`, then `400 VALIDATION_ERROR` field `displayName`; when `Aynur 2`, then `400 VALIDATION_ERROR`.
- [ ] When `sectors` = `["barber","barber"]` or `["chef"]`, then `400 VALIDATION_ERROR`.
- [ ] When `bufferMinutes` = 7, then `400 VALIDATION_ERROR`.
- [ ] When `onboardingCompleted` = false, then `400 VALIDATION_ERROR`.

**Core Logic**
- [ ] When `displayName` = `  Aynur   Məmmədova `, then `GET /v1/me` → `profile.displayName = "Aynur Məmmədova"`.
- [ ] When `displayName` = `""`, then `profile.displayName = null`.
- [ ] When a new master has no name, services or hours, then `bookingReadiness = {ready:false, missing:["display_name","services","working_hours"]}`.
- [ ] When all prerequisites are met and `bookingEnabled=false`, then `missing = ["booking_disabled"]`.
- [ ] When all prerequisites are met, then `ready = true`, `missing = []`.
- [ ] When `onboardingCompleted=true` is sent twice, then `onboardingCompletedAt` equals the first timestamp.
- [ ] When `PATCH /v1/me {locale:"ru"}`, then `GET /v1/me` → `locale = ru`.
- [ ] `publicUrl` equals `https://{WEB_DOMAIN}/{slug}` with the configured domain (`https://sheasy.az/<slug>` with `WEB_DOMAIN=sheasy.az`).
- [ ] When the only working weekday is covered by a day off this week, then `working_hours` is not in `missing`.

**Error Handling**
- [ ] When the body is `{}`, then `400 VALIDATION_ERROR`.
- [ ] Without Bearer → `401 UNAUTHORIZED`.

**Security**
- [ ] A master cannot read or change another master's profile (no id in path; token subject only).
- [ ] `displayName` is not logged.

**API Contract**
- [ ] Responses validate against `MeResponse`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| GET | /v1/me | Yes |
| PATCH | /v1/me | Yes |
| PATCH | /v1/me/profile | Yes |

### 📎 Dependencies
AUTH-02. PROFILE-02 (slug regeneration hook), PROFILE-03 and SERVICE-01 (readiness inputs) — readiness can be implemented with repository queries before those endpoints exist.

### 🚫 Out of Scope
Slug change (PROFILE-02); working hours (PROFILE-03); avatar upload; phone change; timezone change; account deletion (PROFILE-04).
