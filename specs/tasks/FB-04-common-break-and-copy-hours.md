## 🎫 TASK: [FB-04] Common break for all working days and «apply to other days» for hours

Owners: design **Aleksandra** (one variant, changed screen) · mobile **Yuri** (review **Ivan**) · QA **Idrak**
Complexity: mobile **S**, backend **none**
OpenAPI: `specs/api.openapi.yaml` **0.5.x** unchanged; uses `GET`/`PUT /v1/me/working-hours` (PROFILE-03) as is

### Context

Tural's feedback (FB-04): in «İş qrafiki» a break (fasilə) has to be added to every working day by hand: 6 working days mean 6 sheets × 4 taps. Masters usually have one lunch break for the whole week (for example 13:00–14:00). The same problem exists for the hours themselves (see "Current state"), so this task fixes both.

### User stories

1. As a master, I set one break (for example 13:00–14:00) once and it is added to all my working days. Later I change or remove the break on one day, and the other days stay as they are.
2. As a master, when I set the hours of one day (for example Monday 10:00–19:00 with a break), I apply them to other days in the same sheet, without opening each day.

### Current state (observed in code, 18.12.2026)

- `ScheduleScreen` (`apps/mobile/lib/features/schedule/presentation/schedule_screen.dart`) shows 7 `WorkingDayRow`s. A tap opens `DayEditorSheet` for **one** day. «Saxla» there calls `WorkingHoursNotifier.save(week)` → one `PUT /v1/me/working-hours` with all 7 days, then the toast `saved`, then the conflicts check (`checkScheduleConflicts`, UI-24 rule 7 / D-49).
- Breaks are added only inside `DayEditorSheet` via `BreakEditorSheet`, one day at a time. 0–3 breaks per day.
- **Hours have the same problem.** Onboarding (`HoursStep`, `WorkHoursPicker`) sets one start/end for the chosen weekdays and sends `breaks: []`. After onboarding, every change of hours is per day only. UI-24 put «copying hours to all days» out of scope; `specs/screens/M-schedule.md` "Open points" item 2 (Aleksandra) proposed «Digər günlərə də tətbiq et» as low-cost.
- Backend has no notion of a "common" break: `working_breaks` belong to a weekday (PROFILE-03, data-models). Validation is per day (PROFILE-03 rules 1–5).

### Decision: mobile-only bulk actions over the existing weekly `PUT`

No backend or API change. Both features edit the in-memory `WeekState` and save it with the existing single `PUT /v1/me/working-hours` (all 7 days, atomic on the server, PROFILE-03 rule 7).

The "common break" is **not stored** anywhere. It is derived from the week every time the screen is shown (rule 2). Consequence: after it is applied, each day owns its own copy of the break, so editing one day never touches the others. That is exactly the requested behaviour and needs no new field.

| Option | Backend | Per-day override | Cost |
|---|---|---|---|
| Stored "default break" on the business + per-day overrides | migration, API, validation, slots logic | needs an override model | L |
| **Bulk action, common break derived from the week (chosen)** | none | natural: each day keeps its own copy | S |
| Only «apply to other days» in the day sheet | none | yes | XS, but does not match "one break setting" Tural asked for |

### Scope

1. Row «Ümumi fasilə» (common break) in section «Həftəlik iş saatları» + sheet `CommonBreakSheet` to set, change or remove the break on several working days at once.
2. Block «Digər günlərə də tətbiq et» (apply to other days) in `DayEditorSheet`: copy this day's hours and breaks to the chosen days in the same save.
3. Prototype update by Aleksandra (one variant) in `docs/design/prototypes/schedule/` and `specs/screens/M-schedule.md`; placement below is a proposal, the behaviour is binding.

### Flow

**A. First setup of a common break** (week Mon–Sat 10:00–19:00, no breaks, Sun off):
1. «İş qrafiki» → row «Ümumi fasilə · Təyin edilməyib» → tap.
2. `CommonBreakSheet` opens: start 13:00, end 14:00 (default), day chips Be Ça Çə Ca Cü Şə selected, Ba not shown (day off).
3. «Saxla» → mobile adds 13:00–14:00 to Mon–Sat → `PUT /v1/me/working-hours` (7 days) → `200` → sheet closes → toast «Yadda saxlanıldı» → conflicts check (as UI-24).
4. Row shows «Ümumi fasilə · 13:00 – 14:00 · 6 gün». Each day row shows «Fasilə 13:00 – 14:00».

