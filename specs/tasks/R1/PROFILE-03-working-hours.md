## 🎫 TASK: [PROFILE-03] Implement weekly working hours

Owner: **Ilgar** (junior), review **Rufat** · Complexity: **S**

### Context
Working hours define when clients can book online (D-31) and are set in onboarding «İş saatları» (D-20) and in Settings.

### Scope
`GET /v1/me/working-hours`, `PUT /v1/me/working-hours` (full replace).

### Flow
`PUT {days:[{weekday:1, intervals:[{start:"10:00", end:"14:00"},{start:"15:00", end:"19:00"}]}, …]}` → `200` normalized 7-day schedule.

### Business Rules
1. `weekday` 1 (Monday) … 7 (Sunday); each weekday at most once → else `400 WORKING_HOURS_INVALID` `details.reason=duplicate_weekday`.
2. 0–3 intervals per weekday → else `reason=too_many_intervals`.
3. `start`, `end` match `^([01][0-9]|2[0-3]):(00|15|30|45)$` → else `400 VALIDATION_ERROR` (or `reason=not_on_grid` when the format is `HH:mm` but minutes ∉ {00,15,30,45}).
4. `start < end` → else `reason=start_not_before_end`. Max `end` = `23:45`.
5. Intervals in one weekday must not overlap: after sort by start, `prev.end ≤ next.start` → else `reason=overlap`. Touching (`prev.end = next.start`) is allowed and stored as two intervals.
6. Weekdays absent from `days` = day off. Response always contains 7 entries (weekday 1–7, sorted), intervals sorted by `start`.
7. Replace is atomic (delete + insert in one transaction under the per-master lock).
8. Existing appointments are not changed.
9. All errors include `details.weekday`.
10. New master: `GET` returns 7 days with empty intervals.

### ✅ Acceptance Criteria
**Validation**
- [ ] When `start = "10:10"`, then `400 WORKING_HOURS_INVALID` `reason=not_on_grid`, `weekday` set.
- [ ] When `start = "19:00", end = "10:00"`, then `400 WORKING_HOURS_INVALID` `reason=start_not_before_end`.
- [ ] When 4 intervals for Monday, then `reason=too_many_intervals`.
- [ ] When Monday appears twice, then `reason=duplicate_weekday`.
- [ ] When intervals `10:00–14:00` and `13:00–18:00`, then `reason=overlap`.
- [ ] When `weekday = 8`, then `400 VALIDATION_ERROR`.

**Core Logic**
- [ ] When `PUT` has only Monday–Saturday 10:00–19:00, then `GET` returns 7 days and Sunday has `intervals: []`.
- [ ] When intervals are sent unsorted, then they are returned sorted.
- [ ] When `PUT {days: []}`, then all days are off and `bookingReadiness.missing` contains `working_hours`.
- [ ] When a request fails validation, then the previous schedule is unchanged.

**Error Handling**
- [ ] Without Bearer → `401 UNAUTHORIZED`.

**Security**
- [ ] Schedule is read/written only for the token subject.

**API Contract**
- [ ] Responses validate against `WorkingHours`.

### 🔗 Endpoints in Scope
| Method | Endpoint | Auth Required |
|---|---|---|
| GET | /v1/me/working-hours | Yes |
| PUT | /v1/me/working-hours | Yes |

### 📎 Dependencies
AUTH-02.

### 🚫 Out of Scope
Date exceptions / days off / holidays (Q-34); overnight intervals; per-service hours.
