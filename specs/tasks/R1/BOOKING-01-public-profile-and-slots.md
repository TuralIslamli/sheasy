## 🎫 TASK: [BOOKING-01] Implement public master profile and free-slot engine

Owner: **Rufat** (senior) · Complexity: **L** · Security review: **Leyla** (public endpoint, data exposure)

### Context
Clients open `{WEB_DOMAIN}/<slug>` and must see only times that are really free by the master's working hours (D-31). The same engine is reused by booking creation (BOOKING-02) under a lock.

### Scope
- `GET /v1/public/masters/{slug}`, `GET /v1/public/masters/{slug}/slots`.
- `SlotEngine.freeSlots(master, service, localDate, now)` reusable component.
- Public rate limit and CORS.

### Flow
1. Web SSR: `GET /public/masters/aynur-nails` (cached 60 s) → name, sectors, services, `bookingAvailable`.
2. Browser: `GET /public/masters/aynur-nails/slots?serviceId=…&from=2026-12-02&to=2026-12-08` → 7 days with slots.

### Business Rules
1. Slug resolution: lower-case; current or historical slug → master; deleted (`master_id NULL`) or unknown → `404 MASTER_NOT_FOUND`. Response `slug` = current slug.
2. Readiness (release-1 §6.7): `bookingAvailable = displayName ≠ null ∧ ≥1 active service ∧ ≥1 working interval ∧ bookingEnabled`. If false → `services = []`, `displayName` may be null.
3. Profile exposes only: `slug, displayName, sectors, timezone, bookingAvailable, services[{id, name, durationMinutes, priceAmount, currency}]` (active, not deleted, sorted `createdAt` asc). Never phone, ids of users, counts, or clients.
4. Profile headers: `Cache-Control: public, max-age=60`. Slots: `Cache-Control: no-store`.
5. Slots params: `serviceId` (active, not deleted, of this master → else `404 SERVICE_NOT_FOUND`); `from` ≥ today (Asia/Baku) → else `400 VALIDATION_ERROR`; `to ≥ from`, `to − from ≤ 6` → else `400 VALIDATION_ERROR`. Master not ready → `409 BOOKING_UNAVAILABLE`.
6. Response: `days[]` — one entry per date in `[from, to]`, each with `slots[{startsAt (UTC Z), localTime (HH:mm)}]`; `horizonEndDate = today + 30`; `timezone = Asia/Baku`.
7. Algorithm (constants: step 15 min, lead time 60 min, horizon today..today+30; `b = bufferMinutes`; `d = service.durationMinutes`):
   1. Date outside horizon → no slots.
   2. Intervals of weekday(date); none → no slots.
   3. Blocking = master appointments with `status ≠ cancelled` intersecting the local day (any source, inside or outside working hours).
   4. For interval `[S, E)`: candidates `t = S + 15k` while `t + d ≤ E`.
   5. `t` free iff `t ≥ now + 60 min` and for every blocking `A`: not (`t < A.endsAt + b` and `A.startsAt < t + d + b`).
   6. Sorted unique.
8. Rate limit: 120 GET / min / IP across both endpoints → `429 RATE_LIMITED`. ⚠️ Assumption (Q-39).
9. CORS: allowed origins from config (`https://{WEB_DOMAIN}`).
10. ⚠️ Assumption (Q-38): step, lead time and horizon are constants in R1.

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

### ✅ Acceptance Criteria
**Validation**
- [ ] When `from` is yesterday, then `400 VALIDATION_ERROR` field `from`.
- [ ] When `to − from` = 7, then `400 VALIDATION_ERROR`.
- [ ] When `serviceId` is not a UUID, then `400 VALIDATION_ERROR`.

**Core Logic**
- [ ] Test vectors V1–V10 pass as unit tests of `SlotEngine` and V1, V5, V9 as API tests.
- [ ] When the slug is historical, then `200` and `slug` = current.
- [ ] When the master has no name, then `bookingAvailable = false`, `services = []`.
- [ ] When a range of 7 dates is requested, then `days` has 7 entries in order, including dates with empty `slots`.
- [ ] `startsAt` of slot `10:00` on 2026-12-02 = `2026-12-02T06:00:00Z`.

**Error Handling**
- [ ] When the slug is unknown or deleted, then `404 MASTER_NOT_FOUND`.
- [ ] When `serviceId` is inactive, deleted, or of another master, then `404 SERVICE_NOT_FOUND`.
- [ ] When `bookingEnabled = false`, then slots → `409 BOOKING_UNAVAILABLE`.
- [ ] When the 121st GET in a minute comes from one IP, then `429 RATE_LIMITED` with `Retry-After`.

**Security**
- [ ] Profile JSON contains only the fields in rule 3 (schema test with `additionalProperties: false` in test).
- [ ] Slots do not reveal why a time is unavailable (no client data, no appointment ids).
- [ ] Requests from a non-allowed origin get no CORS headers.

**API Contract**
- [ ] Responses validate against `PublicMaster`, `PublicSlotsResponse`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| GET | /v1/public/masters/{slug} | No |
| GET | /v1/public/masters/{slug}/slots | No |

### 📎 Dependencies
PROFILE-01, PROFILE-02, PROFILE-03, SERVICE-01, APPT-01.

### 🚫 Out of Scope
Booking creation (BOOKING-02); date exceptions; per-service buffers; multiple staff.
