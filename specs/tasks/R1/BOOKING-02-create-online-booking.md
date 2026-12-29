## 🎫 TASK: [BOOKING-02] Implement online booking creation with anti-spam

Owner: **Rufat** (senior) · Complexity: **L** · Security review: **Leyla** (required, D-33) · Updated 2026-11-29 (D-43, D-44, D-48, D-56 contact phone, D-59 business)

### Context
A client books a free slot with name + phone, without OTP (D-33); the booking is confirmed immediately (D-31) and the master gets a push (D-32). Without OTP, abuse protection is by limits; D-48 tightened them, unified the public answer, moved the client phone to a hash, and requires Cloudflare Turnstile to be built in but switched off. The client never cancels or reschedules by themselves (D-44).

### Scope
`POST /v1/public/masters/{slug}/bookings`, idempotency, limits L1–L5 and L7, honeypot, Turnstile verification behind `BOOKING_CAPTCHA_ENABLED`, consent storage, `online_bookings` row, publishing `booking.created` event after commit (consumed by NOTIFY-02).

### Flow
1. Validate headers + body → idempotency lookup (replay returns here) → L4 (IP) → Turnstile (only if enabled).
2. Transaction: lock master (`SELECT … FROM businesses WHERE id=? FOR UPDATE`) → readiness → service → `SlotEngine` check of `startsAt` (working hours, breaks, days off, appointments) → limits L1, L2, L3, L5, L7 → find-or-create client → insert appointment (`source=online`, `status=scheduled`, snapshot) → insert `online_bookings` → commit.
3. After commit: publish `booking.created {appointmentId}`; store idempotent response; return `201`.

### Business Rules
1. Headers: `Idempotency-Key` UUID, `X-Device-Id` UUID → missing/invalid → `400 VALIDATION_ERROR`.
2. `clientName` (updated 2026-12-23, DOC-04; D-139, D-140, D-141, D-154): required (missing or `null` → `400 VALIDATION_ERROR {field: clientName, code: required}`); the client-name rule of release-1 §6.11 rule 9b — NFC, whitespace collapsed and trimmed, apostrophes → `'`; any visible characters (letters, digits, brackets, punctuation, emoji); an invisible character (U+200D only between two emoji, tag characters only in the flags of England, Scotland and Wales), five combining marks in a row, a lone surrogate or no visible character → `code: format`; fewer than 2 visible characters → `code: too_short`; more than 60 code points → `code: too_long`. Then rule 9c of this page: after NFKC, `://`, `www.` (any case), `@` or 7 or more decimal digits with only whitespace or dashes between them → `code: format`. There is no `pattern` code for a client name. (The older letters-only regex of D-123 is replaced.)
3. `clientPhone`: `^\+994[0-9]{9}$` → else `400 VALIDATION_ERROR`; the 2 digits after `+994` must be in config `ALLOWED_MOBILE_PREFIXES` (default `10,50,51,55,60,70,77,99`) → else `400 PHONE_NOT_ALLOWED`.
4. `consentAccepted` must be `true` → `400 CONSENT_REQUIRED`. Store `consent_accepted_at = now()`, `privacy_policy_version` = config `PRIVACY_POLICY_VERSION`, `locale` = request `locale` (language of the consent text shown; one version id covers AZ/RU/EN).
5. `website` (honeypot) non-empty → `422 BOOKING_REJECTED`; nothing stored; metric `booking_honeypot_total`.
6. Idempotency (Redis, 24 h): same key + same body hash → replay stored status and body (no limits, no captcha re-check); same key + different body → `409 IDEMPOTENCY_CONFLICT`; concurrent same key → the second waits ≤ 5 s for the first result, else `409 IDEMPOTENCY_CONFLICT`. Only `201` responses are stored. The body hash excludes `captchaToken`.
7. Turnstile (D-48): if `BOOKING_CAPTCHA_ENABLED=false` (default) → `captchaToken` ignored. If `true` → `captchaToken` required; server POSTs to `https://challenges.cloudflare.com/turnstile/v0/siteverify` with `secret = TURNSTILE_SECRET_KEY` and `response = captchaToken` (no IP sent), timeout 3 s. Missing token, `success=false`, timeout or any error → `400 CAPTCHA_INVALID` (fail closed, ⚠️ Assumption Q-60 b); log event `captcha_verify_error` for timeout/error (no token in log).
8. Readiness false → `409 BOOKING_UNAVAILABLE`. Unknown slug → `404 MASTER_NOT_FOUND`. Service not active/deleted/foreign → `404 SERVICE_NOT_FOUND`.
9. `startsAt` must be one of `SlotEngine.freeSlots(master, service, localDate(startsAt), now)` computed under the lock (includes breaks and days off, BOOKING-01) → else `409 SLOT_UNAVAILABLE`.
10. Limits (release-1 §6.13; the numbers are defaults of server settings, L4 and L7 updated 23.12.2026, TECH-137), `phoneHash = HMAC-SHA256(HMAC_SECRET, clientPhone)`, `ipHash`, `deviceHash` likewise:
    - L1: `online_bookings` with this `business_id` and `client_phone_hash = phoneHash` whose appointment has `status = scheduled` and `starts_at > now` ≥ 2.
    - L2: `online_bookings` with `client_phone_hash = phoneHash`, `created_at > now − 24 h` (all masters) ≥ 5.
    - L3: `online_bookings` with `device_hash = deviceHash`, last 24 h ≥ 5.
    - L4: booking POSTs per IP: 30 / 60 min and 100 / 24 h, counted for all attempts before the transaction (Redis). An attempt refused by the hourly limit does not spend the daily one.
    - L5: `online_bookings` of this master, last 24 h ≥ **20**; on reaching it log `WARN booking_master_daily_limit {masterId}` (once per master per 24 h) for the team alert.
    - L7: `online_bookings` of this master with `ip_hash = ipHash`, last 24 h ≥ **8**.
