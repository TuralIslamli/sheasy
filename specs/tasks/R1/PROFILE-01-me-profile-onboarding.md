## 🎫 TASK: [PROFILE-01] Implement current master, profile update and booking readiness

Owner: **Ilgar** (junior), review **Rufat** · Complexity: **M** · Updated 2026-11-29 (D-43, D-47, D-56 contact phone and email, D-59 business)

### Context
Mobile needs one call to know who the master is (email, sign-in methods), whether onboarding is done (D-20), and whether the public booking page is ready. Onboarding steps and Settings write the same profile. The "profile" is the master's business (`businesses`, D-59), resolved through `BusinessContext`.

### Scope
`GET /v1/me`, `PATCH /v1/me` (locale), `PATCH /v1/me/profile` (displayName, contactPhone, sectors, bookingEnabled, bufferMinutes, onboardingCompleted), computation of `bookingReadiness`, `publicUrl`, `signInMethods`.

### Flow
Onboarding: `PATCH /v1/me/profile {sectors}` → `PATCH {displayName, contactPhone}` → `PUT /v1/me/working-hours` (PROFILE-03) → `PATCH {onboardingCompleted: true}`. Each step may be skipped.

### Business Rules
1. `displayName`: `""` or `null` → stored `NULL`; otherwise the person-name rule of release-1 §6.11 rule 9 (D-123): NFC, collapse whitespace and trim, invisible character (`Cf`, Hangul fillers) → `400 VALIDATION_ERROR {field: displayName, code: format}`, 2–60 code points, regex `^[\p{L}][\p{L} .'-]*$`; else `400 VALIDATION_ERROR` (`field=displayName`). Brand tokens → `code: reserved` (release-1 §6.5 rule 1).
2. `contactPhone`: trim; `""` or `null` → stored `NULL`; otherwise `^\+994[0-9]{9}$` (any +994 number, no prefix list, not verified — D-56) → else `400 VALIDATION_ERROR` (`field=contactPhone`).
2a. `sectors`: 0–13 unique values from `manicure, hair_cut, hair_color, eyelash, cosmetology, massage, makeup, barber, tattoo, fitness, yoga, pilates, other`; duplicates or unknown → `400 VALIDATION_ERROR`. Replaces the whole set.
3. `bufferMinutes` ∈ {0, 5, 10, 15, 20, 30}; `bookingEnabled` boolean.
4. `onboardingCompleted`: only `true` accepted; first call sets `onboardingCompletedAt = now()`; later calls keep the original value; `false` → `400 VALIDATION_ERROR`.
5. `locale` (PATCH /v1/me) ∈ {az, ru, en}.
6. Empty body `{}` → `400 VALIDATION_ERROR`.
7. Setting `displayName` triggers slug auto-regeneration (implemented in PROFILE-02) — call the slug service in the same transaction.
8. `bookingReadiness.missing` in fixed order: `display_name` (name null), `contact_phone` (contact phone null, ⚠️ Q-67), `services` (0 active non-deleted services), `working_hours` (no `working_days` row = no weekday with `isWorking=true`), `booking_disabled` (`bookingEnabled=false`); `ready = missing is empty`. Days off do not affect readiness (D-43).
9. `publicUrl = "https://" + WEB_DOMAIN + "/" + slug`; `WEB_DOMAIN` from config, production `sheasy.az` (D-47), e.g. `https://sheasy.az/aynur-nails`.
10. `subscriptionTier` = `businesses.subscription_tier`, always `free` (D-25); no feature is limited by tier or entitlement (D-45).
11. `MeResponse`: `id` = user id; `email`, `emailIsPrivateRelay` from `users`; `signInMethods` = `["email"]` + `"google"` / `"apple"` for each `auth_identities` row (order email, google, apple); `locale` from `users`; `createdAt` = user creation; `profile` and `bookingReadiness` from the caller's business (`BusinessContext.currentBusinessId()`).
12. First `onboardingCompleted=true` writes `domain_events` `onboarding.completed {}` in the same transaction; later calls write nothing.

### ✅ Acceptance Criteria
**Validation**
- [ ] When `displayName` = `A`, then `400 VALIDATION_ERROR` field `displayName`; when `Aynur 2`, then `400 VALIDATION_ERROR`.
- [ ] When `contactPhone` = `+99450123456` or `0501234567`, then `400 VALIDATION_ERROR` field `contactPhone`.
- [ ] When `sectors` = `["barber","barber"]` or `["chef"]`, then `400 VALIDATION_ERROR`.
- [ ] When `bufferMinutes` = 7, then `400 VALIDATION_ERROR`.
- [ ] When `onboardingCompleted` = false, then `400 VALIDATION_ERROR`.

**Core Logic**
- [ ] When `displayName` = `  Aynur   Məmmədova `, then `GET /v1/me` → `profile.displayName = "Aynur Məmmədova"`.
- [ ] When `displayName` = `""`, then `profile.displayName = null`.
- [ ] When a new master has no name, phone, services or hours, then `bookingReadiness = {ready:false, missing:["display_name","contact_phone","services","working_hours"]}`.
- [ ] When `contactPhone` = `+994121234567` (landline), then `200` and `profile.contactPhone = "+994121234567"`; when `""`, then `null`.
- [ ] When all prerequisites except `contactPhone` are met, then `missing = ["contact_phone"]`.
- [ ] `GET /v1/me` for a user created by email with a linked Google identity → `signInMethods = ["email","google"]`; no `phoneNumber` field in the response.
- [ ] When `onboardingCompleted=true` is sent the first time, then one `domain_events` row `onboarding.completed` exists; after the second call still one.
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
- [ ] `displayName` and `contactPhone` are not logged unmasked (log-capture test).

**API Contract**
- [ ] Responses validate against `MeResponse`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| GET | /v1/me | Yes |
| PATCH | /v1/me | Yes |
| PATCH | /v1/me/profile | Yes |

### 📎 Dependencies
AUTH-01, PROFILE-06 (`BusinessContext`). PROFILE-02 (slug regeneration hook), PROFILE-03 and SERVICE-01 (readiness inputs) — readiness can be implemented with repository queries before those endpoints exist.

### 🚫 Out of Scope
Slug change (PROFILE-02); working hours (PROFILE-03); avatar upload; phone verification; email change (AUTH-03); timezone change; account deletion (PROFILE-04); members and roles (salon level, D-59).
