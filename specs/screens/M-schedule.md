# M-schedule — «İş qrafiki» (weekly hours, breaks, days off, conflicts)

Status: variant B chosen (D-50); FB-04 update — draft, awaiting Nigar's approval · Author: Aleksandra · 29.11.2026, updated 18.12.2026 (FB-04), week re-read, stale notice and sheet frame 24.12.2026 (Sergei, TECH-133, TECH-134; read in the code and tests of `42ab8b2`, not run), day header and day swipe of «Təqvim» 30.12.2026 (Sergei, FB-19, TECH-186; not in the build `56c3944`)
Tasks: UI-24 (weekly hours + breaks), UI-31 (days off, conflicts sheet, calendar marks), FB-04 (common break, apply to other days — `specs/tasks/FB-04-common-break-and-copy-hours.md`), TECH-133 (week re-read), TECH-134 (sheet height), FB-19 (day swipe), TECH-186 (day header) · Decisions: D-43, D-49, D-19, D-26, D-50, D-156, D-207, D-382, D-383
**Source: prototype `docs/design/prototypes/schedule/variant-b.html` (chosen; screens «İş qrafiki», «Редактор дня», «Общий перерыв (FB-04)»). `variant-a.html` is kept for history only and has no FB-04 parts.** Not in Figma (node ID: `<TO_FILL_FROM_FIGMA_MCP>`, n/a).
API: `GET/PUT /v1/me/working-hours`, `GET/POST /v1/me/days-off`, `PATCH/DELETE /v1/me/days-off/{id}`, `GET /v1/me/schedule-conflicts`.

## Variants

| | A — inline rows | B — compact rows + day editor sheet (recommended) |
|---|---|---|
| Week | 7 cards, each with switch, hours button, breaks, «+ Fasilə əlavə et» | 7 rows in one card: day name, «10:00 – 19:00», sub-line «Fasilə 13:00 – 14:00» / «2 fasilə» / «İstirahət» |
| Save | One sticky «Saxla» at the bottom, sends all 7 days; unsaved-changes dialog on back | «Saxla» in the day sheet sends the same `PUT` with all 7 days; no screen-level dirty state |
| Days off | Below the week, ≈ 1 100 px down — off the first screen | Visible on the first screen |
| Conflicts | After the screen «Saxla» | Right after the day that caused them is saved |
| UI-24 impact | As written | `WorkingDayRow` becomes a summary row + new `DayEditorSheet`; rule 8 (unsaved confirm) moves into the sheet |

Why B: the whole schedule fits in one view, the master edits one day at a time with focused validation, and the conflict sheet appears right after the change that caused it. This matches how Square Appointments and Fresha edit shifts: per-day dialogs, with one-off changes kept separate. Cost: one extra tap per day.

## Screen «İş qrafiki» (Settings → İş qrafiki; «Online qeyd» checklist → here)

No bottom nav (sub-screen). App bar: back + «İş qrafiki» (`titleLg`).

1. **Conflicts banner** (only if `GET /schedule-conflicts` default range → `total > 0`): button, `status.warningSubtle` bg + `status.warning` 1 px border, alert icon, `conflicts_banner`, chevron. Tap → conflicts sheet (default range). Min height 44. The check failed → in its place a notice `conflicts_check_failed` with `retry` (TECH-89), unless the notice of the week is shown (see «Reading the week again»).
2. **«Həftəlik iş saatları»** (`labelLg`): card with 7 rows Mon–Sun (`li`, min 56). Value right: `labelLg`, non-working = «İstirahət» in `text.secondary`.
3. **«Ümumi fasilə» row (FB-04)** — its own card (`card flush`, `mt3` = 12) directly under the week card, so it does not read as an 8th day. `li` row, min 56: `plate` with coffee icon (same plate as break rows in the day sheet), title «Ümumi fasilə» (`labelLg`), sub-line (`caption`, `text.secondary`): «13:00 – 14:00 · 5 gün» (`wh_common_break_days`) / «Təyin edilməyib» (`wh_common_break_none`); chevron. Tap → `CommonBreakSheet`. 0 working days → row disabled (50 % opacity, not tappable, no ripple), sub-line «Əvvəlcə iş günlərini seçin» (`wh_common_break_no_days`). The value is derived from the week (FB-04 rule 2), never stored. Loading → hidden (skeleton covers the week only); load error → hidden with the week.
   Why under the week, not above: the week stays the first thing on the screen (it is the source of truth; the row is a shortcut), the row is still on the first screen at 390 × 844 (bottom edge ≈ 720 px with the conflicts banner), and the sub-line «· 5 gün» reads right after the master sees the 5 day rows with «Fasilə 13:00 – 14:00». Sub-line (not right-aligned value) because «13:00 – 14:00 · 6 дней» does not fit next to the title at 360 dp.
