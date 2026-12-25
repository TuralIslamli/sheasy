## 🎫 TASK: [PROFILE-03] Implement weekly working hours with breaks

Owner: **Ilgar** (junior), review **Rufat** · Complexity: **S** · Updated 2026-11-29 (D-43), 2026-12-22 (DOC-01: synced with the code — `businessId`, data-models §6.1–6.2, check order and `breakIndex`, OpenAPI 0.5.2)

### Context
Working hours define when clients can book online (D-31) and are set in onboarding «İş saatları» (D-20) and in Settings → «İş qrafiki». D-43: the schedule must be exact because clients book future days, so each working day can have breaks (e.g. lunch). Days off by date are a separate task (PROFILE-05).

### Scope
- `GET /v1/me/working-hours`, `PUT /v1/me/working-hours` (full replace of the week: working period + 0–3 breaks per weekday).
- Tables `working_days`, `working_breaks` (`specs/data-models.md` §6.1–6.2; keyed by `business_id`; created in the V1 baseline).
- `ScheduleService.weeklyIntervals(businessId, weekday)` → list of effective intervals (working period minus breaks), reused by PROFILE-05 and BOOKING-01. The business is the caller's (resolved from the membership by `BusinessContext`, PROFILE-06); no endpoint takes a business id.

### Flow
`PUT {days:[{weekday:1, isWorking:true, start:"10:00", end:"19:00", breaks:[{start:"13:00", end:"14:00"}]}, {weekday:7, isWorking:false, start:null, end:null, breaks:[]}, …]}` → `200` normalized 7-day schedule.

### Business Rules
1. `weekday` 1 (Monday) … 7 (Sunday); each weekday at most once → else `400 WORKING_HOURS_INVALID` `details.reason=duplicate_weekday`.
2. `isWorking=true` requires `start` and `end` → else `reason=hours_required`. `isWorking=false` requires `start=null`, `end=null`, `breaks=[]` → else `reason=hours_on_day_off`.
3. Times match `^([01][0-9]|2[0-3]):[0-5][0-9]$` → else `400 VALIDATION_ERROR`; minutes ∉ {00,15,30,45} → `reason=not_on_grid` (also for breaks, with `details.breakIndex`).
4. `start < end` and `end ≤ 23:45` → else `reason=start_not_before_end`.
5. Breaks: 0–3 per day → else `reason=too_many_breaks`. Each break `start < end` → else `reason=break_start_not_before_end`. Strictly inside the working period: `day.start < break.start` and `break.end < day.end` → else `reason=break_outside_hours`. After sorting by start, `prev.end ≤ next.start` → else `reason=break_overlap` (touching breaks are allowed and stored as two breaks).
6. Weekdays absent from `days` = non-working. Response always has 7 entries (weekday 1–7 sorted); non-working days as `{isWorking:false, start:null, end:null, breaks:[]}`; breaks sorted by `start`.
7. Replace is atomic (delete all `working_days` rows of the business, cascade breaks, insert) in one transaction under the per-business lock (`SELECT … FROM businesses WHERE id=? FOR UPDATE`).
8. Existing appointments are never changed (D-43). Listing appointments outside the new schedule is PROFILE-05 (`GET /v1/me/schedule-conflicts`).
9. All `WORKING_HOURS_INVALID` errors include `details.weekday` and `details.reason`; break errors also `details.breakIndex` = 0-based position of the break **after sorting the day's breaks by `start`** (not the position in the request; breaks with equal `start` keep their request order). Only the first error is returned. Check order: days in request order; per day — duplicate weekday → `hours_on_day_off` / `hours_required` → `not_on_grid` of the period (no `breakIndex`) → `start_not_before_end` → `too_many_breaks` → then each break in sorted order: `not_on_grid` → `break_start_not_before_end` → `break_outside_hours` → `break_overlap` (against the previous sorted break). Example: breaks sent as `[16:00–16:30, 13:00–14:00, 13:30–15:00]` → sorted `13:00, 13:30, 16:00` → `break_overlap` with `breakIndex = 1` (the `13:30–15:00` break).
10. New master: `GET` returns 7 non-working days.
11. `ScheduleService.weeklyIntervals` for `10:00–19:00` with breaks `13:00–14:00`, `16:00–16:30` returns `[10:00–13:00, 14:00–16:00, 16:30–19:00]`.
12. Free and paid tiers: same rules; no limits beyond rule 5 (D-45).

