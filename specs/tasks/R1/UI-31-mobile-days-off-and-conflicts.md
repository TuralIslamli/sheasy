## 🎫 TASK: [UI-31] Mobile: days off, vacations and schedule conflicts

Owner: **Yuri** (junior), review **Ivan** · Complexity: **M** · New 2026-11-29 (D-43)

### Context
D-43: the master marks non-working dates — one day or a range («Məzuniyyət») — so clients cannot book them online. Existing appointments on those dates are never cancelled automatically: the master sees the list and calls / moves / cancels each one.

### Figma reference
Not drawn. **New prototype required from Aleksandra**: `docs/design/prototypes/schedule/` (section «İstirahət günləri», add/edit sheet with date range picker, conflicts sheet, calendar day-off marking), light + dark; spec `specs/screens/M-schedule.md`. node ID = <TO_FILL_FROM_FIGMA_MCP> (n/a). Implementation starts after the prototype is approved by Nigar.

### Screen states
- **Days-off section** (in `ScheduleScreen`, UI-24): list of current/future ranges sorted by start: «20 dekabr – 5 yanvar · Məzuniyyət», single day «31 dekabr»; ongoing range marked «Davam edir». **Empty**: «Hələ istirahət günü yoxdur». **Loading**: skeleton. **Error**: `error_generic` + retry.
- **Add / edit sheet**: mode «Gün» (one date) / «Tarix aralığı» (range); date picker from today to today + 365; optional description (0–60) with hint «Müştərilər bunu görmür»; «Saxla»; for edit also «Sil».
- **Validation**: end before start; range > 1 year; overlap from server → `err_day_off_overlap`.
- **Delete confirm**: «İstirahət günü silinsin?».
- **Conflicts sheet**: title «Qrafikdən kənar qeydlər», text `conflicts_body`; list items: date, time, client name, service, reason chip («İstirahət günü» / «İş saatlarından kənar»), «Zəng et» (if phone), tap → appointment detail (UI-25); if `total > items.length`: «və daha {n} qeyd»; button «Bağla».
- **Banner** on `ScheduleScreen`: `conflicts_banner` → opens the conflicts sheet with the default range.
- **Calendar** (UI-25 widgets): dates inside a day off show the label «İstirahət» in week view and a muted marker in month view.
- Free / paid: no difference (D-45). Light / dark.

### Components
`DaysOffSection`, `DayOffEditorSheet`, `DateRangePicker` (local dates Asia/Baku), `ScheduleConflictsSheet`, `ConflictListItem`, `DayOffCalendarMarker`.

### Business rules
1. Create: `POST /v1/me/days-off {startDate, endDate, label}`; single day sends `startDate = endDate`. Edit: `PATCH` with changed fields only. Delete: `DELETE`.
2. Client-side validation equals PROFILE-05: start ≥ today (except unchanged start of an ongoing range), end ≥ start, end − start ≤ 365 days, end ≤ today + 365; label ≤ 60 chars.
3. Server errors: `DAY_OFF_OVERLAP` → `err_day_off_overlap`; `DAY_OFF_INVALID` by `details.reason` → `err_day_off_past` / `err_hours_order` (end_before_start) / `err_day_off_too_long` (too_long, beyond_horizon); `DAY_OFF_LIMIT` → `err_day_off_limit`; `404 NOT_FOUND` on edit/delete → refresh list + `error_generic`. No connection → `err_network`. Another server code → its text (`apiErrorText`); any other failure (an unexpected answer, a storage error) → `error_generic` (TECH-64 M-19). After every error the sheet is unlocked: dates and label kept, «Saxla», «Sil» and ✕ active. After a create, edit or delete failure that is not an `ApiError` the list of days off is requested again once (`GET /v1/me/days-off`), because the day off may have been saved or deleted; the sheet stays open with `error_generic` (TECH-69 M-4). While saving the month arrows of the picker are inactive, like its days (TECH-69 M-3). Nothing is written to the log.
4. After a successful create or date change → `GET /v1/me/schedule-conflicts?from=max(startDate, today)&to=endDate`; if `total > 0` → conflicts sheet. After delete → no conflicts call.
5. `ScheduleScreen` open → `GET /v1/me/schedule-conflicts` (default range) → banner when `total > 0`.
6. Conflicts are informational: no cancel/move from the sheet itself; actions happen in the appointment detail (UI-25). After returning from the detail, the sheet re-fetches conflicts.
7. Calendar day-off marking uses `GET /v1/me/days-off`, cached for the session and refreshed after any day-off write and on pull-to-refresh.
   Load errors: replaced by [TECH-89](TECH-89-load-error-looks-empty.md) rules 13–17 (D-220 п. 5) — a failed load is shown, not silent.
8. Dates are shown in the app locale: AZ `20 dekabr`, RU `20 декабря`, EN `20 December`; ranges «20 dekabr – 5 yanvar»; times `HH:mm` in Asia/Baku.
9. Labels and client data in this feature are never logged (release builds have no network logging, UI-20).