4. Info line `wh_no_effect` (`caption`, `text.secondary`, info icon 16).
5. **«İstirahət günləri»**: card list sorted by start; row = plate (calendar-off icon; plane icon when label is «Məzuniyyət» — decoration only, optional) + «20 dekabr – 5 yanvar» (`labelLg`) + label (`caption`) + pill «Davam edir» (`status.warning*`) for ongoing. Tap → editor. Button «+ İstirahət günü əlavə et» (`btn secondary`, full width).

**Reading the week again (TECH-133).**
- `GET /v1/me/working-hours` is sent at every opening of the screen and every return to the app while the screen is open. A read already on its way → no second request.
- Until the answer comes, the last known week of this account stays on the screen: no spinner, no jump. No week yet → the skeleton.
- The read failed and there is a last known week → it stays, above everything a `StaleNotice`: `home_data_stale` («Məlumatlar köhnə ola bilər» / «Данные могли устареть» / «Data may be out of date») with `retry` («Yenidən cəhd et» / «Повторить» / «Try again»). The retry repeats every read of this screen that failed; the button is off while it runs. The rows and sheets keep working.
- One notice at a time: if the conflicts check failed too, only the notice of the week is shown, and its retry repeats both. The network came back → what failed is read again by itself.
- «Saxla» while the week is being read waits for the answer (`busy`), then changes only its own days or break in the freshest week and sends one `PUT`. The read failed → the last known week is used. A failed `PUT` → the sheet stays open with the error, and the week is read again at once: the server may have saved it.
- An open day sheet or «Ümumi fasilə» that the master has not touched shows the fresh week, and its open time wheel closes. A sheet with changes, a sheet that is saving, or a sheet under another window does not change.

**Sheets of this screen (TECH-134, D-156).** All open from the bottom, radius `2xl`, as high as the content needs. The highest: screen height − max(56, top inset of the screen + 44), that is 64 free above at an inset of 20 and 103 at 59; the rest scrolls inside, under a fixed header and above a fixed footer, also with the keyboard. A tap on the scrim closes the sheet. The day, break, common break and day-off sheets have no grab bar and cannot be dragged down; ✕, the scrim and Back ask `unsaved_confirm` when there are changes. Only the conflicts sheet, which has nothing to lose, has a grab bar (36 × 5) and closes by a drag.

