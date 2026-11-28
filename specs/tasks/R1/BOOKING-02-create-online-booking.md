## 🎫 TASK: [BOOKING-02] Implement online booking creation with anti-spam

Owner: **Rufat** (senior) · Complexity: **L** · Security review: **Leyla** (required, D-33)

### Context
A client books a free slot with name + phone, without OTP (D-33); the booking is confirmed immediately (D-31) and the master gets a push (D-32). Without OTP, abuse protection is by limits.

### Scope
`POST /v1/public/masters/{slug}/bookings`, idempotency, limits L1–L5, honeypot, consent storage, `online_bookings` row, publishing `booking.created` event after commit (consumed by NOTIFY-02).

### Flow
1. Validate body + headers → idempotency lookup → IP rate limit.
2. Transaction: lock master (`SELECT … FROM master_profiles WHERE id=? FOR UPDATE`) → readiness → service → `SlotEngine` check of `startsAt` → limits L1, L2, L3, L5 → find-or-create client → insert appointment (`source=online`, `status=scheduled`, snapshot) → insert `online_bookings` → commit.
3. After commit: publish `booking.created {appointmentId}`; store idempotent response; return `201`.

### Business Rules
1. Headers: `Idempotency-Key` UUID, `X-Device-Id` UUID → missing/invalid → `400 VALIDATION_ERROR`.
2. `clientName`: trim, collapse spaces, 2–60 chars, regex `^[\p{L}][\p{L} .'-]*$` (no digits, `@`, `/`, `:`) → `400 VALIDATION_ERROR`.
3. `clientPhone`: `^\+994[0-9]{9}$` → else `400 VALIDATION_ERROR`; operator prefix ∈ {10, 50, 51, 55, 60, 70, 77, 99} → else `400 PHONE_NOT_ALLOWED`.
4. `consentAccepted` must be `true` → `400 CONSENT_REQUIRED`. Store `consent_accepted_at = now()`, `privacy_policy_version` = config `PRIVACY_POLICY_VERSION`. ⚠️ Assumption (Q-41).
5. `website` (honeypot) non-empty → `422 BOOKING_REJECTED`; nothing stored; metric `booking_honeypot_total`.
6. Idempotency (Redis, 24 h): same key + same body hash → replay stored status and body; same key + different body → `409 IDEMPOTENCY_CONFLICT`; concurrent same key → the second waits ≤ 5 s for the first result, else `409 IDEMPOTENCY_CONFLICT`. Only `201` responses are stored.
7. Readiness false → `409 BOOKING_UNAVAILABLE`. Unknown slug → `404 MASTER_NOT_FOUND`. Service not active/deleted/foreign → `404 SERVICE_NOT_FOUND`.
8. `startsAt` must be one of `SlotEngine.freeSlots(master, service, localDate(startsAt), now)` → else `409 SLOT_UNAVAILABLE`.
9. Limits (⚠️ Assumption, Q-39), checked inside the transaction:
   - L1: count of appointments `source=online, status=scheduled, startsAt > now` for this master whose `online_bookings.client_phone = clientPhone` ≥ 2 → `429 BOOKING_LIMIT_REACHED` `details.limit=phone_per_master`.
   - L2: `online_bookings` with `client_phone` in last 24 h (all masters) ≥ 5 → `details.limit=phone_daily`.
   - L3: `online_bookings` with `device_hash` in last 24 h ≥ 5 → `details.limit=device_daily`.
   - L4: booking POSTs per IP: 10 / 60 min, 30 / 24 h (before the transaction, all attempts) → `429 RATE_LIMITED`.
   - L5: master online bookings in last 24 h ≥ 50 → `details.limit=master_daily`.
   - `429` includes `Retry-After` (seconds until the oldest counted item leaves the window; L1: 3600).