### ✅ Acceptance Criteria
**Validation**
- [ ] When `start = "10:10"`, then `400 WORKING_HOURS_INVALID` `reason=not_on_grid`, `weekday` set.
- [ ] When `start = "25:00"`, then `400 VALIDATION_ERROR` field `days[0].start`.
- [ ] When `start = "19:00", end = "10:00"`, then `400 WORKING_HOURS_INVALID` `reason=start_not_before_end`.
- [ ] When `end = "24:00"` or `"23:50"`, then `400` (`VALIDATION_ERROR` resp. `not_on_grid`); when `end = "23:45"`, then `200`.
- [ ] When Monday appears twice, then `reason=duplicate_weekday`.
- [ ] When `isWorking=true` and `start=null`, then `reason=hours_required`; when `isWorking=false` and `start="10:00"`, then `reason=hours_on_day_off`.
- [ ] When 4 breaks are sent for Monday, then `reason=too_many_breaks`.
- [ ] When hours `10:00–19:00` and break `10:00–11:00` or `18:00–19:00` or `09:00–10:30`, then `reason=break_outside_hours`, `breakIndex=0`.
- [ ] When breaks `13:00–14:00` and `13:30–15:00`, then `reason=break_overlap`, `breakIndex=1`.
- [ ] When breaks are sent as `[16:00–16:30, 13:00–14:00, 13:30–15:00]`, then `reason=break_overlap`, `breakIndex=1` (index after sorting by `start`).
- [ ] When break `14:00–13:00`, then `reason=break_start_not_before_end`.
- [ ] When `weekday = 8`, then `400 VALIDATION_ERROR`.

**Core Logic**
- [ ] When `PUT /v1/me/working-hours` succeeds with 5 working days and 2 breaks in total, then one `domain_events` row `working_hours.updated {workingDays: 5, breaks: 2}` exists (D-59).
- [ ] When `PUT` has only Monday–Saturday 10:00–19:00, then `GET` returns 7 days and Sunday is `{isWorking:false, start:null, end:null, breaks:[]}`.
- [ ] When breaks `16:00–16:30` and `13:00–14:00` are sent in this order, then they are returned sorted (`13:00` first).
- [ ] When breaks `13:00–14:00` and `14:00–14:30` are sent, then `200` and both are stored.
- [ ] When `PUT {days: []}`, then all days are non-working and `bookingReadiness.missing` contains `working_hours`.
- [ ] When a request fails validation, then the previous schedule is unchanged.
- [ ] Rule 11 vector passes as a unit test of `ScheduleService.weeklyIntervals`.
- [ ] When a scheduled appointment exists on Monday 18:00–19:00 and Monday becomes `10:00–17:00`, then the appointment is unchanged (`status=scheduled`, same times).

**Error Handling**
- [ ] Without Bearer → `401 UNAUTHORIZED`.

**Security**
- [ ] Schedule is read/written only for the caller's business (test with two masters).

**API Contract**
- [ ] Requests and responses validate against `WorkingHours` / `WorkingDay` / `WorkingBreak` in `specs/api.openapi.yaml` 0.9.1 (the current contract; these schemas are unchanged since 0.5.2).

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| GET | /v1/me/working-hours | Yes |
| PUT | /v1/me/working-hours | Yes |

### 📎 Dependencies
AUTH-01 (auth), PROFILE-06 (schema, `BusinessContext`). Unblocks PROFILE-05 and BOOKING-01 — do this first among Ilgar's tasks.

### 🚫 Out of Scope
Days off by date and schedule conflicts (PROFILE-05); special hours on a specific date (Q-57); overnight periods; more than one working period per day (use a break instead); per-service hours; buffers around breaks.
