## 🎫 TASK: [UI-24] Mobile: working hours editor (Settings → «İş saatları»)

Owner: **Yuri** (junior), review **Ivan** · Complexity: **S**

### Context
Masters adjust the weekly schedule that drives online slots, including a lunch break (up to 3 intervals per day).

### Figma reference
Not drawn. Prototype by Aleksandra `docs/design/prototypes/working-hours/` (reuses `WorkHoursPicker` from UI-22). node ID = <TO_FILL_FROM_FIGMA_MCP>.

### Screen states
- 7 rows Mon–Sun: switch working / «İstirahət»; intervals list; «+ Fasilə əlavə et» (adds 2nd/3rd interval, max 3).
- Validation errors per day: overlap, start ≥ end.
- Saving / saved toast «Yadda saxlanıldı» / error.
- Light/dark.

### Components
`WorkingHoursScreen`, `WorkHoursPicker` (15-min grid, 00:00–23:45).

### Business rules
1. Full-week `PUT` on «Saxla».
2. Client validation as PROFILE-03; server `WORKING_HOURS_INVALID` mapped by `details.weekday` to the row.
3. Info line: «Dəyişiklik mövcud qeydlərə təsir etmir».

### Data
`GET/PUT /v1/me/working-hours`.

### Localization
| Key | AZ | RU | EN |
|---|---|---|---|
| `wh_title` | İş saatları | Рабочие часы | Working hours |
| `wh_day_off` | İstirahət | Выходной | Day off |
| `wh_add_break` | Fasilə əlavə et | Добавить перерыв | Add break |
| `wh_overlap` | Saatlar üst-üstə düşür | Интервалы пересекаются | Intervals overlap |
| `wh_no_effect` | Dəyişiklik mövcud qeydlərə təsir etmir | Изменение не влияет на существующие записи | Changes do not affect existing appointments |
| `saved` | Yadda saxlanıldı | Сохранено | Saved |

### ✅ Acceptance Criteria
- [ ] When Monday 10:00–14:00 and 15:00–19:00 are saved, then `PUT` contains 2 intervals for weekday 1.
- [ ] When a 4th interval is attempted, then «Fasilə əlavə et» is hidden.
- [ ] When intervals overlap, then `wh_overlap` on that day and «Saxla» disabled.
- [ ] Day off sends no intervals for that weekday.

### Definition of Done
analyze clean; widget tests; golden for a day row light+dark; AZ/RU/EN.

### 🚫 Out of Scope
Date exceptions / vacations (Q-34).