**B. Per-day change afterwards:** tap «Cümə» → `DayEditorSheet` → change the break to 13:30–14:30 → «Saxla» → only Friday changes. Row now shows «13:00 – 14:00 · 5 gün».

**C. Change the common break:** tap the row → sheet prefilled 13:00–14:00, chips = the 5 days that have it (Fri not selected) → set 12:30–13:30 → «Saxla» → on the 5 days 13:00–14:00 is replaced by 12:30–13:30; Friday unchanged.

**D. Remove:** tap the row → «Fasiləni sil» → 13:00–14:00 is removed from the selected days → one `PUT`.

**E. Apply hours to other days:** tap «Bazar ertəsi» → set 09:00–18:00, break 13:00–14:00 → in block «Digər günlərə də tətbiq et» select Ça Çə Ca Cü → «Saxla» → one `PUT` where Tue–Fri equal Monday (`isWorking:true`, 09:00–18:00, the same breaks) → toast → conflicts check.

### Business Rules

**Common break (row + sheet)**

1. **Placement.** One row «Ümumi fasilə» directly under the weekly card (between the card and the info line `wh_no_effect`). Height ≥ 56, chevron, same style as `WorkingDayRow`. Final placement from Aleksandra's prototype.
2. **Derived value.** Among working days (`isWorking = true`) group all breaks by exact `(start, end)`. The common break is the group present on the largest number of working days, if that number is ≥ 2, or if it equals the number of working days (covers a week with 1 working day). Tie → earliest `start`, then earliest `end`. A day counts once even if it had the same break twice (impossible after PROFILE-03 overlap rule).
3. **Row text.** Common break exists → «{start} – {end} · {n} gün» (`wh_common_break_days`). None → `wh_common_break_none` «Təyin edilməyib». 0 working days → the row is disabled (not tappable, 50% opacity) with subtitle `wh_common_break_no_days`.
4. **Sheet defaults.** With a common break: start/end = its value; selected days = working days that have it. Without: start 13:00, end 14:00; selected days = all working days.
5. **Day chips.** Only working days are shown, Mon→Sun order, short names from `cal_weekday_short`. Multi-select. At least 1 selected, else «Saxla» is disabled (no error text; chips are visibly all off).
6. **Time pickers.** Same `TimeWheelPicker` as `BreakEditorSheet`: 15-minute grid, 00:00–23:45. `start < end`, else `err_hours_order` and «Saxla» disabled.
7. **Apply on «Saxla»** to every selected day `d`:
   - If a common break `C` existed (rule 2) and `d` has a break equal to `C` → replace that break with the new value.
   - Else → add the new break.
   - Then sort `d.breaks` by `start`.
   Days not selected are not changed. Days off are not changed.
8. **Fit check before save** (per selected day, after applying rule 7 in memory): the new break is strictly inside the day's hours (`d.start < b.start` and `b.end < d.end`), does not overlap other breaks of `d` (touching allowed), and `d` has ≤ 3 breaks. If any selected day fails → those chips are shown in error state, the line `wh_common_break_not_fit` lists their short names in Mon→Sun order, and «Saxla» is disabled. The master deselects those days or changes the time. No partial save.
9. **Remove.** Button «Fasiləni sil» is shown only when a common break exists. It removes the break equal to `C` from the selected days and saves at once (no confirmation: removing a break never creates schedule conflicts — **superseded by TECH-103, D-226: it asks first**). Days not selected keep it.
10. **No change → no request.** If «Saxla» would produce a week equal to the current one (same value on the same days), the sheet closes without `PUT` and without toast.

**Apply to other days (day editor)**