States: data / week stale (last known week + `home_data_stale` with retry) / conflicts check failed (`conflicts_check_failed` with retry) / no conflicts (no banner) / common break not set («Təyin edilməyib») / 0 working days (row disabled) / days off empty («Hələ istirahət günü yoxdur» + new hint, see texts) / loading (skeleton rows, only when there is no last known week) / error (only when there is no last known week: the cause only: `err_network`, `err_rate_limited_wait`, the text of the error, or `cal_error_title` if unknown ([TECH-163](../tasks/R1/TECH-151-app-fixes-batch13.md#tech-163)), + «Yenidən cəhd et», the days-off section hidden) / saved (toast «Yadda saxlanıldı», `space.6` = 24 above the safe area; this screen has no bottom bar. The added or changed row is scrolled to stand fully above the toast, at least `space.2` apart, unless the master is scrolling — TECH-106). Light / dark.

## Day editor sheet (B) — `DayEditorSheet`

Bottom sheet, radius `2xl`, title = weekday. Contents: switch «İş günü» (sub «İstirahət — online qeyd bağlıdır» when off; hours/breaks kept in state until the week is read from the server again, which happens at the next opening of the screen or return to the app, hint text `wh_off_kept` below); `İş saatları` pair Başlama / Bitmə (`input select`, value `titleSm`); tap opens the inline **wheel** (hours 00–23, minutes 00/15/30/45; 44 px rows, scroll-snap; in Flutter `CupertinoPicker` ×2 or `ListWheelScrollView`). «Fasilələr · n/3» list: coffee plate, «13:00 – 14:00», delete (44). «+ Fasilə əlavə et» opens an inline pair «Yeni fasilə» with its wheel; hidden at 3 breaks with caption «Gündə ən çox 3 fasilə». Footer «Saxla» (`btn` 56) → `PUT` 7 days → toast → conflicts check.
Validation inline (Saxla disabled): `err_hours_order` under the pair; `wh_break_outside` / `wh_break_overlap` on the break row (plate turns `status.errorSubtle`). Server `WORKING_HOURS_INVALID` mapped the same way. Request error, for a working day and for a day switched off (TECH-64 M-18): `errmsg` line at the end of the content (alert icon, `labelSm`, `status.error`) — no connection → `offline` «İnternet bağlantısı yoxdur», a server code → its text, anything else → `error_generic`; values kept; the «İş günü» switch and «Saxla» active again; the next «Saxla» clears the line. Closing with changes → `unsaved_confirm` dialog («Saxlama» danger / «Geri»).

**«Digər günlərə də tətbiq et» block (FB-04)** — only when the day is working (switch on; when switched off the block is hidden and its selection cleared). Placed after «Fasilələr», separated by a 1 px `border.default` divider, 16 above and below. Label `wh_copy_to_days` (`labelSm`, same style as «İş saatları» / «Fasilələr»), hint `wh_copy_hint` (`caption`, `text.secondary`), then one row of 6 day chips (the other 6 weekdays Mon→Sun, day offs included) — `chip` 44 × 44, `labelLg`, gap 6, multi-select, none selected on open; selected = `accent.fill` / `text.onAccent`. «Saxla» copies hours **and** breaks of this day to the selected days (a selected day off becomes working) in the same single `PUT`. No extra validation: valid day = valid copy. Selected chips count as a change for `unsaved_confirm`. Semantics: each chip — button, `aria-pressed`, label = full weekday name.

Variant A equivalent: sheets «İş saatları» (pair + wheel, «Hazır») and «Fasilə əlavə et»; screen «Saxla» sticky bottom (disabled until dirty or while invalid).

## Common break sheet — `CommonBreakSheet` (FB-04)

Bottom sheet (`2xl`, same frame as `DayEditorSheet`: `SheetHeader` «Ümumi fasilə» + close, `SheetFooter`; no grab bar, D-156). Behaviour is binding from FB-04 rules 1–20; this section is the visual.

1. Hint `wh_common_break_hint` (`bodySm`, `text.secondary`).
2. Pair «Fasilə» Başlama / Bitmə (same `timePair` + inline `TimeWheelPicker`, 15 min, 00:00–23:45). Defaults: the current common break, or 13:00–14:00 when none. `start ≥ end` → `err_hours_order` under the pair (end field border `status.error`), «Saxla» disabled.
3. Label `wh_days_label` «Günlər» + one row of chips: **only working days**, Mon→Sun, 44 × 44, gap 6, in a `Wrap` (spacing 6, run spacing 6). 7 chips = 344 px: fits one line at 390 (358 content), wraps to 2 lines at 360 dp (328) — acceptable, only when all 7 days are working. The copy block (6 chips = 294 px) always fits one line. Selected by default: days that have the common break, or all working days when none. All off → «Saxla» disabled, no text.
4. **Not-fit error**: failing chips use `chip.err` = `status.errorSubtle` bg, `status.error` text and 1 px border (stays «selected» in semantics, label + «, sığmır»); under the chips `errmsg` (alert icon 16, `labelSm`, `status.error`, `role=alert` / live region) `wh_common_break_not_fit` with short names Mon→Sun, e.g. «Bu günlərə sığmır: Cü, Şə. Günü seçimdən çıxarın və ya vaxtı dəyişin.» «Saxla» disabled. Colour is not the only cue: the text names the days. The error is recalculated live on every chip / time change.
5. «Fasiləni sil» (`btn ghost danger`, trash icon, left-aligned, 44 high) — only when a common break exists; opens `ConfirmDialog` (`wh_common_break_remove_confirm`, `wh_common_break_remove_body`, «Sil» / «Geri»); after «Sil» removes it from the selected days and saves (TECH-103, D-226; before: no dialog).
6. Request error: `errmsg` at the end of the content, `err_network` for no connection (TECH-135), otherwise `error_generic`; values kept, «Saxla» enabled; the week is read again at once.
7. Footer «Saxla» (`btn` 56, `busy` spinner while saving). Success → sheet closes → toast «Yadda saxlanıldı» → conflicts check (as the day sheet).

Prototype states: edit (13:00–14:00 · 5 gün, Cü has its own breaks, Şə without → not selected), new (week without breaks → 13:00–14:00, 6 days), picker, not-fit (16:00–17:00 → Cü overlap with 16:30–16:45, Şə ends 16:00), order error, no days selected, saving, network error. Light / dark.

## Day-off editor — `DayOffEditorSheet`

Bottom sheet as high as its content, within the limit of «Sheets of this screen»; no grab bar. Segmented «Gün / Tarix aralığı» (at least 44 high, grows with large text; hidden in edit; labels are always one line and share one size, [TECH-149](../tasks/R1/TECH-149-status-filter-large-text.md)). Selected segment: fill and border `accent.fill`, label `text.onAccent`; not selected: label `text.primary` in light, `text.secondary` in dark; the whole height of the track is tappable ([TECH-151](../tasks/R1/TECH-151-app-fixes-batch13.md#tech-151)). Summary card on `surfaceRaised`: «Seçilmiş tarixlər» + «20 dekabr – 5 yanvar» + pill «17 gün». Month grid (`mgrid`, 44 cells, today ring, past disabled, range = `bg.accentSubtle` band, ends = `accent.fill` circles; month arrows, previous disabled for the current month). Tap 1 = start, tap 2 = end (tap before start restarts). Description field (0–60) with help «Müştərilər bunu görmür». Edit: «Sil» (ghost, `status.error`) → dialog «İstirahət günü silinsin?» + body text. **Ongoing**: start locked, caption with lock icon. Errors under the summary (card border `status.error`): `err_day_off_overlap` (server; values kept), `err_day_off_too_long`, `err_day_off_past`, `err_day_off_limit`. Any other failure shows in the same place (TECH-64 M-19): no connection → `err_network`; another server code → its text; an unexpected answer or a storage error → `error_generic`. Dates and description are kept; «Saxla», «Sil» and ✕ are active again. After a create, edit or delete failure with an unexpected answer or a lost connection (the day off may have been saved or deleted) the lists of days off and special days are requested again once, the sheet stays open (TECH-69 M-4, TECH-138). `404 NOT_FOUND` on edit or delete → the sheet closes, the list reloads, snackbar `error_generic`. While saving the days of the month grid and both month arrows are inactive (`text.tertiary`, announced as unavailable; TECH-69 M-3). Footer «Saxla» → create/patch → conflicts for `from=max(start,today)…end`.

## Conflicts sheet — `ScheduleConflictsSheet`

Title `conflicts_title`, body `conflicts_body` (ICU plural RU/EN). Item (`ConflictListItem`): date line (`labelSm`, secondary) «15 dekabr, çərşənbə axşamı»; «12:00 – 12:45 · Səbinə Quliyeva» (`titleSm`); service (`bodySm`); reason pill — «İstirahət günü» (`warning`) / «İş saatlarından kənar» (neutral). Right: «Zəng et» (`btn secondary sm`, phone icon) only if phone. Tap on the left part → appointment detail (UI-25); on return the sheet re-fetches. `total > items` → «… və daha {n} qeyd». Footer «Bağla». No dismiss (D-49).

## Calendar marks — `DayOffCalendarMarker` (UI-25 widgets)

Week strip and month grid: day-off cells get a hatched pill (`border.strong` 2 px stripes, 135°) and `text.secondary` numbers; selected day keeps the `accent.fill` circle. Day header: pill «İstirahət» (`warning`, icon) after the title («Bu gün» or the weekday), on the next line when it does not fit; an info banner «İstirahət günü — online qeyd bağlıdır…» when the day still has appointments. Month view: legend «İstirahət günləri». Observation: a text label «İstirahət» does not fit a week cell (≈ 45 px at 390 pt), so the label is in the day header, not in the cell. This is a deviation from the wording of UI-31; Nigar to confirm.

## «Təqvim»: day header and day swipe (FB-19, TECH-186)

Criteria: [FB-19](../tasks/R1/FB-18-21-tural-remarks-30-12.md#fb-19), [TECH-186](../tasks/R1/FB-18-21-tural-remarks-30-12.md#tech-186).

**Day header.** Today: «Bu gün» with the dot. Any other day: the full weekday with a capital letter from `weekday_full_names` («Çərşənbə axşamı»). Under it on every day «date · N qeyd · sum» («16 fevral · 0 qeyd · 0 ₼»); on the tab «Gözlənilir» without the sum (D-143). The date is written once. Everything wraps, nothing is cut at 320 pt and text up to 200 %.

**Swipe.**
- Area: everything under the calendar card down to the bottom bar, full width, in every state (data, empty, day off, loading, error, stale data), the empty space included. A swipe on the week strip or the month grid does nothing.
- Left = next day, right = previous day, one gesture = one day. The day changes when the finger is lifted, if the gesture was horizontal, went at least 48 px sideways and at least twice as far sideways as up or down.
- The result is the same as a tap on that day: the week strip shows the new week, the month view the new month, the data follow the same rules (loaded, saved on the phone, error), «+» opens the form on that day. The status filter and the week / month view stay.
- Motion: the old day leaves in the direction of the gesture, the new one comes from the other side, 260 ms; the calendar card does not move. Quick swipes do not wait for it. With reduced motion the new day appears at once. A tap on a day has no motion.
- If the day header was above the visible part, it stands at the top edge after the change; otherwise the scroll position stays.
- Vertical scrolling, pull to refresh and taps work as without the swipe; a counted swipe taps nothing.
- Screen reader: the day header, or the error text when the day did not load, has the actions `a11y_next_day` and `a11y_prev_day`; the new date is announced once, as in the day cell. The days of the shown week are also buttons in the strip.

## Texts (AZ in UI; keys from UI-24/UI-31/release-1 §9 apply). New texts proposed here

Texts when online booking is switched off (parts about it are not shown): `specs/tasks/R1/TECH-190-191-pass-findings-30-12.md`.

| Key (proposed) | AZ | RU | EN |
|---|---|---|---|
| `days_off_empty_hint` | Məzuniyyət və ya qeyri-iş günü əlavə edin — həmin tarixlərdə online qeyd bağlı olacaq. | Добавьте отпуск или нерабочий день — в эти даты онлайн-запись будет закрыта. | Add a vacation or a non-working day — online booking will be closed on those dates. |
| `wh_working_day` | İş günü | Рабочий день | Working day |
| `wh_off_sub` | İstirahət — online qeyd bağlıdır | Выходной — онлайн-запись закрыта | Day off — online booking closed |
| `wh_off_kept` (new text, TECH-105) | Günü yenidən açanda saatları və fasilələri yoxlayın: saatlar standart vaxta qayıda, fasilələr isə silinə bilər. | Когда снова включите день, проверьте часы и перерывы: часы могут стать стандартными, а перерывы — пропасть. | When you turn the day back on, check its hours and breaks: the hours may go back to the default and the breaks may be gone. |
| `wh_breaks_count` | Fasilələr · {n}/3 | Перерывы · {n}/3 | Breaks · {n}/3 |
| `wh_breaks_max` | Gündə ən çox 3 fasilə | Не больше 3 перерывов в день | Up to 3 breaks a day |
| `wh_start` / `wh_end` | Başlama / Bitmə | Начало / Конец | Start / End |
| `wh_common_break` | Ümumi fasilə | Общий перерыв | Common break |
| `wh_common_break_none` | Təyin edilməyib | Не задан | Not set |
| `wh_common_break_days` | {start} – {end} · {n} gün | {start} – {end} · {n} день/дня/дней (ICU) | {start} – {end} · {n} day(s) (ICU) |
| `wh_common_break_no_days` | Əvvəlcə iş günlərini seçin | Сначала выберите рабочие дни | Choose working days first |
| `wh_common_break_hint` | Seçilmiş iş günlərinə əlavə olunur. Sonra hər günü ayrıca dəyişə bilərsiniz. | Добавится в выбранные рабочие дни. Потом каждый день можно изменить отдельно. | Added to the selected working days. You can change each day separately later. |
| `wh_days_label` | Günlər | Дни | Days |
| `wh_common_break_not_fit` | Bu günlərə sığmır: {days}. Günü seçimdən çıxarın və ya vaxtı dəyişin. | Не помещается в эти дни: {days}. Снимите день или измените время. | Doesn't fit these days: {days}. Deselect the day or change the time. |
| `wh_common_break_remove` | Fasiləni sil | Удалить перерыв | Remove break |
| `wh_common_break_remove_confirm` (TECH-103) | Fasilə silinsin? | Удалить перерыв? | Delete this break? |
| `wh_common_break_remove_body` (TECH-103) | {time} fasiləsi bu günlərdən silinəcək: {days}. Bu vaxt online qeyd üçün açılacaq. Mövcud qeydlər və digər fasilələr dəyişməyəcək. | Перерыв {time} удалится в дни: {days}. Это время откроется для онлайн-записи. Существующие записи и другие перерывы не изменятся. | The {time} break will be deleted on: {days}. This time opens for online booking. Existing appointments and other breaks will not change. |
| `wh_copy_to_days` | Digər günlərə də tətbiq et | Применить и к другим дням | Apply to other days too |
| `wh_copy_hint` | Seçilmiş günlərin saatları və fasilələri bu günlə eyni olacaq | Часы и перерывы выбранных дней станут такими же | The selected days get the same hours and breaks |
| `days_off_selected` | Seçilmiş tarixlər · Seçilmiş gün · {n} gün | Выбранные даты · Выбранный день · {n} дн. | Selected dates · Selected day · {n} days |
| `days_off_start_locked` | Başlanğıc tarixi keçib — yalnız bitmə tarixini dəyişmək olar | Начало уже прошло — можно изменить только дату окончания | The start date has passed — only the end date can change |
| `days_off_delete_body` (TECH-105) | {date} üçün adi iş qrafiki qayıdacaq: iş günlərində müştərilər online qeyd edə biləcək. | {date}: вернётся обычный график, в рабочие дни клиенты смогут записаться онлайн. | {date}: your usual schedule applies again, and clients can book online on working days. |
| `a11y_next_day` (new, FB-19) | Növbəti gün | Следующий день | Next day |
| `a11y_prev_day` (new, FB-19) | Əvvəlki gün | Предыдущий день | Previous day |
| `calendar_day_off_info` | İstirahət günü — online qeyd bağlıdır. Bu tarixdə {count} qeyd qalıb, ləğv edilməyib. | Выходной — онлайн-запись закрыта. На этот день осталось {count} записей, они не отменены. | Day off — online booking is closed. {count} appointment(s) remain on this day; they are not cancelled. |

## Accessibility (checked in headless Chromium, `_lib/check.py`)

Touch targets ≥ 44 everywhere (rows 56, segmented 44, wheel rows 44, delete buttons 44, day chips 44 × 44). Text contrast AA in dark and light (0 failures). Light theme: small secondary text on `surfaceRaised` uses `text.primary` (tokens.md rule 6). Wheel: in Flutter, give each column a semantics label («Saat», «Dəqiqə») and value. Date cells: label «20 dekabr, istirahət günü». Day chips (`DayChip` in «Digər günlərə də tətbiq et» and in «Ümumi fasilə»): one semantics node each, `button: true`, `enabled: true`, `selected` by the choice, a tap action, label = the full weekday name (`weekday_full_names`); no toggled state (TECH-64 M-14, built in `28a6bc6`). Every element with `excludeSemantics: true` (the «İş günü» switch row, weekday rows, the «Ümumi fasilə» row, time fields, day-off choice buttons, date cells, conflict rows) carries `enabled` and its own tap action that does the same as a normal tap; the «İş günü» switch also carries `toggled` by its value. While a sheet is saving, its elements are disabled (`enabled: false`, no tap action) (TECH-64 M-17, built in `4566fb3` and `5577a17`). While the day sheet is saving, the breaks and the «Digər günlərə də tətbiq et» chips are locked too, and an open time wheel closes. Reduced motion: no animation on skeleton.

## Open points for Nigar

1. ~~Variant A or B~~ — closed: B (D-50).
2. ~~💡 «Digər günlərə də tətbiq et»~~ — closed by FB-04: drawn in the day sheet (screen «Редактор дня», state «Применить к Ça–Cü») and specified above.
3. FB-04 placement of «Ümumi fasilə» (Q-FB04-3) — decided: own card under the week card (see «Screen», item 3). Nigar to approve together with the prototype.
