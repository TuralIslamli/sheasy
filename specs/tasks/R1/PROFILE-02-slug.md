## 🎫 TASK: [PROFILE-02] Implement public slug generation, change and availability check

Owner: **Rufat** (senior) · Complexity: **M** · Security review: **Leyla** (impersonation / reuse) · Updated 2026-11-29 (D-48)

### Context
The slug is the master's public booking link `{WEB_DOMAIN}/<slug>` (D-29). It must be readable, stable once shared, and never hijackable by another master.

### Scope
Random slug at account creation (called from `AccountCreationService`, AUTH-01), regeneration from name (called from PROFILE-01), `PUT /v1/me/profile/slug`, `GET /v1/me/profile/slug-availability`, resolution of historical slugs for public endpoints.

### Flow
Register → `usta-k3f9x2` → master sets name «Aynur Məmmədova» → `aynur-memmedova` → master changes to `aynur-nails` → old slugs still resolve to the master.

### Business Rules
1. Format after lower-casing: 3–30 chars, `^[a-z0-9](?:[a-z0-9]|-(?!-)){1,28}[a-z0-9]$` → else `400 SLUG_INVALID`.
2. Reserved list → `400 SLUG_RESERVED`: `az, ru, en, api, app, www, admin, root, blog, legal, privacy, terms, support, help, faq, about, contact, pricing, qiymet, tseny, login, logout, register, signup, signin, account, settings, booking, book, bookings, master, masters, usta, sheasy, static, assets, public, images, img, cdn, mail, status, docs, dashboard, null, undefined, birbank, kapitalbank, kapital, official, rasmi`; and any slug starting with `sheasy-` or `support-` (anti-impersonation, D-48).
3. Uniqueness across all rows of `business_slugs` (current and historical, including `business_id IS NULL`) → `409 SLUG_TAKEN`. A master may switch back to one of their own historical slugs (allowed, counts as a change).
4. Random slug: `usta-` + 6 chars from `[a-z0-9]` (SecureRandom); retry on collision up to 5 times. `source='random'`.
5. Name regeneration: only if `slug_customized=false` and current slug matches `^usta-[a-z0-9]{6}$`. Transliteration: AZ `ə→e, ı→i, İ→i, ö→o, ü→u, ş→s, ç→c, ğ→g`; RU `а→a б→b в→v г→g д→d е→e ё→yo ж→zh з→z и→i й→y к→k л→l м→m н→n о→o п→p р→r с→s т→t у→u ф→f х→kh ц→ts ч→ch ш→sh щ→shch ъ→'' ы→y ь→'' э→e ю→yu я→ya`; lower-case; other chars → `-`; collapse `-`; trim `-`; cut to 30 (trim trailing `-`). If invalid/reserved/taken → try `base-2` … `base-99` (base cut so total ≤ 30); if all taken → keep current slug. `source='name'`. Does not count as a manual change; `slug_customized` stays `false`.
6. Manual change: `PUT {slug}` → `source='manual'`, `slug_customized=true`; equal to current → `200` no-op, not counted. Max 3 manual changes per rolling 30 days → `429 SLUG_CHANGE_LIMIT` with `Retry-After` = seconds until the oldest of the 3 is older than 30 days.
7. Availability: `GET ?slug=` → `{slug (normalized), available, reason}` with `reason ∈ {invalid, reserved, taken, null}`; caller's current slug → `available=true, reason=null`. Rate limit 30/min/user → `429 RATE_LIMITED`.
8. Resolution for public endpoints: `lower(slug)` → `business_slugs` → `business_id`; NULL or missing → `404 MASTER_NOT_FOUND`. Public response carries the current slug.
9. Slug changes and booking writes take the per-business lock (`businesses` row `FOR UPDATE`).

### ✅ Acceptance Criteria
**Validation**
- [ ] When slug = `ab`, `-aynur`, `aynur-`, `ay--nur`, `aynur_1`, 31 chars, then `400 SLUG_INVALID`.
- [ ] When slug = `Aynur-Nails`, then it is stored as `aynur-nails`.
- [ ] When slug = `blog` or `usta`, then `400 SLUG_RESERVED`.
- [ ] When slug = `kapitalbank`, `rasmi`, `sheasy-support` or `support-team`, then `400 SLUG_RESERVED`; availability returns `reason=reserved`.
- [ ] When `displayName` = «Sheasy Team», then auto-regeneration keeps the random slug (`sheasy-team` is reserved by prefix).

**Core Logic**
- [ ] When a manual slug change succeeds, then one `domain_events` row `slug.changed {}` exists for the business (D-59); auto-regeneration from the name writes no event.
- [ ] When displayName «Aynur Məmmədova» is set on a fresh account, then slug becomes `aynur-memmedova`.
- [ ] When displayName «Айнур Мамедова» is set, then slug becomes `aynur-mamedova`.
- [ ] When another master already has `aynur-memmedova`, then the new master gets `aynur-memmedova-2`.
- [ ] When displayName is changed again after a name-based slug exists, then the slug does not change.
- [ ] When displayName = «Əə» (transliterates to `ee`, < 3 chars), then the random slug is kept.
- [ ] When the master changes slug to `aynur-nails`, then `GET /v1/public/masters/aynur-memmedova` returns `slug = aynur-nails`.
- [ ] When availability is checked for the caller's own current slug, then `available = true`.

**Error Handling**
- [ ] When a slug used by another master (current or historical) is requested, then `409 SLUG_TAKEN`; availability → `available=false, reason=taken`.
- [ ] When a slug of a deleted account is requested, then `409 SLUG_TAKEN`.
- [ ] When a 4th manual change is made within 30 days, then `429 SLUG_CHANGE_LIMIT` with `Retry-After`.
- [ ] When availability is called 31 times in a minute, then `429 RATE_LIMITED`.

**Security**
- [ ] A historical slug is never assigned to another master (test: master A changes slug, master B requests the old one → `409 SLUG_TAKEN`).
- [ ] Two concurrent `PUT` with the same new slug from two masters → exactly one `200`, one `409 SLUG_TAKEN`.

**API Contract**
- [ ] Responses validate against `MeResponse`, `SlugAvailabilityResponse`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| PUT | /v1/me/profile/slug | Yes |
| GET | /v1/me/profile/slug-availability | Yes |

### 📎 Dependencies
AUTH-01 (account creation calls random slug), PROFILE-06 (schema), PROFILE-01 (name hook).

### 🚫 Out of Scope
Web redirect from old slug (UI-10); custom domains; QR codes.