### Data
`GET/POST /v1/me/days-off`, `PATCH/DELETE /v1/me/days-off/{dayOffId}`, `GET /v1/me/schedule-conflicts`. Mock strategy before PROFILE-05: `USE_MOCKS=true` fixtures from OpenAPI 0.4.0 (one ongoing vacation, one single day, conflicts with both reasons, a case with `total = 120`).

### Localization
| Key | AZ | RU | EN |
|---|---|---|---|
| `days_off_title` | İstirahət günləri | Выходные дни | Days off |
| `days_off_add` | İstirahət günü əlavə et | Добавить выходной | Add a day off |
| `days_off_empty` | Hələ istirahət günü yoxdur | Выходных пока нет | No days off yet |
| `days_off_mode_day` | Gün | День | Day |
| `days_off_mode_range` | Tarix aralığı | Диапазон дат | Date range |
| `days_off_label` | Açıqlama (istəyə görə) | Описание (необязательно) | Description (optional) |
| `days_off_label_hint` | Müştərilər bunu görmür | Клиенты этого не видят | Clients don't see this |
| `days_off_ongoing` | Davam edir | Идёт сейчас | Ongoing |
| `days_off_delete` | Sil | Удалить | Delete |
| `days_off_delete_confirm` | İstirahət günü silinsin? | Удалить выходной? | Delete this day off? |
| `err_day_off_overlap` | Bu tarixlər artıq istirahət günlərinə daxildir | Эти даты уже входят в выходные | These dates are already in your days off |
| `err_day_off_past` | Keçmiş tarix seçmək olmaz | Нельзя выбрать прошедшую дату | You can't choose a past date |
| `err_day_off_too_long` | Ən çox 1 il seçmək olar | Можно выбрать не больше 1 года | You can choose up to 1 year |
| `err_day_off_limit` | İstirahət günlərinin sayı çox böyükdür | Слишком много выходных периодов | Too many day-off periods |
| `conflicts_title` | Qrafikdən kənar qeydlər | Записи вне графика | Appointments outside your schedule |
| `conflicts_body` | {count} qeyd yeni qrafikə düşmür. Onlar ləğv edilməyib — müştərilərlə əlaqə saxlayın | ICU plural: «{count} запись не попадает / записи не попадают / записей не попадают в новый график. Они не отменены — свяжитесь с клиентами» | ICU plural: «{count} appointment falls / appointments fall outside your new schedule. They are not cancelled — contact the clients» |
| `conflicts_banner` | {count} qeyd qrafikdən kənardadır | ICU plural: «{count} запись / записи / записей вне графика» | ICU plural: «{count} appointment(s) outside your schedule» |
| `conflicts_more` | və daha {n} qeyd | и ещё {n} | and {n} more |
| `conflict_reason_day_off` | İstirahət günü | Выходной | Day off |
| `conflict_reason_outside` | İş saatlarından kənar | Вне рабочих часов | Outside working hours |
| `calendar_day_off` | İstirahət | Выходной | Day off |
| `close` | Bağla | Закрыть | Close |

### ✅ Acceptance Criteria
- [ ] When a range 20.12.2026–05.01.2027 with label «Məzuniyyət» is saved, then `POST` body is `{startDate:"2026-12-20", endDate:"2027-01-05", label:"Məzuniyyət"}` and the list shows «20 dekabr – 5 yanvar · Məzuniyyət».
- [ ] When mode «Gün» is used for 31.12.2026, then `startDate = endDate = "2026-12-31"`.
- [ ] When the end date is before the start date or the range is longer than 1 year, then the error is shown and «Saxla» is disabled; no request is sent.
- [ ] When the server returns `409 DAY_OFF_OVERLAP`, then `err_day_off_overlap` is shown and the sheet stays open with the entered values.
- [ ] When a day off is saved and conflicts `total = 3`, then the conflicts sheet lists 3 items with date, time, client, service, reason chip, and «Zəng et» opens `tel:` for items with a phone.
- [ ] When conflicts `total = 120` and `items` has 100, then the sheet shows 100 items and «və daha 20 qeyd».
- [ ] When a conflict item is tapped, then the appointment detail opens; after the master cancels it and returns, the sheet shows 1 item less.
- [ ] When an ongoing range is edited, then the start date picker is disabled and only the end date and label can change.
- [ ] When the Work schedule screen opens and conflicts `total > 0`, then the banner shows the count; tapping opens the sheet.
- [ ] Calendar week view shows «İstirahət» on dates inside a day off; month view shows the marker.
- [ ] RU text uses correct plural forms for 1, 3 and 5 conflicts.

### Definition of Done
`flutter analyze` clean; widget tests for list (empty, single, range, ongoing), editor validation, conflicts sheet (0 / 3 / 120 items); golden tests for `ConflictListItem` (both reasons) and the day-off list item in light + dark; AZ/RU/EN with ICU plurals; no hard-coded strings.

### 🚫 Out of Scope
Weekly hours and breaks (UI-24); special hours on a date (Q-57); cancelling or moving appointments from the conflicts sheet; notifying clients; dismissing conflicts (Q-59); recurring days off; public holidays.
