## 🎫 TASK: [UI-24] Mobile: Work schedule screen — weekly hours and breaks (Settings → «İş qrafiki»)

Owner: **Yuri** (junior), review **Ivan** · Complexity: **M** (was S; breaks added by D-43) · Updated 2026-11-29

### Context
D-43: clients book future days online, so the master's schedule must be exact: working hours per weekday and breaks (e.g. lunch). This screen is the entry point of the whole schedule; days off and the conflicts list are UI-31 on the same screen.

### Figma reference
Not drawn. **New prototype required from Aleksandra**: `docs/design/prototypes/schedule/` — one screen «İş qrafiki» with section «Həftəlik iş saatları» (this task) and section «İstirahət günləri» + conflicts sheet (UI-31), light + dark; screen spec `specs/screens/M-schedule.md` (Aleksandra). For a changed screen D-19 asks for one variant. node ID = <TO_FILL_FROM_FIGMA_MCP> (n/a unless drawn later). Implementation starts after the prototype is approved by Nigar.

### Screen states
- **Default**: 7 day rows Mon–Sun. Working row: switch ON, «10:00 – 19:00», list of breaks («Fasilə 13:00 – 14:00» with delete ✕), button «+ Fasilə əlavə et». Non-working row: switch OFF, label «İstirahət».
- **Loading**: skeleton of 7 rows. **Error** (load failed): `error_generic` + «Yenidən cəhd et».
- **Editing**: time pickers on a 15-minute grid 00:00–23:45.
- **Validation errors** per day (inline, «Saxla» disabled): start ≥ end → `err_hours_order`; break outside hours → `wh_break_outside`; breaks overlap → `wh_break_overlap`.
- **Saving**: button spinner. **Saved**: toast «Yadda saxlanıldı»; then conflicts check (UI-31 sheet if any).
- **Banner** (from UI-31): «{count} qeyd qrafikdən kənardadır» when conflicts exist.
- Free / paid: no difference (D-45). Light / dark.

### Components
- `ScheduleScreen` (container with two sections; days-off section from UI-31).
- `WorkingDayRow` — switch, hours, breaks list, add-break button (hidden when 3 breaks exist).
- `WorkHoursPicker` (from UI-22, 15-min grid).
- `BreakEditorSheet` — start/end pickers limited to the day's working hours; validation as rule 2.

### Business rules
1. «Saxla» sends one `PUT /v1/me/working-hours` with all 7 days: working → `{weekday, isWorking:true, start, end, breaks:[…]}`; non-working → `{weekday, isWorking:false, start:null, end:null, breaks:[]}`.
2. Client-side validation equals PROFILE-03: 15-min grid; `start < end ≤ 23:45`; 0–3 breaks; each break `start < end` and strictly inside the working hours (`day.start < break.start`, `break.end < day.end`); breaks do not overlap (touching allowed).
3. Turning a day OFF keeps the entered hours and breaks in the screen state until the screen is left (so turning it back ON restores them), but they are not sent.
4. Changing working hours of a day so that a break falls outside them shows `wh_break_outside` on that break; the master fixes or deletes it.
5. Server `400 WORKING_HOURS_INVALID` → mapped by `details.weekday` (+ `details.breakIndex`) to the row/break with the text for `details.reason`; unknown reason → `error_generic`.
6. Info line under the weekly section: «Dəyişiklik mövcud qeydləri ləğv etmir».
7. After a successful save → `GET /v1/me/schedule-conflicts` (default range) → if `total > 0`, open the conflicts sheet (UI-31).
8. Unsaved changes + back → confirm «Dəyişikliklər saxlanılmasın?» («Saxlama» / «Geri»).
9. Entry points: Settings → «İş qrafiki»; «Online qeyd» checklist item `working_hours` (UI-28).

### Data
`GET /v1/me/working-hours`, `PUT /v1/me/working-hours`, `GET /v1/me/schedule-conflicts`. Mock strategy until PROFILE-03/05 are deployed: `USE_MOCKS=true` fixtures generated from OpenAPI 0.3.0 examples (Mon–Sat 10:00–19:00 with a 13:00–14:00 break; one fixture with 3 conflicts).

### Localization
| Key | AZ | RU | EN |
|---|---|---|---|
| `schedule_title` | İş qrafiki | График работы | Work schedule |
| `wh_title` | Həftəlik iş saatları | Рабочие часы по дням недели | Weekly working hours |
| `wh_day_off` | İstirahət | Выходной | Day off |
| `wh_break` | Fasilə | Перерыв | Break |
| `wh_add_break` | Fasilə əlavə et | Добавить перерыв | Add break |
| `wh_break_outside` | Fasilə iş saatlarının içində olmalıdır | Перерыв должен быть внутри рабочего времени | The break must be within working hours |
| `wh_break_overlap` | Fasilələr üst-üstə düşür | Перерывы пересекаются | Breaks overlap |
| `err_hours_order` | Başlama vaxtı bitmə vaxtından əvvəl olmalıdır | Начало должно быть раньше окончания | Start must be before end |
| `wh_no_effect` | Dəyişiklik mövcud qeydləri ləğv etmir | Изменение не отменяет существующие записи | Changes do not cancel existing appointments |
| `unsaved_confirm` | Dəyişikliklər saxlanılmasın? | Не сохранять изменения? | Discard changes? |
| `discard` | Saxlama | Не сохранять | Discard |
| `back` | Geri | Назад | Back |
| `retry` | Yenidən cəhd et | Повторить | Try again |
| `saved` | Yadda saxlanıldı | Сохранено | Saved |

### ✅ Acceptance Criteria
- [ ] When Monday 10:00–19:00 with break 13:00–14:00 is saved, then `PUT` contains weekday 1 `{isWorking:true, start:"10:00", end:"19:00", breaks:[{start:"13:00", end:"14:00"}]}` and all 7 weekdays.
- [ ] When Sunday is OFF, then weekday 7 is sent as `{isWorking:false, start:null, end:null, breaks:[]}`.
- [ ] When a day has 3 breaks, then «Fasilə əlavə et» is hidden for that day.
- [ ] When a break 18:30–19:30 is set on a day 10:00–19:00, then `wh_break_outside` is shown and «Saxla» is disabled.
- [ ] When breaks 13:00–14:00 and 13:30–14:30 are set, then `wh_break_overlap` is shown and «Saxla» is disabled; 13:00–14:00 and 14:00–14:30 are accepted.
- [ ] When start ≥ end, then `err_hours_order` and «Saxla» disabled.
- [ ] When a day is turned OFF and ON again before leaving the screen, then its previous hours and breaks are restored.
- [ ] When the server returns `WORKING_HOURS_INVALID` with `weekday=3`, `reason=break_overlap`, `breakIndex=1`, then the error is shown on Wednesday's 2nd break.
- [ ] When save succeeds and conflicts `total = 2`, then the conflicts sheet (UI-31) opens; when `total = 0`, only the toast «Yadda saxlanıldı» is shown.
- [ ] When the master leaves with unsaved changes, then `unsaved_confirm` is shown.

### Definition of Done
`flutter analyze` clean; widget tests for default, loading, error, validation and saved states; golden tests for `WorkingDayRow` (working with 0 and 2 breaks, non-working) in light + dark; AZ/RU/EN; no hard-coded strings.

### 🚫 Out of Scope
Days off and the conflicts sheet (UI-31); special hours on a date (Q-57); more than one working period per day; copying hours to all days (may come from the prototype — then Nigar adds it as a scope change).
