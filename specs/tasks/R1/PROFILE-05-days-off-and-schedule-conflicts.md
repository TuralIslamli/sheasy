## 🎫 TASK: [PROFILE-05] Implement days off (date exceptions) and schedule conflicts

Owner: **Rufat** (senior) · Complexity: **M** · New 2026-11-29 (D-43) · Updated 2026-12-22 (TECH-16: PATCH `endDate < today`, `from ≤ today + 365`, exact error codes, OpenAPI 0.5.2)

### Context
D-43: clients book future dates, so the master must be able to mark non-working dates — a single day or a range («Məzuniyyət») — and online slots must respect them. When the schedule changes, existing appointments are never cancelled automatically; the master sees which appointments now fall outside the schedule and decides (call, move, cancel). Rufat owns it because `ScheduleService.effectiveIntervals(date)` is the input of the slot engine (BOOKING-01).

### Scope
- `GET /v1/me/days-off`, `POST /v1/me/days-off`, `PATCH /v1/me/days-off/{dayOffId}`, `DELETE /v1/me/days-off/{dayOffId}`.
- `GET /v1/me/schedule-conflicts?from&to`.
- `ScheduleService.effectiveIntervals(masterId, localDate)` = none if the date is in a day off, else `weeklyIntervals` (PROFILE-03).
- Table `days_off` (`specs/data-models.md` §4.3).

### Flow
1. `POST /v1/me/days-off {startDate:"2026-12-20", endDate:"2027-01-05", label:"Məzuniyyət"}` → `201 DayOff`.
2. Mobile: `GET /v1/me/schedule-conflicts?from=2026-12-20&to=2027-01-05` → `200 {from, to, total, items[]}` → conflicts sheet.
3. After `PUT /v1/me/working-hours` (PROFILE-03) mobile calls `GET /v1/me/schedule-conflicts` (default range).

### Business Rules
1. Dates are local `Asia/Baku` dates; `today` = current local date in Asia/Baku.
2. Create: `startDate ≥ today` → else `400 DAY_OFF_INVALID` `reason=start_in_past`; `endDate ≥ startDate` → else `reason=end_before_start`; `endDate − startDate ≤ 365` days → else `reason=too_long`; `endDate ≤ today + 365` → else `reason=beyond_horizon`. Checked in this order.
3. `label`: trimmed, 0–60 chars, empty → `null`; > 60 → `400 VALIDATION_ERROR`. Visible only to the master; never logged; never in public endpoints.
4. Overlap: no two ranges of one master share a date (inclusive). Adjacent ranges (`endDate + 1 = other.startDate`) are allowed. Overlap → `409 DAY_OFF_OVERLAP` `details.conflictingDayOffId`. For `PATCH` the edited range itself is excluded from the check.
5. Technical cap (not commercial, D-45): ≤ 100 ranges with `endDate ≥ today` per master → the 101st → `422 DAY_OFF_LIMIT`.
6. `PATCH` (`minProperties: 1`): resulting range must pass rule 2, except that a `startDate` already `< today` may stay if not changed (ongoing range); setting a new `startDate < today` → `reason=start_in_past`. `endDate` may be set before today as long as `endDate ≥ startDate` (an ongoing range ended early): `200`, the range then has `endDate < today`, so it disappears from `GET` and later `PATCH` / `DELETE` of it → `404 NOT_FOUND` (rule 7); the dates from `endDate + 1` on follow the weekly schedule again. The app ends a day off with `DELETE` (rule 8, UI-31); `PATCH` with a past `endDate` is not offered in the UI. `PATCH {}` → `400 VALIDATION_ERROR`.
7. `GET` returns ranges with `endDate ≥ today`, sorted by `startDate` asc. Ranges with `endDate < today`, unknown ids and ids of another master → `404 NOT_FOUND` for `PATCH`/`DELETE`.
8. `DELETE` of a future or ongoing range → `204`; from today on the weekly schedule applies again.
9. All writes take the per-business lock (`SELECT … FROM businesses WHERE id=? FOR UPDATE`) so a concurrent online booking sees either the old or the new set of days off.
10. Days off never change, cancel or move appointments (D-43), and never send push or messages (D-32).
11. `effectiveIntervals(date)`: date inside any range → `[]`; else `weeklyIntervals(weekday(date))`.
12. Schedule conflicts (release-1 §6.9.3): params `from` (default today), `to` (default today + 365). Checked in this order, each → `400 VALIDATION_ERROR` with one `details.fields` entry: `from < today` → `{field: from, code: min}`; `from > today + 365` → `{field: from, code: max}` (Leyla F-2: same horizon as `to`, keeps the date arithmetic far from the maximum date); `to < from` → `{field: to, code: min}`; `to − from > 365` → `{field: to, code: max}`. Conflict = appointment with `status = scheduled`, `startsAt ≥ now`, local start date `D ∈ [from, to]`, and either `D` is inside a day off (`reason = day_off`) or `[startsAt, endsAt)` is not fully inside one interval of `effectiveIntervals(D)` (`reason = outside_working_hours`). Any source.
13. Conflicts response: `from`, `to` (effective values), `total` (all conflicts), `items` = first 100 by `startsAt` asc; each item: `appointmentId, startsAt, endsAt, localDate, localTime, serviceName, source, client{id, name, phoneNumber}, reason`. Header `Cache-Control: no-store`.
14. Cancelled, completed, no_show and past (`startsAt < now`) appointments are never conflicts.
15. Manual appointment create/edit on a day off is not blocked and has no warning (APPT-01 unchanged).