10. Client: find-or-create by phone (CLIENT-01). If client exists and its name ≠ `clientName` (case-insensitive, trimmed) → `appointments.booked_name = clientName`.
11. Appointment snapshot from service: `service_name`, `duration_minutes`, `price_amount`; `ends_at = starts_at + duration`.
12. `online_bookings`: `client_phone`, `ip_hash = HMAC(ip)`, `device_hash = HMAC(X-Device-Id)`, `locale`, consent fields.
13. Response `201 PublicBookingConfirmation`: `bookingId` = appointment id, `status=confirmed`, `master{displayName, phoneNumber}` (master's phone, ⚠️ Assumption Q-35), service snapshot, `startsAt`, `endsAt`, `localDate`, `localTime`, `clientName` (as entered).
14. Error responses never say whether the phone exists in the master's book.

### ✅ Acceptance Criteria
**Validation**
- [ ] When `Idempotency-Key` or `X-Device-Id` is missing, then `400 VALIDATION_ERROR`.
- [ ] When `clientName` = `A`, `Ali123`, or `http://x.az`, then `400 VALIDATION_ERROR` field `clientName`.
- [ ] When `clientPhone` = `+994121234567`, then `400 PHONE_NOT_ALLOWED`.
- [ ] When `consentAccepted` = false, then `400 CONSENT_REQUIRED`.

**Core Logic**
- [ ] When a free slot is booked, then `201`, `status = confirmed`; `GET /v1/appointments/{bookingId}` (master) shows `source = online`, `status = scheduled`, snapshot equals service.
- [ ] When the phone is new, then a client is created with `clientName`; when the phone exists as «Leyla» and `clientName` = «Aysel», then the client stays «Leyla» and `bookedName = "Aysel"`.
- [ ] When the request is replayed with the same `Idempotency-Key` and body, then the same `201` body is returned and only one appointment exists.
- [ ] When the booking is committed, then exactly one `booking.created` event with `appointmentId` is published.
- [ ] `online_bookings` row has non-null `ip_hash`, `device_hash`, `consent_accepted_at`, `privacy_policy_version`.

**Error Handling**
- [ ] When two requests for the same slot run concurrently (different phones), then one `201` and one `409 SLOT_UNAVAILABLE` (concurrency test with 10 parallel requests → exactly 1 `201`).
- [ ] When `startsAt` is off-grid (`10:05`) or inside lead time, then `409 SLOT_UNAVAILABLE`.
- [ ] When the master disabled booking, then `409 BOOKING_UNAVAILABLE`.
- [ ] When the same key is reused with another body, then `409 IDEMPOTENCY_CONFLICT`.
- [ ] When `website = "x"`, then `422 BOOKING_REJECTED` and no rows are created.
- [ ] When a phone has 2 future online bookings with the master, then the 3rd → `429 BOOKING_LIMIT_REACHED` `details.limit = phone_per_master`.
- [ ] When the 6th booking in 24 h comes from one phone (different masters), then `429` `phone_daily`; same for one `X-Device-Id` → `device_daily`.
- [ ] When the 11th POST in 60 min comes from one IP, then `429 RATE_LIMITED`.
- [ ] When a master has 50 online bookings in 24 h, then the 51st → `429` `master_daily`.

**Security**
- [ ] No raw IP or device id is stored (DB check: hashes are 64 hex chars).
- [ ] Logs contain no client name or phone (masked phone only).
- [ ] Response for a phone that exists in the book and for a new phone are identical in shape and status.
- [ ] Push failure (FCM down) does not change the `201` response.

**API Contract**
- [ ] Responses validate against `PublicBookingConfirmation`, `ErrorResponse`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| POST | /v1/public/masters/{slug}/bookings | No |

### 📎 Dependencies
BOOKING-01, CLIENT-01, APPT-01. NOTIFY-02 consumes the event. Privacy Policy published with a version (Q-41, Leyla + Fidan).

### 🚫 Out of Scope
OTP for clients; CAPTCHA; client cancel/reschedule link; SMS/email to the client; master block list; deposits/payments.
