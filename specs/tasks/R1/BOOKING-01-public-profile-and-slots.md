## 🎫 TASK: [BOOKING-01] Implement public master profile and free-slot engine

Owner: **Rufat** (senior) · Complexity: **L** · Security review: **Leyla** (public endpoint, data exposure) · Updated 2026-11-29 (D-43, D-47, D-48)

### Context
Clients open `https://sheasy.az/<slug>` (`{WEB_DOMAIN}`, D-47) and must see only times that are really free by the master's schedule — working hours, breaks and days off (D-31, D-43). The same engine is reused by booking creation (BOOKING-02) under a lock.

### Scope
- `GET /v1/public/masters/{slug}`, `GET /v1/public/masters/{slug}/slots`.
- `SlotEngine.freeSlots(master, service, localDate, now)` reusable component.
- Public rate limit (per IP, plus a separate bucket for server-side web requests with `X-Internal-Key`) and CORS.
- `captchaRequired` flag in the public profile (Turnstile itself is verified in BOOKING-02).

### Flow
1. Web SSR: `GET /public/masters/aynur-nails` + `X-Internal-Key` (cached 60 s) → name, sectors, services, `bookingAvailable`, `captchaRequired`.
2. Browser: `GET /public/masters/aynur-nails/slots?serviceId=…&from=2026-12-02&to=2026-12-08` → 7 days with slots.

### Business Rules
1. Slug resolution: lower-case; current or historical slug → master; deleted (`business_id NULL`) or unknown → `404 MASTER_NOT_FOUND`. Response `slug` = current slug.
2. Readiness (release-1 §6.7): `bookingAvailable = displayName ≠ null ∧ contactPhone ≠ null ∧ ≥1 active service ∧ ≥1 weekday with isWorking=true ∧ bookingEnabled`. Days off do not affect readiness. If false → `services = []`, `displayName` may be null.
3. Profile exposes only: `slug, displayName, sectors, timezone, bookingAvailable, captchaRequired, services[{id, name, durationMinutes, priceAmount, currency}]` (active, not deleted, sorted `createdAt` asc). Never phone, ids of users, counts, clients, breaks, days off or labels. `captchaRequired` = config `BOOKING_CAPTCHA_ENABLED` (default `false`).
4. Profile headers: `Cache-Control: public, max-age=60`. Slots: `Cache-Control: no-store`.
5. Slots params: `serviceId` (active, not deleted, of this master → else `404 SERVICE_NOT_FOUND`); `from` ≥ today (Asia/Baku) → else `400 VALIDATION_ERROR`; `to ≥ from`, `to − from ≤ 6` → else `400 VALIDATION_ERROR`. Master not ready → `409 BOOKING_UNAVAILABLE`.
6. Response: `days[]` — one entry per date in `[from, to]`, each with `slots[{startsAt (UTC Z), localTime (HH:mm)}]`; `horizonEndDate = today + 30`; `timezone = Asia/Baku`.
7. Algorithm (release-1 §6.12; constants: step 15 min, lead time 60 min, horizon today..today+30; `b = bufferMinutes`; `d = service.durationMinutes`):
   1. Date outside horizon → no slots.
   2. Date inside any day-off range → no slots.
   3. Effective intervals = `ScheduleService.effectiveIntervals(master, date)` (PROFILE-05): working period of weekday(date) minus breaks; non-working weekday → no slots.
   4. Blocking = master appointments with `status ≠ cancelled` intersecting the local day (any source, inside or outside working hours).
   5. For each effective interval `[S, E)`: candidates `t = S + 15k` while `t + d ≤ E` (a service never spans a break).
   6. `t` free iff `t ≥ now + 60 min` and for every blocking `A`: not (`t < A.endsAt + b` and `A.startsAt < t + d + b`). No buffer around breaks.
   7. Sorted unique.
8. Rate limit L6: 120 GET / min / IP across both endpoints → `429 RATE_LIMITED` with `Retry-After`.
9. Server-side web requests (D-48): `GET /public/masters/{slug}` with header `X-Internal-Key` equal to config `WEB_INTERNAL_KEY` (constant-time compare) → counted in bucket `rl:public:get:internal` (600 / min for all such requests) instead of L6. Missing or wrong key → normal L6, no error, metric `internal_key_invalid_total` incremented when a wrong key is sent. The header value is never logged. Slots are always per-IP (called from the browser).
10. CORS: allowed origins from config `CORS_ALLOWED_ORIGINS` (prod `https://sheasy.az`); allowed headers `Content-Type, Idempotency-Key, X-Device-Id` (not `X-Internal-Key`).
11. Constants (step, lead time, horizon) are fixed in R1 (D-41).
12. The slots response never indicates why a date or time is unavailable (day off, break, booked, non-working).

Test vectors (date = Wednesday 2026-12-02, weekday 3; "now" = 2026-11-30 12:00 Baku unless stated):