Test vectors for conflicts (master: Mon–Fri 10:00–18:00 with break 13:00–14:00; Sat, Sun non-working; day off 2026-12-24..2026-12-26; now = 2026-12-01 09:00 Baku):

| # | Appointment (scheduled unless stated) | Expected |
|---|---|---|
| C1 | Thu 2026-12-24 11:00–12:00 | conflict, `day_off` |
| C2 | Wed 2026-12-02 12:30–13:30 | conflict, `outside_working_hours` (overlaps break) |
| C3 | Wed 2026-12-02 17:30–18:30 | conflict, `outside_working_hours` (after end) |
| C4 | Sat 2026-12-05 11:00–12:00 | conflict, `outside_working_hours` (non-working weekday) |
| C5 | Wed 2026-12-02 14:00–15:00 | no conflict |
| C6 | Thu 2026-12-24 11:00–12:00, **cancelled** | no conflict |
| C7 | Mon 2026-11-30 11:00–12:00 (past) | no conflict |
| C8 | Sat 2026-12-26 11:00 (day off and non-working weekday) | conflict, `day_off` (day off wins) |

### ⚠️ Discrepancies / Open Questions
- Q-57 (Nigar): special working hours on a single date are not in R1 — only full non-working dates.
- Q-59 (Nigar): conflicts include manual appointments created on purpose outside hours; no "dismiss".

### ✅ Acceptance Criteria
**Validation**
- [ ] When `startDate` = yesterday, then `400 DAY_OFF_INVALID` `details.reason = start_in_past`.
- [ ] When `endDate < startDate`, then `reason = end_before_start`.
- [ ] When `endDate − startDate = 366`, then `reason = too_long`; when `= 365` (and within horizon), then `201`.
- [ ] When `endDate = today + 366`, then `reason = beyond_horizon`.
- [ ] When `label` has 61 chars, then `400 VALIDATION_ERROR` field `label`; when `label = "   "`, then `201` with `label = null`.
- [ ] When `startDate = "2026-13-01"`, then `400 VALIDATION_ERROR`.
- [ ] When conflicts `from` = yesterday, then `400 VALIDATION_ERROR {field: from, code: min}`; when `from` = today + 366, then `{field: from, code: max}`; when `from` = today + 365 and `to` is omitted, then `200` (default `to` = today + 365 = `from`); when `to < from`, then `{field: to, code: min}`; when `to − from = 366`, then `{field: to, code: max}`.
- [ ] When an ongoing range (`startDate` = 3 days ago, `endDate` = today + 5) is patched with `{endDate: yesterday}`, then `200`; afterwards it is absent from `GET`, `PATCH`/`DELETE` of it → `404 NOT_FOUND`, and `effectiveIntervals(today)` returns the weekly intervals.