11. **Placement.** In `DayEditorSheet`, below the breaks section, only when the edited day is working: label `wh_copy_to_days`, hint `wh_copy_hint`, chips of the **other 6** weekdays (all 6, including days off), none selected by default.
12. **Apply on «Saxla».** For each selected day: `isWorking = true`, `start`, `end` = the edited day's values, `breaks` = a copy of the edited day's breaks (replaces that day's breaks). A selected day off becomes working. Not selected days are not changed.
13. **Validation.** The copy is valid if the edited day is valid (existing rules, UI-24 rule 2), so no extra check. Turning the edited day OFF hides the block and clears the selection.
14. **Unsaved changes.** Selecting chips counts as a change for the existing «Dəyişikliklər saxlanılmasın?» confirm (UI-24 rule 8).

**Both**

15. **One request.** Each «Saxla» / «Fasiləni sil» sends exactly one `PUT /v1/me/working-hours` with all 7 days in the existing format (UI-24 rule 1). The change is applied to the freshest week the app has: a read on its way is waited for; if it fails, the last known week is used (TECH-133, 24.12.2026). Non-working days are sent as `{isWorking:false, start:null, end:null, breaks:[]}` as today.
16. **After success.** Update `workingHoursProvider` with the new week, close the sheet, toast `saved`, then the conflicts check (UI-24 rule 7, D-49). Existing appointments are never changed (D-43).
17. **Errors** (corrected 24.12.2026, TECH-133; read in the code of `42ab8b2`). Any failure (no connection, `400 WORKING_HOURS_INVALID`, `5xx`) → the sheet stays open with its values, the error is shown under the content, «Saxla» is enabled again. «Saxla» in the common break sheet shows `err_network` for no connection (TECH-135) and `error_generic` for anything else; the day sheet shows its own text for no connection and for a server code. The app does not put the failed change into its week, but reads the week again at once with `GET /v1/me/working-hours`: the server may have saved it and only the answer was lost. The read succeeded → the rows show what the server holds; it failed → the last known week stays with the notice `home_data_stale` and `retry` above it. The values in the open sheet do not change if the master has edited them. `400 WORKING_HOURS_INVALID` should never happen because of rules 6–8 and 13; if it does, it is a bug, not a user path.
18. **Double tap.** While the request runs, «Saxla» shows a spinner and ignores taps (existing `SheetFooter` `busy`).
19. **Free / Pro.** Same for everyone (D-45). No paywall.
20. **Mocks.** With `USE_MOCKS=true` everything works on `mockWeekState()` (Mon–Sat 10:00–19:00, break 13:00–14:00 → row shows «13:00 – 14:00 · 6 gün»).

### Assumptions

- **A1** The common break is derived, not stored (decision above). Side effect: a day that becomes working later (switched ON in its sheet) does not get the common break automatically; it keeps the hours/breaks it had. The master uses the common break sheet again (the new day is shown unselected when a common break exists, rule 4) or «Digər günlərə də tətbiq et».
- **A2** When editing an existing common break, days that the master changed individually (rule 4: not selected) are not overwritten. This is the "change per day without touching the others" part.
- **A3** «Digər günlərə də tətbiq et» copies hours **and** breaks (whole day). Copying only the hours would leave breaks that may fall outside new hours and block save.
- **A4** Default common break 13:00–14:00 (Tural's example; matches the mock fixture).
- **A5** «Fasiləni sil» has no confirmation dialog. **Superseded by TECH-103 (D-226).**

### ⚠️ Discrepancies / Open Questions

For Nigar (within her autonomy):

- **Q-FB04-1** Two features (common break row + copy in day sheet) or only one? Recommendation: both — the copy block also fixes the hours problem and costs ~1 widget; the row is what Tural described.
- **Q-FB04-2 (A1)** Is it acceptable that a day switched ON later does not get the common break automatically? The alternative is a stored default break (backend change, L). Recommendation: accept.
- **Q-FB04-3** Placement of the row (under the card vs. above it) — Aleksandra decides in the prototype.

Document inconsistency: UI-24 "Out of Scope" lists «copying hours to all days»; this task brings it into scope (scope change by FB-04). `specs/screens/M-schedule.md` open point 2 is closed by this task once Aleksandra updates the prototype.

### ✅ Acceptance Criteria

Format Given / When / Then. Week fixture `W`: Mon–Sat 10:00–19:00 without breaks, Sun off. Requests observed via the mocked `Dio` adapter.

**Validation / invalid input**
- [ ] AC-V1 Given `W`, When the common break sheet is set to start 14:00, end 13:00, Then `err_hours_order` is shown and «Saxla» is disabled; no `PUT`.
- [ ] AC-V2 Given `W`, When start 14:00 and end 14:00, Then `err_hours_order`, «Saxla» disabled.
- [ ] AC-V3 Given `W` with Saturday 10:00–13:00, When the common break 13:00–14:00 is saved with all days selected, Then chip «Şə» is in error state, `wh_common_break_not_fit` shows «Şə», «Saxla» is disabled, no `PUT`; When «Şə» is deselected, Then the error disappears and «Saxla» is enabled.
- [ ] AC-V4 Given Monday has a break 12:30–13:30 and no common break, When the common break 13:00–14:00 is set with Monday selected, Then «Be» is in error state (overlap) and «Saxla» is disabled.
- [ ] AC-V5 Given a common break 13:00–14:00 on Mon–Sat, When it is changed to 13:00–13:30, Then there is no overlap error on those days (the old value is replaced, rule 7).
- [ ] AC-V6 Given Monday has 3 breaks none equal to the common value, When a new common break is applied with Monday selected, Then «Be» is in error state and «Saxla» is disabled.
- [ ] AC-V7 Given the sheet is open, When all chips are deselected, Then «Saxla» is disabled.
- [ ] AC-V8 Given a break that touches another (Monday 12:00–13:00, common 13:00–14:00), When saved, Then it is accepted (touching allowed) and Monday has 2 breaks.
- [ ] AC-V9 Given 0 working days, Then the «Ümumi fasilə» row is disabled with `wh_common_break_no_days` and a tap does nothing.
- [ ] AC-V10 Given the day editor with start ≥ end, Then «Saxla» is disabled regardless of the selected copy days (existing validation).

**Core logic — common break**
- [ ] AC-C1 Given `W`, When the row is tapped, Then the sheet shows 13:00–14:00 and chips Be Ça Çə Ca Cü Şə all selected; «Ba» is not shown.
- [ ] AC-C2 Given `W`, When «Saxla», Then exactly one `PUT /v1/me/working-hours` is sent; weekdays 1–6 each have `breaks: [{"start":"13:00","end":"14:00"}]` and `start:"10:00"`, `end:"19:00"`; weekday 7 is `{isWorking:false, start:null, end:null, breaks:[]}`.
- [ ] AC-C3 Given AC-C2 succeeded, Then the row shows «13:00 – 14:00 · 6 gün», each working day row shows «Fasilə 13:00 – 14:00», and the toast `saved` is shown.
- [ ] AC-C4 Given AC-C2, When Friday's break is changed to 13:30–14:30 in its day sheet, Then the `PUT` changes only weekday 5; the row shows «13:00 – 14:00 · 5 gün».
- [ ] AC-C5 Given AC-C4, When the row is tapped, Then chips Be Ça Çə Ca Şə are selected and «Cü» is not; When changed to 12:30–13:30 and saved, Then weekdays 1–4 and 6 have 12:30–13:30 and weekday 5 still has 13:30–14:30.
- [ ] AC-C6 Given Monday has breaks 11:00–11:15 and 13:00–14:00 and Tuesday has 13:00–14:00, When the common break is changed to 13:15–14:15, Then Monday has `[11:00–11:15, 13:15–14:15]` (sorted, the other break kept) and Tuesday `[13:15–14:15]`.
- [ ] AC-C7 Given the common break 13:00–14:00 on Mon–Sat, When «Fasiləni sil» with Mon–Fri selected, Then one `PUT` where weekdays 1–5 have no 13:00–14:00 break and weekday 6 still has it.
- [ ] AC-C8 Given no common break, Then «Fasiləni sil» is not shown.
- [ ] AC-C9 Given Mon and Tue have 13:00–14:00 and Wed, Thu have 12:00–12:30, Then the row shows «12:00 – 12:30 · 2 gün» (tie → earliest start).
- [ ] AC-C10 Given only Monday has a break 13:00–14:00 and 6 working days, Then the row shows `wh_common_break_none`; Given only Monday is working and has that break, Then the row shows «13:00 – 14:00 · 1 gün».
- [ ] AC-C11 Given the sheet opened with a common break and no value or day changed, When «Saxla», Then the sheet closes and no `PUT` is sent.
- [ ] AC-C12 Given a successful save and `GET /v1/me/schedule-conflicts` returns `total: 2`, Then the conflicts sheet (UI-31) opens; with `total: 0` only the toast is shown.

**Core logic — apply to other days**
- [ ] AC-C13 Given `W`, When Monday is set to 09:00–18:00 with break 13:00–14:00 and Ça Çə Ca Cü are selected, Then one `PUT` where weekdays 1–5 equal `{isWorking:true, start:"09:00", end:"18:00", breaks:[{"start":"13:00","end":"14:00"}]}` and weekday 6 is still 10:00–19:00 without breaks.
- [ ] AC-C14 Given `W`, When Monday's hours are copied with «Ba» selected, Then weekday 7 becomes `isWorking:true` with Monday's hours and breaks.
- [ ] AC-C15 Given Tuesday has breaks 11:00–11:15 and 16:00–16:30, When Monday (break 13:00–14:00 only) is copied to Tuesday, Then Tuesday has exactly `[13:00–14:00]`.
- [ ] AC-C16 Given the day editor for Monday, Then the copy block shows 6 chips (Ça … Ba) and none is selected; When Monday is switched OFF, Then the block is hidden; When switched ON again, Then no chip is selected.
- [ ] AC-C17 Given only copy chips were selected and the master goes back, Then `unsaved_confirm` is shown.

**Error handling**
- [ ] AC-E1 Given the network is off, When «Saxla» in the common break sheet, Then the sheet stays open with its values, `err_network` is shown (TECH-135; before: `error_generic`), the day rows are unchanged, and «Saxla» is enabled again.
- [ ] AC-E2 Given the server returns `400 WORKING_HOURS_INVALID`, When saving from either sheet, Then the same as AC-E1, with the text `error_generic`.
- [ ] AC-E3 Given a slow request, When «Saxla» is tapped twice, Then exactly one `PUT` is sent.
- [ ] AC-E4 Given the copy save fails (network), Then neither the edited day nor the target days change in the list.
- [ ] AC-E5 Given the server saved the week but the answer was lost, When the week is read again, Then the rows show the saved week, and a later save of another day keeps it in its `PUT` (TECH-133; tests «A1c…» and «a lost answer, then another save…» in `test/features/schedule/week_reload_test.dart`).

**API contract / other**
- [ ] AC-A1 Every `PUT` body has exactly 7 items, weekday 1–7, in the UI-24 rule 1 format; `OpenApiContractTest` unaffected (no schema change).
- [ ] AC-A2 Free and Pro masters see the same row and sheets; no paywall (D-45).
- [ ] AC-A3 All new texts come from l10n keys in AZ/RU/EN; no hard-coded strings.

### 🔗 Endpoints in Scope

| Method | Endpoint | Auth Required |
|---|---|---|
| PUT | `/v1/me/working-hours` (unchanged) | Yes |
| GET | `/v1/me/schedule-conflicts` (unchanged, after save) | Yes |

### Localization

| Key | AZ | RU | EN |
|---|---|---|---|
| `wh_common_break` | Ümumi fasilə | Общий перерыв | Common break |
| `wh_common_break_none` | Təyin edilməyib | Не задан | Not set |
| `wh_common_break_days` | {start} – {end} · {n} gün | {start} – {end} · {n, plural, one{# день} few{# дня} many{# дней} other{# дня}} | {start} – {end} · {n, plural, one{# day} other{# days}} |
| `wh_common_break_no_days` | Əvvəlcə iş günlərini seçin | Сначала выберите рабочие дни | Choose working days first |
| `wh_common_break_hint` | Seçilmiş iş günlərinə əlavə olunur. Sonra hər günü ayrıca dəyişə bilərsiniz. | Добавится в выбранные рабочие дни. Потом каждый день можно изменить отдельно. | Added to the selected working days. You can change each day separately later. |
| `wh_days_label` | Günlər | Дни | Days |
| `wh_common_break_not_fit` | Bu günlərə sığmır: {days}. Günü seçimdən çıxarın və ya vaxtı dəyişin. | Не помещается в эти дни: {days}. Снимите день или измените время. | Doesn't fit these days: {days}. Deselect the day or change the time. |
| `wh_common_break_remove` | Fasiləni sil | Удалить перерыв | Remove break |
| `wh_copy_to_days` | Digər günlərə də tətbiq et | Применить и к другим дням | Apply to other days too |
| `wh_copy_hint` | Seçilmiş günlərin saatları və fasilələri bu günlə eyni olacaq | Часы и перерывы выбранных дней станут такими же | The selected days get the same hours and breaks |

Reused: `wh_start`, `wh_end`, `err_hours_order`, `save`, `saved`, `error_generic`, `unsaved_confirm`, `cal_weekday_short`.

### Implementation notes (non-binding)

- `working_hours_models.dart`: pure functions `WorkBreak? commonBreak(WeekState)`, `Set<int> daysWith(WeekState, WorkBreak)`, `WeekState applyCommonBreak(WeekState, {WorkBreak? old, required WorkBreak next, required Set<int> days})`, `WeekState removeBreak(WeekState, WorkBreak, Set<int> days)`, `Set<int> notFitting(WeekState, …)`, `WeekState copyDay(WeekState, int from, Set<int> to)`. `WorkBreak` needs `==`/`hashCode`.
- `CommonBreakSheet`: reuse `TimeWheelPicker`, `SheetHeader`, `SheetFooter` from `sheet_helpers.dart` (no grab bar and no drag to close, D-156); chips like `WorkHoursPicker` day chips.
- Save path: `WorkingHoursNotifier.change(edit)` (TECH-133; before: `save(week)`) + the same toast and `checkScheduleConflicts` as `_WeekCard._openEditor` (extract that tail into one helper used by both).

### Tests

Unit (`apps/mobile/test/features/schedule/working_hours_models_test.dart`, new):
- `commonBreak`: none, majority, tie (AC-C9), single working day (AC-C10), duplicates across different breaks.
- `applyCommonBreak`: add, replace old value, keep other breaks and sort (AC-C6), unselected days untouched.
- `notFitting`: outside hours, overlap, 4th break, touching accepted (AC-V3…V6, V8).
- `copyDay`: hours + breaks replaced, day off becomes working (AC-C13…C15).

Widget (`schedule_screen_test.dart`, `day_editor_sheet` tests via `schedule_harness.dart`):
- Row texts (AC-C3, C10, V9); sheet defaults (AC-C1, C5); `PUT` body (AC-C2, C7, C13, A1); no request when unchanged (AC-C11); errors (AC-E1…E5); double tap (AC-E3); unsaved confirm (AC-C17).

Golden (light + dark): «Ümumi fasilə» row (set / not set / disabled); `CommonBreakSheet` default and with a not-fit error.

Manual (Idrak → Tural): fresh week after onboarding → «Ümumi fasilə» → Saxla → all days show the break; change Friday only → others unchanged; Monday sheet → apply to Tue–Fri.

### Definition of Done

`flutter analyze` clean; unit + widget tests above green; goldens light + dark; AZ/RU/EN; no hard-coded strings; prototype + `specs/screens/M-schedule.md` updated by Aleksandra and approved by Nigar before implementation.

### 📎 Dependencies

- PROFILE-03 (`PUT /v1/me/working-hours`), UI-24 (schedule screen), UI-31 (conflicts check) — done.
- Aleksandra: one-variant prototype update (row + sheet + copy block).
- No backend change, no migration, no new library.

### 🚫 Out of Scope

- Stored default break on the server / auto-applying the break to days switched ON later (Q-FB04-2).
- Onboarding step «İş saatları»: adding a break there (possible follow-up; onboarding still sends `breaks: []`).
- More than one common break; "common hours" row (hours are covered by «Digər günlərə də tətbiq et»).
- Special hours for a date (Q-57), days off (UI-31).
- Online booking slot logic (unchanged; it already reads breaks per day).