| # | Working hours | Service | Buffer | Blocking appointments | Expected free `localTime` |
|---|---|---|---|---|---|
| V1 | 10:00–14:00 | 60 | 15 | 11:00–12:00 | 12:15, 12:30, 12:45, 13:00 |
| V2 | 10:00–14:00 | 60 | 0 | 11:00–12:00 | 10:00, 12:00, 12:15, 12:30, 12:45, 13:00 |
| V3 | 10:00–13:00, 14:00–18:00 | 90 | 0 | — | 10:00…11:30 (7) and 14:00…16:30 (11) |
| V4 | 10:00–14:00, now = 2026-12-02 10:20 | 30 | 0 | — | 11:30, 11:45, …, 13:30 (9) |
| V5 | 10:00–12:00 | 30 | 0 | 09:00–10:30 (manual, outside hours) | 10:30, 10:45, 11:00, 11:15, 11:30 |
| V6 | 10:00–12:00 | 30 | 0 | 10:00–11:00 **cancelled** | 10:00 … 11:30 (7) |
| V7 | 12:00–15:00 | 30 | 30 | 12:00–12:40 | 13:15, 13:30, …, 14:30 (6) |
| V8 | 10:00–19:00 | 480 | 0 | — | 10:00, 10:15, 10:30, 10:45, 11:00 |
| V9 | Wednesday day off | 30 | 0 | — | (empty) |
| V10 | 10:00–12:00, date = today + 31 | 30 | 0 | — | (empty) |
| V11 | 10:00–18:00, break 13:00–14:00 | 60 | 0 | — | 10:00…12:00 (9) and 14:00…17:00 (13) |
| V12 | 10:00–18:00, break 13:00–14:00 | 60 | 30 | 14:00–15:00 | 10:00…12:00 (9) and 15:30…17:00 (7) |
| V13 | 10:00–12:00, day off 2026-12-01..2026-12-03 | 30 | 0 | — | (empty) |
| V14 | 10:00–12:00, day off 2026-11-28..2026-12-01 (ends the day before) | 30 | 0 | — | 10:00 … 11:30 (7) |
| V15 | 10:00–14:00, break 12:00–12:15 | 120 | 0 | — | 10:00 |

### ✅ Acceptance Criteria
**Validation**
- [ ] When `from` is yesterday, then `400 VALIDATION_ERROR` field `from`.
- [ ] When `to − from` = 7, then `400 VALIDATION_ERROR`.
- [ ] When `serviceId` is not a UUID, then `400 VALIDATION_ERROR`.

**Core Logic**
- [ ] Test vectors V1–V15 pass as unit tests of `SlotEngine`, and V1, V5, V9, V11, V13 as API tests.
- [ ] When the master has a day off on a date, then `days[]` contains that date with `slots: []` and no other field differs from a fully booked date.
- [ ] When the slug is historical, then `200` and `slug` = current.
- [ ] When the master has no name, then `bookingAvailable = false`, `services = []`.
- [ ] When a range of 7 dates is requested, then `days` has 7 entries in order, including dates with empty `slots`.
- [ ] `startsAt` of slot `10:00` on 2026-12-02 = `2026-12-02T06:00:00Z`.

**Error Handling**
- [ ] When the slug is unknown or deleted, then `404 MASTER_NOT_FOUND`.
- [ ] When `serviceId` is inactive, deleted, or of another master, then `404 SERVICE_NOT_FOUND`.
- [ ] When `bookingEnabled = false`, then slots → `409 BOOKING_UNAVAILABLE`.
- [ ] When `contact_phone` is NULL (all else ready), then `GET /public/masters/{slug}` → `bookingAvailable = false`, `services = []`, and slots → `409 BOOKING_UNAVAILABLE` (D-56).
- [ ] When the 121st GET in a minute comes from one IP, then `429 RATE_LIMITED` with `Retry-After`.
- [ ] When 300 profile GETs in a minute come from one IP with a valid `X-Internal-Key`, then all are `200`; the 601st internal request in the minute → `429 RATE_LIMITED`.
- [ ] When `X-Internal-Key` is wrong, then the request is limited per IP (121st → `429`) and `internal_key_invalid_total` increases.

**Security**
- [ ] Profile JSON contains only the fields in rule 3 (schema test with `additionalProperties: false` in test).
- [ ] When `BOOKING_CAPTCHA_ENABLED=true`, then `captchaRequired = true`; default `false`.
- [ ] `X-Internal-Key` value never appears in logs (log-capture test); comparison is constant-time.
- [ ] Slots do not reveal why a time is unavailable (no client data, no appointment ids).
- [ ] Requests from a non-allowed origin get no CORS headers; a preflight asking for `X-Internal-Key` gets no `Access-Control-Allow-Headers` containing it.

**API Contract**
- [ ] Responses validate against `PublicMaster`, `PublicSlotsResponse`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| GET | /v1/public/masters/{slug} | No |
| GET | /v1/public/masters/{slug}/slots | No |

### 🔧 Notes from CLIENT-01 review (Rufat, 2026-12-02)
- First commit: remove the `GET /v1/public/masters/{slug}` stub from `TestEndpoints` (it silently shadows the real endpoint) and move its test to the real endpoint.

- Moved from PROFILE-05 (2026-12-02): slots of a date inside a day off are empty (`/v1/public/masters/{slug}/slots`); schema tests for `PublicMaster` / `PublicSlotsResponse`; public responses never reveal day-off dates, `label` or the reason a date has no slots (Leyla F-3 PROFILE-05).

### 📎 Dependencies
PROFILE-01, PROFILE-02, PROFILE-03, PROFILE-05 (`effectiveIntervals`), SERVICE-01, APPT-01. `WEB_INTERNAL_KEY` secret (R1-06).

### 🚫 Out of Scope
Booking creation and Turnstile verification (BOOKING-02); days-off CRUD (PROFILE-05); special hours on a date (Q-57); per-service buffers; multiple staff.