**Core Logic**
- [ ] When a day off 2026-12-20..2027-01-05 is created, then one `domain_events` row `day_off.created {days: 17}` with `entity_id` = day off id exists; `label` is not in `properties` (D-59).
- [ ] When a single day `2026-12-31..2026-12-31` is created, then `201` and `GET /v1/me/days-off` contains it.
- [ ] When ranges `12-20..12-25` and `12-26..12-31` are created, then both `201` (adjacent allowed).
- [ ] When a range ended yesterday, then it is absent from `GET` and `PATCH`/`DELETE` → `404 NOT_FOUND`.
- [ ] When an ongoing range (`startDate` = 3 days ago) is patched with `{endDate: today + 2}` only, then `200`.
- [ ] When an ongoing range is deleted, then `204` and `effectiveIntervals(today)` returns the weekly intervals.
- [ ] `effectiveIntervals` returns `[]` for every date inside a range and the weekly intervals for the day before and after (unit test).
- [ ] Test vectors C1–C8 pass as API tests of `GET /v1/me/schedule-conflicts?from=2026-12-01&to=2026-12-31` (`total = 5`: C1, C2, C3, C4, C8).
- [ ] When 120 conflicts exist, then `total = 120` and `items` has 100 entries sorted by `startsAt`.
- [ ] When a day off is created over dates with 2 scheduled appointments, then both appointments keep `status = scheduled` and no push is sent.
- [ ] When a day off covers tomorrow, then `GET /v1/public/masters/{slug}/slots` for tomorrow returns empty `slots` (integration with BOOKING-01).

**Error Handling**
- [ ] When a range overlaps an existing one by one date, then `409 DAY_OFF_OVERLAP` with `details.conflictingDayOffId` = id of the existing range.
- [ ] When a `PATCH` makes the range overlap another range, then `409 DAY_OFF_OVERLAP`; patching a range so that it overlaps only its own previous dates → `200`.
- [ ] When the 101st current/future range is created, then `422 DAY_OFF_LIMIT`.
- [ ] When `PATCH {}`, then `400 VALIDATION_ERROR`.
- [ ] Without Bearer, every endpoint → `401 UNAUTHORIZED`.

**Security**
- [ ] A master cannot read, change or delete another master's day off (`404 NOT_FOUND`, test with two masters); conflicts contain only the caller's appointments.
- [ ] `label` and client names never appear in logs (log-capture test).
- [ ] Public endpoints never expose day-off dates, labels or the reason a date has no slots (schema test on `PublicMaster`, `PublicSlotsResponse`).
- [ ] Concurrency test: a day-off create and a booking for the same date run in parallel 20 times; in every run either the booking is rejected (`409 SLOT_UNAVAILABLE`) or it was committed before the day off (then it appears in conflicts) — never a booking committed inside a day off created earlier.

**API Contract**
- [ ] Responses validate against `DayOff`, `ScheduleConflictsResponse`, `ErrorResponse` (`specs/api.openapi.yaml` 0.9.0, the current contract; since 0.9.0 `POST` / `PATCH /v1/me/days-off` also delete the special days of the range, FB-10); conflicts response has `Cache-Control: no-store`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| GET | /v1/me/days-off | Yes |
| POST | /v1/me/days-off | Yes |
| PATCH | /v1/me/days-off/{dayOffId} | Yes |
| DELETE | /v1/me/days-off/{dayOffId} | Yes |
| GET | /v1/me/schedule-conflicts | Yes |

### 📎 Dependencies
PROFILE-03 (`weeklyIntervals`, working-days tables), AUTH-01, PROFILE-06, appointments table (AUTH-00 baseline; APPT-01 endpoints not required for this task — tests insert rows directly). Consumed by BOOKING-01 (slot engine) and UI-31.

### 🚫 Out of Scope
Special hours on a date (Q-57); partial-day blocks; recurring days off (e.g. every 1st of month); public holidays calendar; automatic cancel/move of appointments; notifying clients; "dismiss" of a conflict; showing days off on the public page.