11. **Unified answer** for L1, L2, L3, L4, L5, L7: `429 BOOKING_LIMIT_REACHED`, body `{code, message: "Booking limit reached", traceId}` — **no `details`** — and `Retry-After: 3600`. The limit id goes only to the log (`limit=L1…L7`, no phone) and metric `booking_limit_total{limit}`.
12. Client: find-or-create by phone (CLIENT-01). If client exists and its name ≠ `clientName` (case-insensitive, trimmed) → `appointments.booked_name = clientName`.
13. Appointment snapshot from service: `service_name`, `duration_minutes`, `price_amount`; `ends_at = starts_at + duration`.
14. `online_bookings`: `client_phone_hash`, `ip_hash`, `device_hash`, `locale`, consent fields. **No raw client phone** in this table (raw phone only in the master's `clients` row).
15. Response `201 PublicBookingConfirmation`: `bookingId` = appointment id, `status=confirmed`, `master{displayName, phoneNumber}` with `phoneNumber` = `businesses.contact_phone` (never null: readiness requires it, D-56; the client calls this number to cancel or reschedule — D-44), service snapshot, `startsAt`, `endsAt`, `localDate`, `localTime`, `clientName` (as entered).
16. There is no endpoint, token or link for the client to cancel or reschedule (D-44).
17. Error responses never say whether the phone exists in the master's book or which limit was hit.
18. Client IP is taken per AUTH-00 rule 8 (trusted proxy).

### ✅ Acceptance Criteria
**Validation**
- [ ] When `Idempotency-Key` or `X-Device-Id` is missing, then `400 VALIDATION_ERROR`.
- [ ] When `clientName` = `A`, `Ali123`, or `http://x.az`, then `400 VALIDATION_ERROR` field `clientName`.
- [ ] When `clientPhone` = `+994121234567`, then `400 PHONE_NOT_ALLOWED`; when `ALLOWED_MOBILE_PREFIXES` is changed in config to include `12`, then the same phone → `201` without code change.
- [ ] When `consentAccepted` = false, then `400 CONSENT_REQUIRED`.

**Core Logic**
- [ ] When a booking is created, then one `domain_events` row `booking.created {source: "online", durationMinutes, leadTimeMinutes}` with `entity_id` = appointment id and `actor_user_id = NULL` exists in the same transaction; no client data in `properties` (D-59).
- [ ] When the business has `contact_phone = NULL`, then `409 BOOKING_UNAVAILABLE` (readiness `contact_phone`).
- [ ] When a free slot is booked, then `201`, `status = confirmed`; `GET /v1/appointments/{bookingId}` (master) shows `source = online`, `status = scheduled`, snapshot equals service.
- [ ] When the phone is new, then a client is created with `clientName`; when the phone exists as «Leyla» and `clientName` = «Aysel», then the client stays «Leyla» and `bookedName = "Aysel"`.
- [ ] When the request is replayed with the same `Idempotency-Key` and body, then the same `201` body is returned and only one appointment exists.
- [ ] When the booking is committed, then exactly one `booking.created` event with `appointmentId` is published.
- [ ] `online_bookings` row has non-null `client_phone_hash`, `ip_hash`, `device_hash`, `consent_accepted_at`, `privacy_policy_version`, `locale`.
- [ ] When `startsAt` falls inside a break or on a day off of the master, then `409 SLOT_UNAVAILABLE`.
- [ ] The `201` body has `master.phoneNumber` and no cancel / reschedule URL or token.

**Error Handling**
- [ ] When two requests for the same slot run concurrently (different phones), then one `201` and one `409 SLOT_UNAVAILABLE` (concurrency test with 10 parallel requests → exactly 1 `201`).
- [ ] When `startsAt` is off-grid (`10:05`) or inside lead time, then `409 SLOT_UNAVAILABLE`.
- [ ] When the master disabled booking, then `409 BOOKING_UNAVAILABLE`.
- [ ] When the same key is reused with another body, then `409 IDEMPOTENCY_CONFLICT`.
- [ ] When `website = "x"`, then `422 BOOKING_REJECTED` and no rows are created.
- [ ] When a phone has 2 future online bookings with the master, then the 3rd → `429 BOOKING_LIMIT_REACHED`.
- [ ] When the 6th booking in 24 h comes from one phone (different masters), then `429 BOOKING_LIMIT_REACHED`; same for one `X-Device-Id`.
- [ ] When the 31st POST in 60 min comes from one IP, then `429 BOOKING_LIMIT_REACHED`.
- [ ] When a master has 20 online bookings in 24 h, then the 21st → `429 BOOKING_LIMIT_REACHED` and one `booking_master_daily_limit` WARN is logged.
- [ ] When one IP (different phones and device ids) made 8 bookings with one master in 24 h, then the 9th with that master → `429 BOOKING_LIMIT_REACHED`, and a booking from the same IP with another master → `201`.
- [ ] For each of L1, L2, L3, L4, L5, L7 the response body has no `details` key, `code = BOOKING_LIMIT_REACHED`, `Retry-After = 3600`, and bodies are identical except `traceId` (parameterized test).
- [ ] When `BOOKING_CAPTCHA_ENABLED=true` and `captchaToken` is missing → `400 CAPTCHA_INVALID`; siteverify mocked `success=false` → `400 CAPTCHA_INVALID`; siteverify times out (> 3 s) → `400 CAPTCHA_INVALID` and `captcha_verify_error` logged; siteverify `success=true` → `201`.
- [ ] When `BOOKING_CAPTCHA_ENABLED=false`, then a request with any or no `captchaToken` → `201` and siteverify is never called.
- [ ] When a request is replayed by `Idempotency-Key` while captcha is enabled, then the stored `201` is returned without calling siteverify.

**Security**
- [ ] No raw IP, device id or client phone is stored in `online_bookings` (DB check: hash columns are 64 hex chars; no column contains `+994`).
- [ ] Logs contain no client name, phone (not even masked), `captchaToken` or `X-Device-Id` (log-capture test); limit logs contain only `limit=L…`, master id and `traceId`.
- [ ] Response for a phone that exists in the book and for a new phone are identical in shape and status.
- [ ] Push failure (FCM down) does not change the `201` response.
- [ ] `TURNSTILE_SECRET_KEY` only from env; app starts without it when the flag is `false` and fails to start when the flag is `true` and the key is missing.

**API Contract**
- [ ] Responses validate against `PublicBookingConfirmation`, `ErrorResponse` (OpenAPI 0.4.0).

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| POST | /v1/public/masters/{slug}/bookings | No |

### 🔧 Notes from reviews
- Moved from PROFILE-05 (2026-12-02): BOOKING-02 takes the same per-business lock before the slot check and calls `ScheduleService.effectiveIntervals` after it, in one transaction; concurrency test «day off vs online booking», 20 runs (Leyla F-3 PROFILE-05).

- Leyla F-5 (BOOKING-01 review): re-check master readiness (`bookingAvailable`) under the per-business lock before creating the booking.

- D-80 (Idrak, BOOKING-01 QA): the slot engine takes appointments that overlap day D **including their buffer** (a booking yesterday 23:00–23:50 with buffer 30 blocks today 00:00–00:20); fix it in the shared engine here, with a test.

### 📎 Dependencies
BOOKING-01, PROFILE-05, CLIENT-01, APPT-01. NOTIFY-02 consumes the event. Privacy Policy published with a version (Q-56). Cloudflare account + Turnstile keys (Tural, D-39; R1-06 Qabil) — needed only to switch the flag on; development uses Cloudflare's public test keys.

### 🚫 Out of Scope
OTP for clients; client cancel/reschedule link (D-44); SMS/email to the client; master block list; deposits/payments; showing which limit was hit.
